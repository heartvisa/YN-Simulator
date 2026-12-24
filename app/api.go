package main

import (
	"embed"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"time"

	"thesetup/core"
)

//go:embed ui/index.html
var page string

//go:embed guide.pdf
var guide []byte

//go:embed all:payload
var packed embed.FS

const Name = "YN Simulator"

// What only Windows can answer.
type Sys struct {
	FindRoot  func() string
	PickRoot  func() (string, error)
	OpenURL   func(string) error
	Downloads func() string
	Desktop   func() string
	User      string
}
type App struct {
	E    *core.Engine
	Sys  Sys
	tmp  string
	part string
	next int

	mu  sync.Mutex
	job Job
}

// Job is the downloads going on. They run beside the window, which asks how far they are.
type Job struct {
	Busy bool     `json:"busy"`
	ID   string   `json:"id"`
	N    int      `json:"n"`
	Of   int      `json:"of"`
	Got  int64    `json:"got"`
	Size int64    `json:"size"`
	Done []string `json:"done"`
	Bad  []string `json:"bad"` // what went wrong, mod by mod
}

func (a *App) set(f func(*Job)) { a.mu.Lock(); f(&a.job); a.mu.Unlock() }

// get downloads and installs mods one after another; our own come out of the app itself.
func (a *App) get(ids []string) error {
	var l []*core.Mod
	for _, id := range ids {
		m := core.Find(id)
		if m == nil || (m.Main == "" && m.Get == nil) {
			return errors.New("The app can't download that one.")
		}
		l = append(l, m)
	}
	if !core.IsRoot(a.E.St.Root) {
		return errors.New("I can't find VODKA. Pick its folder first.")
	}
	if a.running() {
		return core.Busy{}
	}
	// VISE first, the rest runs on it.
	sort.SliceStable(l, func(i, j int) bool { return l[i].ID == "vise" && l[j].ID != "vise" })
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.job.Busy {
		return errors.New("Still working on the last one.")
	}
	a.job = Job{Busy: true, Of: len(l), Done: []string{}, Bad: []string{}}
	go func() {
		dir := filepath.Join(a.E.Store, "downloads")
		for i, m := range l {
			a.set(func(j *Job) { j.ID, j.N, j.Got, j.Size = m.ID, i+1, 0, 0 })
			var err error
			off := a.E.Has(m.ID) && !a.E.On(m.ID) // an update leaves it off
			if m.Main != "" {
				err = a.E.Turn(m.ID, true)
			} else {
				var p string
				a.set(func(j *Job) { j.Size = m.Get.Size })
				if p, err = core.Fetch(m.Get, dir, func(n int64) { a.set(func(j *Job) { j.Got = n }) }); err == nil {
					_, err = a.E.Install(m.ID, p)
					_ = os.Remove(p)
				}
				if off && err == nil {
					err = a.E.Turn(m.ID, false)
				}
			}
			a.set(func(j *Job) {
				if err != nil {
					j.Bad = append(j.Bad, m.Name+": "+say(err))
				} else {
					j.Done = append(j.Done, m.Name)
				}
			})
		}
		a.set(func(j *Job) { j.Busy = false })
	}()
	return nil
}

func NewApp(store string, running func() bool, s Sys) (*App, error) {
	p, err := fs.Sub(packed, "payload")
	if err != nil {
		return nil, err
	}
	e, err := core.New(store, p, running)
	if err != nil {
		return nil, err
	}
	a := &App{E: e, Sys: s, tmp: filepath.Join(store, "incoming")}
	_ = os.RemoveAll(a.tmp)
	if !core.IsRoot(e.St.Root) {
		if r := s.FindRoot(); core.IsRoot(r) {
			_ = e.SetRoot(r)
		}
	}
	return a, nil
}

type args struct {
	ID   string         `json:"id"`
	On   bool           `json:"on"`
	Vals map[string]any `json:"vals"`
	Name string         `json:"name"`
	N    int            `json:"n"`
	Data string         `json:"data"`
	IDs  []string       `json:"ids"`
}

func (a *App) Call(method, raw string) string {
	var out any
	var g args
	err := json.Unmarshal([]byte(raw), &g)
	if err == nil {
		out, err = a.do(method, g)
	}
	r := map[string]any{"ok": out}
	if err != nil {
		r = map[string]any{"error": say(err)}
	}
	b, _ := json.Marshal(r)
	return string(b)
}
func say(err error) string {
	var p *fs.PathError
	if m := err.Error(); !errors.As(err, &p) && !strings.Contains(m, "Access is denied") {
		return m
	}
	return "Windows wouldn't let me change " + filepath.Base(pathOf(err)) + ". Make sure the game is closed, then try again."
}
func pathOf(err error) string {
	var p *fs.PathError
	if errors.As(err, &p) {
		return p.Path
	}
	var l *os.LinkError
	if errors.As(err, &l) {
		return l.New
	}
	return "a file"
}
func clean(n string) (string, error) {
	n = filepath.Base(strings.ReplaceAll(n, "\\", "/"))
	if n == "." || n == ".." || n == "/" || strings.ContainsAny(n, ":*?\"<>|\x00") {
		return "", errors.New("I can't use that file's name.")
	}
	return n, nil
}
func pad(p string) string {
	if p == "" {
		return "ps"
	}
	return p
}
func (a *App) running() bool { return a.E.Running != nil && a.E.Running() }

