// Package core does the work on the player's files. Every file it puts down, changes or takes
// away is written down first, and what was there before is kept, so each step can be undone alone.
package core

import (
	"archive/zip"
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"time"
)

const AppVersion = "0.9.0"

type Rec struct {
	On    bool              `json:"on"`
	Files map[string]string `json:"files,omitempty"` // put down by this app: path -> sha256
	Cfg   map[string]any    `json:"cfg,omitempty"`   // what the player changed
	At    string            `json:"at,omitempty"`
	Tuned bool              `json:"tuned,omitempty"`
	Ver   string            `json:"ver,omitempty"`  // the download it came out of (its sha256)
	Mark  string            `json:"mark,omitempty"` // the program files this setup was last put on
	Miss  bool              `json:"miss,omitempty"` // it did not fit them: another version
	Was   map[string]string `json:"was,omitempty"`  // file|key -> the value a mod's settings had before this setup's
}
type State struct {
	Root   string            `json:"root"`
	Tester bool              `json:"tester,omitempty"` // shows what is only for testing
	Pad    string            `json:"pad,omitempty"`    // whose buttons to show: ps, xbox
	Plain  bool              `json:"plain,omitempty"`  // leave other people's mods as they come
	Mods   map[string]*Rec   `json:"mods"`
	No     map[string]bool   `json:"no,omitempty"` // what the player turned off: it never comes back by itself
	Saved  map[string]string `json:"saved"`        // path -> where the file that was there before is kept
}
type Engine struct {
	Store   string // this app's own folder
	Payload fs.FS
	Running func() bool
	mu      sync.Mutex
	St      State
	seen    map[string]look
	sums    map[string][2]string
}

type Busy struct{}

func (Busy) Error() string { return "Close the game first, then try again." }

func New(store string, payload fs.FS, running func() bool) (*Engine, error) {
	e := &Engine{Store: store, Payload: payload, Running: running}
	e.St = State{Mods: map[string]*Rec{}, Saved: map[string]string{}}
	if err := os.MkdirAll(store, 0o755); err != nil {
		return nil, err
	}
	b, err := os.ReadFile(filepath.Join(store, "state.json"))
	if err == nil {
		if json.Unmarshal(b, &e.St) != nil {
			// Keep the broken one to look at, and start again from what is on the disk.
			_ = os.Rename(filepath.Join(store, "state.json"), filepath.Join(store, "state-broken-"+stamp()+".json"))
			e.St = State{}
		}
		if e.St.Mods == nil {
			e.St.Mods = map[string]*Rec{}
		}
		if e.St.Saved == nil {
			e.St.Saved = map[string]string{}
		}
	}
	return e, nil
}
func stamp() string { return time.Now().Format("20060102-150405.000") }

func (e *Engine) save() error {
	b, _ := json.MarshalIndent(e.St, "", "  ")
	return put(filepath.Join(e.Store, "state.json"), b)
}

// put writes beside the file and swaps it in, so a crash never leaves half a file.
func put(p string, b []byte) error {
	if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
		return err
	}
	tmp := p + ".new~"
	if err := os.WriteFile(tmp, b, 0o644); err != nil {
		return err
	}
	if err := os.Rename(tmp, p); err != nil {
		_ = os.Remove(tmp)
		return err
	}
	return nil
}
func move(from, to string) error {
	if err := os.MkdirAll(filepath.Dir(to), 0o755); err != nil {
		return err
	}
	if os.Rename(from, to) == nil {
		return nil
	}
	b, err := os.ReadFile(from) // another drive
	if err != nil {
		return err
	}
	if err = put(to, b); err != nil {
		return err
	}
	return os.Remove(from)
}
func sha(b []byte) string { h := sha256.Sum256(b); return hex.EncodeToString(h[:]) }
func exists(p string) bool {
	i, err := os.Stat(p)
	return err == nil && !i.IsDir()
}

// IsRoot: VODKA's folder.
func IsRoot(dir string) bool { return dir != "" && exists(filepath.Join(dir, "vodka.exe")) }

