package core

import (
	"fmt"
	"os"
	"time"
)

// Some mods come with their own installer, or get put in by hand. They land the way their maker
// sends them. Finish puts this setup's part on top as soon as they are there, and again after
// their installer ran again.

type look struct {
	sig string
	at  time.Time
}

// Settle is how long files have to stay the same first: an installer may still be at work.
var Settle = 12 * time.Second

func (e *Engine) no(id string) bool { return e.St.No[id] }
func (e *Engine) want(id string, on bool) {
	if on {
		delete(e.St.No, id)
		return
	}
	if e.St.No == nil {
		e.St.No = map[string]bool{}
	}
	e.St.No[id] = true
}

// mark says which program files a mod has right now. A file is only read again when it changed.
func (e *Engine) mark(m *Mod) string {
	if e.sums == nil {
		e.sums = map[string][2]string{}
	}
	out := ""
	for _, f := range m.Switch {
		i, err := os.Stat(e.at(f))
		if err != nil {
			return ""
		}
		k := fmt.Sprint(i.Size(), i.ModTime().UnixNano())
		if e.sums[f][0] != k {
			b, err := os.ReadFile(e.at(f))
			if err != nil {
				return ""
			}
			e.sums[f] = [2]string{k, sha(b)}
		}
		out += e.sums[f][1]
	}
	return out
}

// still: these files are there and nobody has touched them for a bit.
func (e *Engine) still(id string, files []string) bool {
	s := e.St.Root
	for _, f := range files {
		if i, err := os.Stat(e.at(f)); err == nil {
			s += fmt.Sprint("|", f, i.Size(), i.ModTime().UnixNano())
		}
	}
	if e.seen == nil {
		e.seen = map[string]look{}
	}
	if l, has := e.seen[id]; !has || l.sig != s {
		e.seen[id] = look{s, time.Now()}
	}
	return time.Since(e.seen[id].at) >= Settle
}

// Finish gives the names of what it did. What the player turned off stays off, and settings they
// changed themselves stay changed.
func (e *Engine) Finish() []string {
	e.mu.Lock()
	defer e.mu.Unlock()
	if e.St.Plain || e.ready() != nil {
		return nil
	}
	var did []string
	for i := range Catalog {
		m := &Catalog[i]
		r := e.St.Mods[m.ID]
		if m.Main == "" { // this setup was on it, and then its files were put in again
			if len(m.Same) == 0 || r == nil || r.Mark == "" || e.no(m.ID+" tune") || !e.isOn(m) || e.mark(m) == r.Mark || !e.still(m.ID, m.Switch) {
				continue
			}
			if e.tuned(m) {
				r.Mark, r.Miss = e.mark(m), false
				_ = e.save()
			} else if e.tune(m, true, false) == nil {
				did = append(did, m.Name)
			}
			continue
		}
		own, all := false, true
		files := append([]string{}, m.Park...)
		for _, n := range m.Needs {
			d := Find(n)
			own, all = own || d.Own, all && e.isOn(d)
			files = append(files, d.Switch...)
		}
		if !own || !all || e.isOn(m) || e.no(m.ID) || (r != nil && r.At != "" && !r.On) || !e.still(m.ID, files) {
			continue
		}
		if e.putMine(m) == nil {
			did = append(did, m.Name)
		} else {
			delete(e.seen, m.ID) // a file was still in use: later again
		}
	}
	return did
}

// Sig changes when a mod comes or goes, so the window knows to look again.
func (e *Engine) Sig() string {
	e.mu.Lock()
	defer e.mu.Unlock()
	if !IsRoot(e.St.Root) {
		return ""
	}
	s := []byte{}
	for i := range Catalog {
		if e.isOn(&Catalog[i]) {
			s = append(s, '1')
		} else {
			s = append(s, '0')
		}
	}
	return string(s)
}
