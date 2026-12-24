package core

import (
	"bytes"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"os"
	"regexp"
	"sort"
	"strings"
)

// Edit is one change that makes somebody else's mod act like it does in this setup. It only goes in
// where the file still has exactly what it came with, and it can be taken back.
type Edit struct {
	File  string
	Find  string // what the mod came with; "" adds Put at the end
	Put   string
	Whole string            // payload file to put there when the mod has not made its own yet
	Patch string            // payload file with a byte patch, for a program file
	Exact bool              // Whole, byte for byte, over whatever the mod wrote there itself
	Was   []string          // what older versions of this app put there
	Set   map[string]string // key=value lines of a settings file; with Whole for when it isn't there yet
	Sect  string            // Set: the [part] a line goes in when it isn't there yet
	Near  string            // only next to this file: the mod it is for has to be there
	Seed  bool              // Whole, only when there is nothing yet: the player's own choices stay
}

type bytePatch struct {
	From, To string
	Size     int
	Chunks   []struct {
		At       int
		Old, New string
	}
	Tail string
	Ops  []struct { // a text file: other lengths, so in order
		At       int
		Old, New string // base64
	}
}

var errSame = errors.New("that file isn't the version this setup was made with")

func (p *bytePatch) run(b []byte, on bool) ([]byte, error) {
	from, to := p.From, p.To
	if !on {
		from, to = to, from
	}
	if sha(b) == to {
		return b, nil
	}
	if sha(b) != from {
		return nil, errSame
	}
	if len(p.Ops) > 0 {
		var out []byte
		at, moved := 0, 0
		for _, o := range p.Ops {
			x, e1 := base64.StdEncoding.DecodeString(o.Old)
			y, e2 := base64.StdEncoding.DecodeString(o.New)
			start := o.At
			if !on {
				start, moved = o.At+moved, moved+len(y)-len(x)
				x, y = y, x
			}
			if e1 != nil || e2 != nil || start < at || start+len(x) > len(b) || !bytes.Equal(b[start:start+len(x)], x) {
				return nil, errSame
			}
			out = append(append(out, b[at:start]...), y...)
			at = start + len(x)
		}
		out = append(out, b[at:]...)
		if sha(out) != to {
			return nil, errSame
		}
		return out, nil
	}
	if len(b) < p.Size {
		return nil, errSame
	}
	out := append([]byte(nil), b[:p.Size]...)
	for _, c := range p.Chunks {
		h := c.New
		if !on {
			h = c.Old
		}
		x, err := hex.DecodeString(h)
		if err != nil || c.At+len(x) > len(out) {
			return nil, errSame
		}
		copy(out[c.At:], x)
	}
	if on {
		t, err := hex.DecodeString(p.Tail)
		if err != nil {
			return nil, errSame
		}
		out = append(out, t...)
	}
	if sha(out) != to {
		return nil, errSame
	}
	return out, nil
}

// text gives the file with one edit in (or out). It is the same file if that was so already.
func (d *Edit) text(b []byte, on bool) ([]byte, error) {
	s := string(b)
	crlf := strings.Contains(s, "\r\n")
	s = strings.ReplaceAll(s, "\r\n", "\n")
	if on {
		for _, w := range d.Was {
			if w != "" && strings.Count(s, w) == 1 {
				z := d.Put
				if d.Find == "" {
					z = ""
				}
				s = strings.Replace(s, w, z, 1)
			}
		}
	}
	a, z := d.Find, d.Put
	if !on {
		a, z = z, a
	}
	switch {
	case d.Find == "" && on:
		if !strings.Contains(s, d.Put) {
			if h := strings.SplitN(strings.TrimSpace(d.Put), "\n", 2)[0]; strings.Contains(s, h) {
				return nil, errSame // they set that up themselves
			}
			s = strings.TrimRight(s, "\n") + "\n" + d.Put
		}
	case d.Find == "":
		s = strings.Replace(s, d.Put, "", 1)
	case strings.Count(s, d.Put) == 1 && on, strings.Count(s, d.Put) == 0 && strings.Count(s, d.Find) == 1 && !on:
	case strings.Count(s, a) == 1:
		s = strings.Replace(s, a, z, 1)
	default:
		return nil, errSame
	}
	if crlf {
		s = strings.ReplaceAll(s, "\n", "\r\n")
	}
	return []byte(s), nil
}

const none = "(none)"