func (a *App) do(m string, g args) (any, error) {
	e := a.E
	switch m {
	case "state":
		root := e.St.Root
		if !core.IsRoot(root) {
			root = ""
		}
		return map[string]any{"root": root, "running": a.running(), "version": core.AppVersion, "same": !e.St.Plain, "tester": e.St.Tester, "pad": pad(e.St.Pad), "mods": e.List(a.Sys.Downloads())}, nil
	case "tick":
		a.mu.Lock()
		busy := a.job.Busy
		a.mu.Unlock()
		var did []string
		if !busy {
			did = e.Finish()
		}
		t := ""
		if i, err := os.Stat(a.Sys.Downloads()); err == nil {
			t = i.ModTime().String()
		}
		return []any{a.running(), core.IsRoot(e.St.Root), t + e.Sig(), did}, nil
	case "get":
		return nil, a.get(g.IDs)
	case "job":
		a.mu.Lock()
		defer a.mu.Unlock()
		return a.job, nil
	case "tune":
		return nil, e.Tune(g.ID, g.On)
	case "tester":
		return nil, e.SetTester(g.On)
	case "pad":
		return nil, e.SetPad(g.Name)
	case "guide":
		p := filepath.Join(e.Store, Name+" - The Full Guide.pdf")
		if err := os.WriteFile(p, guide, 0o644); err != nil {
			if _, e2 := os.Stat(p); e2 != nil { // an open reader can hold it
				return nil, err
			}
		}
		return nil, a.Sys.OpenURL(p)
	case "same":
		return nil, e.SetSame(g.On)
	case "turn":
		return nil, e.Turn(g.ID, g.On)
	case "set":
		return nil, e.Set(g.ID, g.Vals)
	case "remove":
		return nil, e.Remove(g.ID)
	case "undo":
		return nil, e.Undo()
	case "pickRoot":
		d, err := a.Sys.PickRoot()
		if err != nil || d == "" {
			return nil, err
		}
		return nil, e.SetRoot(d)
	case "url":
		if x := core.Find(g.ID); x != nil && strings.HasPrefix(x.URL, "https://") {
			return nil, a.Sys.OpenURL(x.URL)
		}
		return nil, errors.New("I don't have a page for that one.")
	case "folder":
		x := core.Find(g.ID)
		if x == nil || x.Folder == "" || !core.IsRoot(e.St.Root) {
			return nil, errors.New("I don't have a folder for that one.")
		}
		d := filepath.Join(e.St.Root, filepath.FromSlash(x.Folder))
		if err := os.MkdirAll(d, 0o755); err != nil {
			return nil, err
		}
		return nil, a.Sys.OpenURL(d)
	case "chunk":
		n, err := clean(g.Name)
		if err != nil {
			return nil, err
		}
		b, err := base64.StdEncoding.DecodeString(g.Data)
		if err != nil {
			return nil, err
		}
		if g.N == 0 {
			_ = os.RemoveAll(a.tmp)
			if err = os.MkdirAll(a.tmp, 0o755); err != nil {
				return nil, err
			}
			a.part, a.next = n, 0
		}
		if n != a.part || g.N != a.next {
			return nil, errors.New("That got mixed up. Drop it again.")
		}
		a.next++
		f, err := os.OpenFile(filepath.Join(a.tmp, n), os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0o644)
		if err != nil {
			return nil, err
		}
		_, err = f.Write(b)
		if c := f.Close(); err == nil {
			err = c
		}
		return nil, err
	case "install":
		n, err := clean(g.Name)
		if err != nil {
			return nil, err
		}
		defer func() { _ = os.RemoveAll(a.tmp) }()
		return e.Install("", filepath.Join(a.tmp, n))
	case "found":
		for _, s := range e.List(a.Sys.Downloads()) {
			if s.ID == g.ID && s.Found != "" {
				return e.Install(g.ID, filepath.Join(a.Sys.Downloads(), s.Found))
			}
		}
		return nil, errors.New("It isn't in your Downloads anymore.")
	case "report":
		p := filepath.Join(a.Sys.Desktop(), fmt.Sprintf("%s report %s.zip", Name, time.Now().Format("2006-01-02 15.04")))
		return p, e.Report(p, a.Sys.User)
	}
	return nil, errors.New("unknown")
}