func (e *Engine) at(rel string) string { return filepath.Join(e.St.Root, filepath.FromSlash(rel)) }
func (e *Engine) SetRoot(dir string) error {
	e.mu.Lock()
	defer e.mu.Unlock()
	if exists(dir) {
		dir = filepath.Dir(dir)
	}
	if !IsRoot(dir) {
		return errors.New("That folder doesn't have vodka.exe in it.")
	}
	if e.St.Root != "" && !strings.EqualFold(filepath.Clean(dir), filepath.Clean(e.St.Root)) {
		e.St.Mods, e.St.Saved = map[string]*Rec{}, map[string]string{} // another copy of VODKA: nothing known about it yet
	}
	e.St.Root = filepath.Clean(dir)
	return e.save()
}

// ready: may files be changed now?
func (e *Engine) ready() error {
	if !IsRoot(e.St.Root) {
		return errors.New("I can't find VODKA. Pick its folder first.")
	}
	if e.Running != nil && e.Running() {
		return Busy{}
	}
	return nil
}
func (e *Engine) rec(id string) *Rec {
	r := e.St.Mods[id]
	if r == nil {
		r = &Rec{}
		e.St.Mods[id] = r
	}
	if r.Files == nil {
		r.Files = map[string]string{}
	}
	return r
}

// keep puts aside what is there now, once, unless this app put it there.
func (e *Engine) keep(rel string) error {
	b, err := os.ReadFile(e.at(rel))
	if err != nil {
		if os.IsNotExist(err) {
			return nil
		}
		return err
	}
	h := sha(b)
	for _, r := range e.St.Mods {
		if r.Files[rel] == h {
			return nil
		}
	}
	if _, has := e.St.Saved[rel]; !has {
		to := "before/" + rel
		if err = put(filepath.Join(e.Store, filepath.FromSlash(to)), b); err != nil {
			return err
		}
		e.St.Saved[rel] = to
		return e.save()
	}
	// Changed by somebody else since: a dated copy too.
	return put(filepath.Join(e.Store, "changed", stamp(), filepath.FromSlash(rel)), b)
}
func (e *Engine) write(r *Rec, rel string, b []byte) error {
	if err := e.keep(rel); err != nil {
		return err
	}
	if err := put(e.at(rel), b); err != nil {
		return err
	}
	r.Files[rel] = sha(b)
	return e.save()
}

type Status struct {
	Mod
	Here    bool           `json:"here"` // it is on the PC, on or off
	On      bool           `json:"on"`
	ByApp   bool           `json:"byApp"`
	Values  map[string]any `json:"values,omitempty"`
	Default map[string]any `json:"defaults,omitempty"`
	Missing []string       `json:"missing,omitempty"` // names of what it needs that is not on
	Found   string         `json:"found,omitempty"`   // its download, if it is in Downloads
	Touched bool           `json:"touched,omitempty"` // was installed here, off now
	Other   bool           `json:"other,omitempty"`   // another version than this app has
	Auto    bool           `json:"auto,omitempty"`    // the app can download it
	Size    int64          `json:"size,omitempty"`
	Tuned   bool           `json:"tuned,omitempty"`
	Tunable bool           `json:"tunable,omitempty"`
	Packed  bool           `json:"packed,omitempty"` // comes out of the app itself
	Old     bool           `json:"old,omitempty"`    // this app put in an older one
	No      bool           `json:"no,omitempty"`     // the player turned it off
	Miss    bool           `json:"miss,omitempty"`   // another version than this setup was made for
	Wrong   string         `json:"wrong,omitempty"`  // why the version that is on does not work here
	Bare    bool           `json:"bare,omitempty"`   // somebody else put it in, so it is how its maker sends it
}

func (e *Engine) payload(rel string) ([]byte, error) { return fs.ReadFile(e.Payload, rel) }
func (e *Engine) offPath(id, rel string) string {
	return filepath.Join(e.Store, "off", id, filepath.FromSlash(rel))
}

func (e *Engine) isOn(m *Mod) bool {
	if m.Main != "" {
		for _, f := range m.Park { // its own starter came back (an installer does that)
			if exists(e.at(f)) {
				return false
			}
		}
		return exists(e.at(m.Main))
	}
	// All of them, or half of a mod would count as the mod.
	for _, f := range m.Switch {
		if !exists(e.at(f)) {
			return false
		}
	}
	return len(m.Switch) > 0
}
func (e *Engine) built(m *Mod) (string, map[string]any, error) {
	b, err := e.payload(m.Main)
	if err != nil {
		return "", nil, err
	}
	return string(b), ReadSettings(string(b), m.Settings), nil
}