// set puts the lines of a settings file in, and remembers what they said.
func (d *Edit) set(b []byte, r *Rec, on bool) []byte {
	s := string(b)
	var ks []string
	for k := range d.Set {
		ks = append(ks, k)
	}
	sort.Strings(ks)
	for _, k := range ks {
		v := d.Set[k]
		m := regexp.MustCompile(`(?m)^(` + regexp.QuoteMeta(k) + `[ \t]*=[ \t]*)([^\r\n]*)`).FindStringSubmatchIndex(s)
		id := d.File + "|" + k
		if m == nil {
			at := regexp.MustCompile(`(?m)^\[` + regexp.QuoteMeta(d.Sect) + `\][ \t]*\r?\n`).FindStringIndex(s)
			if on && d.Sect != "" && at != nil {
				if r.Was == nil {
					r.Was = map[string]string{}
				}
				r.Was[id] = none
				s = s[:at[1]] + k + " = " + v + "\n" + s[at[1]:]
			}
			continue
		}
		now := s[m[4]:m[5]]
		if !on {
			old, has := r.Was[id]
			if !has || now != v {
				continue
			}
			v = old
			delete(r.Was, id)
			if old == none { // the line was not there at all
				s = strings.Replace(s, s[m[0]:m[1]]+"\n", "", 1)
				continue
			}
		} else if now != v {
			if r.Was == nil {
				r.Was = map[string]string{}
			}
			r.Was[id] = now
		}
		s = s[:m[4]] + v + s[m[5]:]
	}
	return []byte(s)
}
func (d *Edit) isSet(b []byte) bool {
	for k, v := range d.Set {
		m := regexp.MustCompile(`(?m)^` + regexp.QuoteMeta(k) + `[ \t]*=[ \t]*([^\r\n]*)`).FindSubmatch(b)
		if (m == nil && d.Sect != "") || (m != nil && string(m[1]) != v) {
			return false
		}
	}
	return true
}

// tune puts every edit of a mod in or out. All of them fit, or nothing is written.
func (e *Engine) tune(m *Mod, on, asked bool) error {
	err := e.tuneAll(m, on, asked)
	if err == nil || err == errSame {
		r := e.rec(m.ID)
		r.Miss, r.Mark = on && err == errSame, e.mark(m)
		if e2 := e.save(); err == nil {
			err = e2
		}
	}
	return err
}
func (e *Engine) tuneAll(m *Mod, on, asked bool) error {
	now, was := map[string][]byte{}, map[string][]byte{}
	r := e.rec(m.ID)
	var order []string
	for i := range m.Same {
		d := &m.Same[i]
		if d.Near != "" && !exists(e.at(d.Near)) {
			continue
		}
		b, have := now[d.File]
		if !have {
			var err error
			if b, err = os.ReadFile(e.at(d.File)); err != nil {
				b = nil
			}
			was[d.File] = b
			order = append(order, d.File)
		}
		var err error
		switch {
		case d.Seed && on:
			if b == nil || asked {
				b, err = e.payload(d.Whole)
			}
		case d.Seed:
			if x, err := e.payload(d.Whole); err == nil && bytes.Equal(b, x) {
				b = []byte("{}")
			}
		case d.Set != nil && b != nil:
			b = d.set(b, r, on)
		case d.Exact && on:
			b, err = e.payload(d.Whole)
		case d.Exact && b != nil:
			b = []byte{}
		case b == nil && d.Whole != "" && on:
			b, err = e.payload(d.Whole)
		case b == nil && d.Whole != "":
		case b == nil:
			err = errSame
		case d.Patch != "":
			var j []byte
			if j, err = e.payload(d.Patch); err == nil {
				var p bytePatch
				if err = json.Unmarshal(j, &p); err == nil {
					b, err = p.run(b, on)
				}
			}
		default:
			b, err = d.text(b, on)
		}
		if err != nil {
			return err
		}
		now[d.File] = b
	}
	for _, f := range order {
		if now[f] == nil || bytes.Equal(now[f], was[f]) {
			continue
		}
		if err := e.write(r, f, now[f]); err != nil {
			return err
		}
	}
	r.Tuned = on
	return e.save()
}

// tuned: is every edit in?
func (e *Engine) tuned(m *Mod) bool {
	for i := range m.Same {
		d := &m.Same[i]
		if d.Near != "" && !exists(e.at(d.Near)) {
			continue
		}
		b, err := os.ReadFile(e.at(d.File))
		if err != nil {
			return false
		}
		if d.Seed {
			if len(b) < 3 {
				return false // turned off here: nothing in it
			}
			continue
		}
		if d.Set != nil {
			if !d.isSet(b) {
				return false
			}
		} else if d.Exact {
			w, err := e.payload(d.Whole)
			if err != nil || !bytes.Equal(b, w) {
				return false
			}
		} else if d.Patch != "" {
			j, err := e.payload(d.Patch)
			var p bytePatch
			if err != nil || json.Unmarshal(j, &p) != nil || sha(b) != p.To {
				return false
			}
		} else if !strings.Contains(strings.ReplaceAll(string(b), "\r\n", "\n"), d.Put) {
			return false
		}
	}
	return len(m.Same) > 0
}

// Tune is the switch for it.
func (e *Engine) Tune(id string, on bool) error {
	e.mu.Lock()
	defer e.mu.Unlock()
	m := Find(id)
	if m == nil || len(m.Same) == 0 {
		return errors.New("There's nothing to set up for that one.")
	}
	if err := e.ready(); err != nil {
		return err
	}
	if !e.isOn(m) {
		return errors.New("Turn it on first.")
	}
	e.want(id+" tune", on)
	if err := e.tune(m, on, true); err == errSame {
		return errors.New("You have another version of " + m.Name + " than this setup was made with, so I left it alone.")
	} else if err != nil {
		return err
	}
	return nil
}
func (e *Engine) SetTester(on bool) error {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.St.Tester = on
	return e.save()
}
func (e *Engine) SetSame(on bool) error {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.St.Plain = !on
	return e.save()
}