// old: this app put it in, nobody changed it since, and this setup has another version now.
func (e *Engine) old(m *Mod) bool {
	r := e.St.Mods[m.ID]
	if r == nil || len(r.Files) == 0 || m.Get == nil || m.Get.Sha == "" || r.Ver == m.Get.Sha {
		return false
	}
	for _, f := range m.Switch {
		b, err := os.ReadFile(e.at(f))
		if err != nil {
			b, err = os.ReadFile(e.offPath(m.ID, f))
		}
		if err != nil && r.Files[f] == "" {
			continue // new in this version
		}
		if err != nil || (r.Files[f] != "" && sha(b) != r.Files[f]) {
			return false // the player put another one there: theirs
		}
	}
	return true
}

// On and Has are for the window, which updates mods that are off too.
func (e *Engine) On(id string) bool {
	e.mu.Lock()
	defer e.mu.Unlock()
	m := Find(id)
	return m != nil && IsRoot(e.St.Root) && e.isOn(m)
}
func (e *Engine) Has(id string) bool {
	e.mu.Lock()
	defer e.mu.Unlock()
	r := e.St.Mods[id]
	return r != nil && len(r.Files) > 0
}

// stripped: a script with its settings back to ours, to compare versions by.
func stripped(src string, m *Mod, def map[string]any) string {
	s, err := WriteSettings(src, m.Settings, def)
	if err != nil {
		return src
	}
	return strings.ReplaceAll(s, "\r\n", "\n")
}

func (e *Engine) List(downloads string) []Status {
	e.mu.Lock()
	defer e.mu.Unlock()
	ok := IsRoot(e.St.Root)
	var names []string
	if l, err := os.ReadDir(downloads); err == nil {
		for _, f := range l {
			if !f.IsDir() {
				names = append(names, f.Name())
			}
		}
	}
	var out []Status
	for i := range Catalog {
		m := &Catalog[i]
		s := Status{Mod: *m}
		r := e.St.Mods[m.ID]
		if m.Get != nil {
			s.Auto, s.Size = true, m.Get.Size
		}
		s.Tunable, s.Packed = len(m.Same) > 0, m.Main != ""
		if ok {
			s.On = e.isOn(m)
			s.Tuned = s.On && e.tuned(m)
			s.Old = e.old(m)
			s.ByApp = r != nil && len(r.Files) > 0
			s.Here = s.On || s.ByApp
			s.Touched = r != nil && r.At != ""
			s.No = e.no(m.ID)
			if s.On && m.Bad != "" && e.mark(m) == m.Bad {
				s.Wrong = m.BadText
			}
			s.Miss = s.Tunable && s.On && !s.Tuned && r != nil && r.Miss
			s.Bare = s.Tunable && s.On && !s.Tuned && !s.Miss && !s.ByApp && m.Main == "" && !m.Hidden && !e.no(m.ID+" tune")
			for _, f := range m.Switch {
				s.Here = s.Here || exists(e.offPath(m.ID, f))
			}
			for _, n := range m.Needs {
				if d := Find(n); !e.isOn(d) {
					s.Missing = append(s.Missing, d.Name)
				}
			}
		}
		if m.Main != "" {
			ours, def, err := e.built(m)
			if err == nil {
				s.Default, s.Values = def, map[string]any{}
				for k, v := range def {
					s.Values[k] = v
				}
				if r != nil {
					for k, v := range r.Cfg {
						s.Values[k] = v
					}
				}
				if s.On {
					if b, err := os.ReadFile(e.at(m.Main)); err == nil {
						for k, v := range ReadSettings(string(b), m.Settings) {
							s.Values[k] = v
						}
						s.Other = stripped(string(b), m, def) != stripped(ours, m, def)
						for _, f := range m.Files { // a file it needs that is not there or is an older one
							if f != m.Main && !s.Other {
								x, e1 := os.ReadFile(e.at(f))
								y, e2 := e.payload(f)
								s.Other = e2 == nil && (e1 != nil || (!bytes.Equal(x, y) && r != nil && r.Files[f] != ""))
							}
						}
					}
				}
			}
		}
		for _, f := range names {
			l := strings.ToLower(f)
			for _, w := range m.Look {
				if strings.Contains(l, w) && (strings.HasSuffix(l, ".zip") || strings.HasSuffix(l, ".luau") || strings.HasSuffix(l, ".asi") || strings.HasSuffix(l, ".dll")) && (m.Want == "" || strings.Contains(l, m.Want) || !strings.Contains(strings.ToLower(s.Found), m.Want)) {
					s.Found = f
				}
			}
		}
		out = append(out, s)
	}
	return out
}

// Turn puts a mod in, takes it out of the game (its settings stay) or brings it back.
func (e *Engine) Turn(id string, on bool) error {
	e.mu.Lock()
	defer e.mu.Unlock()
	m := Find(id)
	if m == nil {
		return errors.New("I don't know that mod.")
	}
	if err := e.ready(); err != nil {
		return err
	}
	e.want(id, on)
	if m.Main != "" {
		if on {
			return e.putMine(m)
		}
		return e.takeMine(m)
	}
	r := e.rec(id)
	if on {
		n := 0
		for _, f := range m.Switch {
			if p := e.offPath(id, f); exists(p) {
				if err := e.keep(f); err != nil {
					return err
				}
				if err := move(p, e.at(f)); err != nil {
					return err
				}
				n++
			}
		}
		if n == 0 && !e.isOn(m) {
			return errors.New("It's not on this PC yet. Get it first.")
		}
	} else {
		for _, f := range m.Switch {
			if exists(e.at(f)) {
				if err := move(e.at(f), e.offPath(id, f)); err != nil {
					return err
				}
			}
		}
	}
	r.On, r.At = on, stamp()
	return e.save()
}
func (e *Engine) putMine(m *Mod) error {
	r := e.rec(m.ID)
	if b, err := os.ReadFile(e.at(m.Main)); err == nil && len(r.Files) == 0 && r.Cfg == nil {
		r.Cfg = ReadSettings(string(b), m.Settings) // theirs was there already: same settings
	}
	src, def, err := e.built(m)
	if err != nil {
		return err
	}
	vals := map[string]any{}
	for k, v := range r.Cfg {
		if _, has := def[k]; has {
			vals[k] = v
		}
	}
	if len(vals) > 0 {
		if src, err = WriteSettings(src, m.Settings, vals); err != nil {
			return err
		}
	}
	for _, f := range m.Park { // two of them would both start
		if exists(e.at(f)) {
			if err = move(e.at(f), e.offPath(m.ID, f)); err != nil {
				return err
			}
		}
	}
	// The main file last: the game runs nothing until it is there.
	for _, f := range m.Files {
		if f == m.Main {
			continue
		}
		b, err := e.payload(f)
		if err != nil {
			return err
		}
		if err = e.write(r, f, b); err != nil {
			return err
		}
	}
	if err = e.write(r, m.Main, []byte(src)); err != nil {
		return err
	}
	r.On, r.At = true, stamp()
	if len(m.Same) > 0 && !e.St.Plain {
		if err = e.tune(m, true, false); err != nil && err != errSame {
			return err
		}
	}
	return e.save()
}
func (e *Engine) takeMine(m *Mod) error {
	r := e.rec(m.ID)
	if b, err := os.ReadFile(e.at(m.Main)); err == nil {
		r.Cfg = ReadSettings(string(b), m.Settings)
	}
	order := append([]string{m.Main}, m.Files...) // the main file first
	for _, f := range order {
		if !exists(e.at(f)) || (f != m.Main && e.usedBy(f, m.ID)) {
			continue
		}
		if err := e.keep(f); err != nil {
			return err
		}
		if err := os.Remove(e.at(f)); err != nil {
			return err
		}
	}
	if err := e.unpark(m); err != nil {
		return err
	}
	for i := range m.Same { // settings this app put there, if nobody changed them
		f := m.Same[i].File
		if b, err := os.ReadFile(e.at(f)); err == nil && r.Files[f] == sha(b) && e.St.Saved[f] == "" {
			_ = os.Remove(e.at(f))
		}
	}
	r.Files, r.On, r.At = map[string]string{}, false, stamp()
	return e.save()
}
func (e *Engine) unpark(m *Mod) error {
	for _, f := range m.Park {
		if p := e.offPath(m.ID, f); exists(p) && !exists(e.at(f)) {
			if err := move(p, e.at(f)); err != nil {
				return err
			}
		}
	}
	return nil
}

func (e *Engine) Set(id string, vals map[string]any) error {
	e.mu.Lock()
	defer e.mu.Unlock()
	m := Find(id)
	if m == nil || m.Main == "" {
		return errors.New("I don't know that mod.")
	}
	if err := e.ready(); err != nil {
		return err
	}
	r := e.rec(id)
	if r.Cfg == nil {
		r.Cfg = map[string]any{}
		if b, err := os.ReadFile(e.at(m.Main)); err == nil {
			r.Cfg = ReadSettings(string(b), m.Settings)
		}
	}
	for _, s := range m.Settings {
		if v, has := vals[s.Key]; has {
			if _, err := s.Clean(v); err != nil {
				return err
			}
			r.Cfg[s.Key] = v
		}
	}
	if b, err := os.ReadFile(e.at(m.Main)); err == nil {
		src, err := WriteSettings(string(b), m.Settings, r.Cfg)
		if err != nil {
			return err
		}
		if err = e.write(r, m.Main, []byte(src)); err != nil {
			return err
		}
	}
	return e.save()
}

// ---- Downloads of other people's mods -----

type entry struct {
	rel  string
	open func() ([]byte, error)
	size int64
}

const tooBig = 2 << 30

// Plan says what of a download goes where, without touching anything.
func Plan(m *Mod, names []string) map[string]string {
	out := map[string]string{} // name in the download -> path in the game
	// The rule named for one file goes before a folder that holds it.
	for _, r := range m.Rules {
		if r.Dir {
			continue
		}
		for _, n := range names {
			if ok, _ := path.Match(strings.ToLower(r.Name), strings.ToLower(path.Base(n))); ok && out[n] == "" && (r.In == "" || strings.EqualFold(path.Base(path.Dir(n)), r.In)) {
				out[n] = path.Join(r.To, path.Base(n))
			}
		}
	}
	for _, r := range m.Rules {
		if !r.Dir {
			continue
		}
		to := r.To
		if to == "" {
			to = r.Name
		}
		best := -1 // the one nearest the top, if a name is there twice
		for _, n := range names {
			if i := dirAt(n, r.Name); i >= 0 && (best < 0 || i < best) {
				best = i
			}
		}
		for _, n := range names {
			if out[n] != "" {
				continue
			}
			if i := dirAt(n, r.Name); i >= 0 && i == best {
				out[n] = path.Join(to, strings.Join(strings.Split(n, "/")[i+1:], "/"))
			}
		}
	}
	return out
}
func dirAt(n, dir string) int {
	l := strings.Split(n, "/")
	for i := 0; i < len(l)-1; i++ {
		if strings.EqualFold(l[i], dir) {
			return i
		}
	}
	return -1
}
func safe(rel string) bool {
	if rel == "" || strings.HasPrefix(rel, "/") || strings.ContainsAny(rel, ":*?\"<>|\x00") {
		return false
	}
	for _, p := range strings.Split(rel, "/") {
		if p == "" || p == "." || p == ".." {
			return false
		}
	}
	return true
}

// Which of the mods a download is.
func Guess(names []string) *Mod {
	var best *Mod
	for i := range Catalog {
		m := &Catalog[i]
		if m.Page != "setup" || m.Hidden || len(m.Rules) == 0 {
			continue
		}
		p := Plan(m, names)
		n := 0
		for _, to := range p {
			for _, s := range m.Switch {
				if strings.EqualFold(to, s) {
					n++
				}
			}
		}
		// Some bring VISE along with them: then it is still that mod, not VISE.
		if n > 0 && (best == nil || best.ID == "vise") {
			best = m
		}
	}
	return best
}

func openAll(file string) ([]entry, func(), error) {
	if !strings.HasSuffix(strings.ToLower(file), ".zip") {
		return []entry{{rel: filepath.Base(file), open: func() ([]byte, error) { return os.ReadFile(file) }}}, func() {}, nil
	}
	z, err := zip.OpenReader(file)
	if err != nil {
		return nil, nil, errors.New("I can't open that zip. It may not have finished downloading.")
	}
	var l []entry
	var sum uint64
	for _, f := range z.File {
		n := strings.ReplaceAll(f.Name, "\\", "/")
		if f.FileInfo().IsDir() || strings.HasSuffix(n, "/") {
			continue
		}
		if !safe(n) || f.Mode()&fs.ModeSymlink != 0 {
			_ = z.Close()
			return nil, nil, errors.New("That zip has a file in it that tries to go somewhere it shouldn't. I left it alone.")
		}
		sum += f.UncompressedSize64
		if sum > tooBig {
			_ = z.Close()
			return nil, nil, errors.New("That zip is too big.")
		}
		f := f
		l = append(l, entry{rel: n, size: int64(f.UncompressedSize64), open: func() ([]byte, error) {
			r, err := f.Open()
			if err != nil {
				return nil, err
			}
			defer r.Close()
			b, err := io.ReadAll(io.LimitReader(r, int64(f.UncompressedSize64)+1))
			if err == nil && uint64(len(b)) != f.UncompressedSize64 {
				err = errors.New("that zip is damaged")
			}
			return b, err
		}})
	}
	return l, func() { _ = z.Close() }, nil
}

// Install puts a download in. id "" works out which mod it is. It gives the mod's id.
func (e *Engine) Install(id, file string) (string, error) {
	e.mu.Lock()
	defer e.mu.Unlock()
	if err := e.ready(); err != nil {
		return "", err
	}
	l := strings.ToLower(file)
	if strings.HasSuffix(l, ".rar") || strings.HasSuffix(l, ".7z") {
		return "", errors.New("I can only open zip files. Unpack that one and drag in the files that are inside.")
	}
	if strings.HasSuffix(l, ".exe") || strings.HasSuffix(l, ".msi") {
		return "", errors.New("That's an installer. Run it yourself and pick your VODKA folder, and it'll show up here.")
	}
	files, done, err := openAll(file)
	if err != nil {
		return "", err
	}
	defer done()
	var names []string
	for _, f := range files {
		names = append(names, f.rel)
	}
	m := Find(id)
	if m == nil {
		if m = Guess(names); m == nil {
			return "", errors.New("I don't know that file. It isn't one of the mods on this page.")
		}
	}
	if m.Own {
		return "", fmt.Errorf("%s goes in with its own installer. Run that, pick your VODKA folder, and it'll show up here.", m.Name)
	}
	plan := Plan(m, names)
	hit := false
	for _, to := range plan {
		for _, s := range m.Switch {
			hit = hit || strings.EqualFold(to, s)
		}
		if !safe(to) {
			return "", errors.New("That download has a name in it I can't use.")
		}
	}
	if !hit {
		return "", fmt.Errorf("That doesn't look like %s. Make sure you got the mod itself and not the source code.", m.Name)
	}
	keepers := map[string]bool{}
	for _, r := range m.Rules {
		if r.Keep {
			for n := range plan {
				if ok, _ := path.Match(strings.ToLower(r.Name), strings.ToLower(path.Base(n))); ok {
					keepers[n] = true
				}
			}
		}
	}
	// Read all of it before the first file is written.
	data := map[string][]byte{}
	for _, f := range files {
		if plan[f.rel] == "" || isIn(m.Skip, plan[f.rel]) || (keepers[f.rel] && exists(e.at(plan[f.rel]))) {
			continue
		}
		b, err := f.open()
		if err != nil {
			return "", errors.New("That zip is damaged. Download it again.")
		}
		data[plan[f.rel]] = b
	}
	// VISE and ZoeLife both want to be xinput1_4.dll. With the two of them it is ZoeLife's, and a
	// small loader (ViseLoader, by sylvester, CC BY-NC 4.0) starts VISE from the mods folder.
	const zoe, vise, pad = "shvi/shvi_core.dll", "vise_core.dll", "xinput1_4.dll"
	if (m.ID == "vise" && exists(e.at(zoe))) || (m.ID == "zoelife" && (exists(e.at(vise)) || exists(e.offPath("vise", vise)))) {
		if m.ID == "vise" {
			delete(data, pad)
		}
		b, err := e.payload("glue/ViseLoader.dll")
		if err != nil {
			return "", err
		}
		if err = e.write(e.rec("vise"), "mods/ViseLoader.dll", b); err != nil {
			return "", err
		}
	}
	// VISE brings its own small ViceHook. The mods that are made for the real one (radio, money, homes)
	// do not load with it and the two get in each other's way, so the real one goes in and VISE's stays out.
	if m.ID == "vise" {
		for to := range data {
			if strings.EqualFold(path.Base(to), "ViceHook.dll") {
				delete(data, to)
			}
		}
		for from, to := range map[string]string{"glue/ViceHook.dll": "mods/ViceHook.dll", "glue/ViceHook-LICENSE.txt": "mods/ViceHook-LICENSE.txt"} {
			b, err := e.payload(from)
			if err != nil {
				return "", err
			}
			data[to] = b
		}
		if !exists(e.at("ViceHook.ini")) {
			data["ViceHook.ini"] = []byte("[keys]\r\nreload_key=145\r\n") // Scroll Lock: Insert is VISE's menu
		}
	}
	var order []string
	for to := range data {
		order = append(order, to)
	}
	isSwitch := func(p string) bool {
		for _, s := range m.Switch {
			if strings.EqualFold(p, s) {
				return true
			}
		}
		return false
	}
	sort.Slice(order, func(a, b int) bool {
		if x, y := isSwitch(order[a]), isSwitch(order[b]); x != y {
			return y
		}
		return order[a] < order[b]
	})
	r := e.rec(m.ID)
	for _, to := range order {
		if err := e.write(r, to, data[to]); err != nil {
			return "", err
		}
	}
	for _, s := range m.Switch { // an older one that was off
		if p := e.offPath(m.ID, s); exists(p) {
			_ = move(p, filepath.Join(e.Store, "changed", stamp(), filepath.FromSlash(s)))
		}
	}
	e.want(m.ID, true)
	e.want(m.ID+" tune", true)
	r.On, r.At, r.Ver = true, stamp(), ""
	if m.Get != nil && m.Get.Sha != "" {
		if b, err := os.ReadFile(file); err == nil && sha(b) == m.Get.Sha {
			r.Ver = m.Get.Sha
		}
	}
	if len(m.Same) > 0 && !e.St.Plain {
		// Another version than this setup was made with stays as it came.
		if err := e.tune(m, true, false); err != nil && err != errSame {
			return m.ID, err
		}
	}
	return m.ID, e.save()
}

// Remove takes out what this app put in for one mod, and what it cannot be sure of stays.
func (e *Engine) Remove(id string) error {
	e.mu.Lock()
	defer e.mu.Unlock()
	if err := e.ready(); err != nil {
		return err
	}
	m := Find(id)
	if m == nil {
		return errors.New("I don't know that mod.")
	}
	e.want(id, false)
	when := stamp()
	out := func(p, rel string) error {
		return move(p, filepath.Join(e.Store, "removed", when, filepath.FromSlash(rel)))
	}
	if m.Main != "" {
		for _, f := range append([]string{m.Main}, m.Files...) {
			if exists(e.at(f)) && (f == m.Main || !e.usedBy(f, id)) {
				if err := out(e.at(f), f); err != nil {
					return err
				}
			}
		}
		if err := e.unpark(m); err != nil {
			return err
		}
		delete(e.St.Mods, id)
		return e.save()
	}
	r := e.rec(id)
	for _, f := range m.Switch {
		for _, p := range []string{e.at(f), e.offPath(id, f)} {
			if exists(p) {
				if err := out(p, f); err != nil {
					return err
				}
			}
		}
	}
	for f, h := range r.Files {
		if e.usedBy(f, id) {
			continue
		}
		b, err := os.ReadFile(e.at(f))
		if err != nil || sha(b) != h {
			continue // gone, or changed by the player or the mod: theirs
		}
		if from, has := e.St.Saved[f]; has { // there was another one before: back to that
			old, err := os.ReadFile(filepath.Join(e.Store, filepath.FromSlash(from)))
			if err == nil && !isIn(m.Switch, f) {
				if err = put(e.at(f), old); err != nil {
					return err
				}
				continue
			}
		}
		if err := out(e.at(f), f); err != nil {
			return err
		}
	}
	delete(e.St.Mods, id)
	return e.save()
}
func isIn(l []string, s string) bool {
	for _, v := range l {
		if strings.EqualFold(v, s) {
			return true
		}
	}
	return false
}
func (e *Engine) usedBy(rel, not string) bool {
	for id, r := range e.St.Mods {
		if id != not && r.Files[rel] != "" {
			return true
		}
	}
	return false
}

func ours(id, f string) bool { m := Find(id); return m != nil && isIn(m.Files, f) }

// Undo puts every file back as it was before this app touched anything.
func (e *Engine) Undo() error {
	e.mu.Lock()
	defer e.mu.Unlock()
	if err := e.ready(); err != nil {
		return err
	}
	when := stamp()
	for id, r := range e.St.Mods {
		for f, h := range r.Files {
			b, err := os.ReadFile(e.at(f))
			if err != nil {
				continue
			}
			if _, has := e.St.Saved[f]; !has && sha(b) != h && !ours(id, f) {
				continue
			}
			if err = move(e.at(f), filepath.Join(e.Store, "removed", when, filepath.FromSlash(f))); err != nil {
				return err
			}
		}
		if m := Find(id); m != nil {
			if err := e.unpark(m); err != nil {
				return err
			}
			for _, f := range m.Switch { // was only switched off
				if p := e.offPath(id, f); exists(p) && r.Files[f] == "" {
					if err := move(p, e.at(f)); err != nil {
						return err
					}
				}
			}
		}
	}
	for f, from := range e.St.Saved {
		b, err := os.ReadFile(filepath.Join(e.Store, filepath.FromSlash(from)))
		if err != nil {
			return err
		}
		if err = put(e.at(f), b); err != nil {
			return err
		}
	}
	for i := range Catalog { // what stays is not ours to work on
		if m := &Catalog[i]; m.Main != "" {
			e.want(m.ID, false)
		} else if e.isOn(m) {
			e.want(m.ID+" tune", false)
		}
	}
	e.St.Mods, e.St.Saved = map[string]*Rec{}, map[string]string{}
	_ = os.Rename(filepath.Join(e.Store, "before"), filepath.Join(e.Store, "before-"+when))
	return e.save()
}

// Report makes one zip to send when something is wrong: logs and a list, with the PC's user name taken out.
func (e *Engine) Report(to, user string) error {
	e.mu.Lock()
	defer e.mu.Unlock()
	if !IsRoot(e.St.Root) {
		return errors.New("I can't find VODKA. Pick its folder first.")
	}
	hide := func(b []byte) []byte {
		if len(user) > 2 {
			b = bytes.ReplaceAll(b, []byte(user), []byte("USER"))
			b = bytes.ReplaceAll(b, []byte(strings.ToUpper(user)), []byte("USER"))
			b = bytes.ReplaceAll(b, []byte(strings.ToLower(user)), []byte("USER"))
		}
		return b
	}
	var buf bytes.Buffer
	z := zip.NewWriter(&buf)
	add := func(n string, b []byte) {
		if w, err := z.Create(n); err == nil {
			_, _ = w.Write(hide(b))
		}
	}
	for _, f := range []string{"vise.log", "shvi/shvi.log"} {
		if b, err := os.ReadFile(e.at(f)); err == nil {
			if len(b) > 4<<20 {
				b = b[len(b)-4<<20:]
			}
			add(path.Base(f), b)
		}
	}
	b, _ := json.MarshalIndent(e.St, "", "  ")
	add("app.json", b)
	var l strings.Builder
	fmt.Fprintf(&l, "app %s\n", AppVersion)
	for _, d := range []string{".", "scripts", "scripts/lib", "plugins", "mods", "shvi/plugins"} {
		f, _ := os.ReadDir(e.at(d))
		for _, x := range f {
			if i, err := x.Info(); err == nil && !x.IsDir() {
				fmt.Fprintf(&l, "%10d %s %s/%s\n", i.Size(), i.ModTime().Format("2006-01-02 15:04"), d, x.Name())
			}
		}
	}
	add("files.txt", []byte(l.String()))
	if err := z.Close(); err != nil {
		return err
	}
	return put(to, buf.Bytes())
}

// SetPad keeps whose buttons to show, and says the same to the Opps app.
func (e *Engine) SetPad(p string) error {
	if p != "ps" && p != "xbox" {
		return errors.New("I don't know that controller.")
	}
	e.mu.Lock()
	e.St.Pad = p
	err := e.save()
	on := IsRoot(e.St.Root) && e.isOn(Find("beef")) && (e.Running == nil || !e.Running())
	e.mu.Unlock()
	if err == nil && on {
		err = e.Set("beef", map[string]any{"ps_buttons": p == "ps"})
	}
	return err
}

// Exists is exists, for the window.
func Exists(p string) bool { return exists(p) }
