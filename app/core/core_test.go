package core

import (
	"archive/zip"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func game(t *testing.T) (*Engine, string) {
	t.Helper()
	root := filepath.Join(t.TempDir(), "VO DKA")
	_ = os.MkdirAll(root, 0o755)
	w(t, root, "vodka.exe", "exe")
	e, err := New(filepath.Join(t.TempDir(), "store"), os.DirFS("../payload"), func() bool { return false })
	if err != nil {
		t.Fatal(err)
	}
	if err = e.SetRoot(root); err != nil {
		t.Fatal(err)
	}
	return e, root
}
func w(t *testing.T, root, rel, s string) {
	t.Helper()
	p := filepath.Join(root, filepath.FromSlash(rel))
	_ = os.MkdirAll(filepath.Dir(p), 0o755)
	if err := os.WriteFile(p, []byte(s), 0o644); err != nil {
		t.Fatal(err)
	}
}
func rd(root, rel string) string {
	b, err := os.ReadFile(filepath.Join(root, filepath.FromSlash(rel)))
	if err != nil {
		return "<none>"
	}
	return string(b)
}
func tree(root string) map[string]string {
	m := map[string]string{}
	_ = filepath.Walk(root, func(p string, i os.FileInfo, _ error) error {
		if !i.IsDir() {
			r, _ := filepath.Rel(root, p)
			b, _ := os.ReadFile(p)
			m[filepath.ToSlash(r)] = sha(b)
		}
		return nil
	})
	return m
}
func same(t *testing.T, a, b map[string]string, what string) {
	t.Helper()
	for k, v := range a {
		if b[k] != v {
			t.Errorf("%s: %s is not as it was", what, k)
		}
	}
	for k := range b {
		if a[k] == "" {
			t.Errorf("%s: %s is left over", what, k)
		}
	}
}
func ok(t *testing.T, err error) {
	t.Helper()
	if err != nil {
		t.Fatal(err)
	}
}
func zipOf(t *testing.T, name string, f map[string]string) string {
	p := filepath.Join(t.TempDir(), name)
	o, _ := os.Create(p)
	z := zip.NewWriter(o)
	for n, s := range f {
		x, err := z.Create(n)
		ok(t, err)
		_, _ = x.Write([]byte(s))
	}
	ok(t, z.Close())
	ok(t, o.Close())
	return p
}
func st(e *Engine, id string) Status {
	for _, s := range e.List("") {
		if s.ID == id {
			return s
		}
	}
	return Status{}
}

func TestEveryMineHasItsFilesAndSettings(t *testing.T) {
	e, _ := game(t)
	for _, m := range Catalog {
		if m.Main == "" {
			if len(m.Switch) == 0 {
				t.Error(m.ID, "has no switch")
			}
			continue
		}
		for _, f := range m.Files {
			if _, err := e.payload(f); err != nil {
				t.Error(err)
			}
		}
		src, def, err := e.built(&m)
		ok(t, err)
		for _, s := range m.Settings {
			v, has := def[s.Key]
			if !has {
				t.Error(m.ID, s.Key, "not in the script")
				continue
			}
			if f, is := v.(float64); is && (f*s.Scale < s.Min || f*s.Scale > s.Max) {
				t.Error(m.ID, s.Key, f, "is outside its own slider")
			}
		}
		if len(m.Settings) == 0 {
			continue
		}
		if got, err := WriteSettings(src, m.Settings, def); err != nil || len(ReadSettings(got, m.Settings)) != len(m.Settings) {
			t.Error(m.ID, "does not read back", err)
		}
	}
}
func TestOnOffKeepsSettings(t *testing.T) {
	for _, id := range []string{"beef", "hurt", "broke", "robbery", "defense", "sign", "safe", "repair", "focus", "fair"} {
		e, root := game(t)
		before := tree(root)
		ok(t, e.Turn(id, true))
		if s := st(e, id); !s.On || s.Other {
			t.Error(id, "is not on", s.Other)
		}
		m := Find(id)
		k := m.Settings[0]
		v := any(k.Max / k.Scale)
		if k.Kind == "bool" {
			v = false
		}
		ok(t, e.Set(id, map[string]any{k.Key: v}))
		ok(t, e.Turn(id, false))
		same(t, before, tree(root), id+" off")
		ok(t, e.Turn(id, true))
		if g := st(e, id).Values[k.Key]; g != v {
			t.Error(id, "lost a setting", g, v)
		}
		ok(t, e.Remove(id))
		same(t, before, tree(root), id+" removed")
		if g := st(e, id); g.Values[k.Key] != g.Default[k.Key] {
			t.Error("removed, but the settings stayed")
		}
	}
}
func TestTheirOwnCopyIsKept(t *testing.T) {
	e, root := game(t)
	old := strings.Replace(payload(t, "scripts/hurt.luau"), "bleed_out_s = 180", "bleed_out_s = 240", 1) + "-- mine\n"
	w(t, root, "scripts/hurt.luau", old)
	before := tree(root)
	if s := st(e, "hurt"); !s.On || !s.Other || s.Values["bleed_out_s"] != 240.0 {
		t.Fatal("not seen", s.On, s.Other, s.Values)
	}
	ok(t, e.Turn("hurt", true))
	if s := st(e, "hurt"); s.Other || s.Values["bleed_out_s"] != 240.0 {
		t.Fatal("settings not taken along", s.Values)
	}
	ok(t, e.Undo())
	same(t, before, tree(root), "undo")
}
func payload(t *testing.T, f string) string {
	b, err := os.ReadFile("../payload/" + f)
	ok(t, err)
	return string(b)
}
func TestBadValues(t *testing.T) {
	e, root := game(t)
	ok(t, e.Turn("hurt", true))
	if e.Set("hurt", map[string]any{"bleed_out_s": "os.execute()"}) == nil {
		t.Error("text went into a script")
	}
	ok(t, e.Set("hurt", map[string]any{"bleed_out_s": 1e9, "nope": 3.0}))
	if !strings.Contains(rd(root, "scripts/hurt.luau"), "bleed_out_s = 600,") {
		t.Error("not held to its most")
	}
}
func TestGameOpen(t *testing.T) {
	e, root := game(t)
	b := tree(root)
	e.Running = func() bool { return true }
	for _, err := range []error{e.Turn("beef", true), e.Set("hurt", map[string]any{"heal_to": 1.0}), e.Remove("hurt"), e.Undo()} {
		if _, is := err.(Busy); !is {
			t.Error("did something with the game open", err)
		}
	}
	same(t, b, tree(root), "open")
}

func TestBadDownloads(t *testing.T) {
	e, root := game(t)
	b := tree(root)
	for n, f := range map[string]map[string]string{
		"out.zip":    {"../../evil/xinput1_4.dll": "x", "vise_core.dll": "c", "plugins/vise-luau.asi": "l"},
		"drive.zip":  {"C:/x/zoelife.asi": "x"},
		"random.zip": {"notes.txt": "x"},
		"home.zip":   {"H/Homestead.exe": "x", "H/Player/homestead.dll": "x"},
		"src.zip":    {"ZoeLife-main/corner_selling.cpp": "x"},
	} {
		if _, err := e.Install("", zipOf(t, n, f)); err == nil {
			t.Error(n, "went in")
		}
	}
	if _, err := e.Install("zoelife", zipOf(t, "wrong.zip", map[string]string{"a/VIbrant.asi": "x"})); err == nil {
		t.Error("another mod went in as ZoeLife")
	}
	x := filepath.Join(t.TempDir(), "half.zip")
	_ = os.WriteFile(x, []byte("PK\x03\x04half"), 0o644)
	if _, err := e.Install("", x); err == nil {
		t.Error("half a zip went in")
	}
	same(t, b, tree(root), "bad downloads")
}
func TestSingleFile(t *testing.T) {
	e, root := game(t)
	p := filepath.Join(t.TempDir(), "sorryofficer.luau")
	_ = os.WriteFile(p, []byte("cop"), 0o644)
	id, err := e.Install("", p)
	ok(t, err)
	if id != "officer" || rd(root, "scripts/sorryofficer.luau") != "cop" {
		t.Error(id)
	}
	if s := st(e, "officer"); len(s.Missing) != 1 || s.Missing[0] != "VISE" {
		t.Error("does not say it needs VISE", s.Missing)
	}
}
func TestBrokenState(t *testing.T) {
	d := t.TempDir()
	_ = os.WriteFile(filepath.Join(d, "state.json"), []byte("{half"), 0o644)
	e, err := New(d, os.DirFS("../payload"), nil)
	ok(t, err)
	if e.St.Mods == nil || e.St.Root != "" {
		t.Error("did not start again")
	}
}
func TestReportHidesName(t *testing.T) {
	e, root := game(t)
	w(t, root, "vise.log", `C:\Users\Someone\x`)
	p := filepath.Join(t.TempDir(), "r.zip")
	ok(t, e.Report(p, "Someone"))
	z, err := zip.OpenReader(p)
	ok(t, err)
	defer z.Close()
	for _, f := range z.File {
		r, _ := f.Open()
		b := make([]byte, 1<<16)
		n, _ := r.Read(b)
		if strings.Contains(string(b[:n]), "Someone") {
			t.Error(f.Name, "has the name in it")
		}
	}
}

const zips = "../testdata/zips/"

// Each exact download, by the mod it is.
func dl(t *testing.T, m *Mod) string {
	n := map[string]string{"arms": "arms.zip", "tamed": "TAMED-0.7.44-beta.zip", "selector": "Selector-1.0.3.zip"}[m.ID]
	if m.Get != nil {
		n = filepath.Base(m.Get.URL)
	}
	if n == "" {
		return ""
	}
	b, err := os.ReadFile(zips + n)
	ok(t, err)
	if m.Get != nil && (sha(b) != m.Get.Sha || int64(len(b)) != m.Get.Size) {
		t.Error(m.ID, "is another file", len(b))
	}
	return zips + n
}

const his = "../testdata/ref/"

// Files the game or the mods write themselves, or that his copy has from an older version.
var own = map[string]bool{"shvi/plugins/zoelife_life.ini": true, "scripts/sorryofficer.luau": true, "scripts/robbery.luau": true, "vise.ini": true, "mods/VarIableWeather.ini": true, "scripts/.data/agiis_euphoria.json": true, "scripts/beef.luau": true, "scripts/hurt.luau": true, "scripts/broke_mode.luau": true, "scripts/drive_focus.luau": true,
	"mods/README.txt": true, "shvi/plugins/zoelife.ini": true, "vise-bundle.json": true}

// without its comments
func bare(s string) string {
	s = strings.ReplaceAll(s, "\r", "")
	if strings.Contains(s, "\x00") {
		return s
	}
	var o []string
	for _, l := range strings.Split(s, "\n") {
		l, _, _ = strings.Cut(l, "--")
		if l = strings.TrimSpace(l); l != "" && l[0] != ';' {
			o = append(o, l)
		}
	}
	return strings.Join(o, "\n")
}
func like(t *testing.T, root string) {
	t.Helper()
	for f, h := range tree(root) {
		if strings.HasSuffix(fmt.Sprint(f), "safe.luau") {
			continue // the place of his own safe stays with him
		}
		if own[f] || strings.HasSuffix(f, ".png") || strings.Contains(f, "ExtendedShops/") || strings.Contains(f, "modmee_") || strings.Contains(f, "/examples/") || strings.Contains(f, ".disabled/") || f == "vodka.exe" {
			continue
		}
		b, err := os.ReadFile(his + f)
		if err != nil {
			t.Log("not in his:", f)
		} else if sha(b) != h && bare(string(b)) != bare(rd(root, f)) {
			t.Error(f, "is not like his")
		}
	}
}
func everything(t *testing.T, e *Engine, root string) {
	t.Helper()
	for i := range Catalog {
		m := &Catalog[i]
		if m.Main != "" {
			ok(t, e.Turn(m.ID, true))
		} else if f := dl(t, m); f != "" {
			_, err := e.Install(m.ID, f)
			if err != nil {
				t.Fatal(m.ID, err)
			}
		} else {
			continue
		}
		if s := st(e, m.ID); !s.On || s.Old || s.Other || (s.Tunable && s.Tuned == e.St.Plain) {
			t.Error(m.ID, "on", s.On, "old", s.Old, "other", s.Other, "tuned", s.Tuned)
		}
	}
}
func TestSameAsMine(t *testing.T) {
	if _, err := os.Stat(zips); err != nil {
		t.Skip()
	}
	for _, plain := range []bool{false, true} {
		e, root := game(t)
		w(t, root, "mods/TotalPain.dll", "pain")
		w(t, root, "Total Pain R61/manifest.json", "{}")
		w(t, root, "Total Pain R61/TotalPain.component", "pain")
		ok(t, e.SetSame(!plain))
		before := tree(root)
		everything(t, e, root)
		if plain {
			for i := range Catalog {
				if m := &Catalog[i]; len(m.Same) > 0 && st(e, m.ID).On {
					a := tree(root)
					ok(t, e.Tune(m.ID, true))
					if !st(e, m.ID).Tuned {
						t.Error(m.ID, "is not tuned")
					}
					if m.ID != "euphoria" && m.ID != "backpack" {
						ok(t, e.Tune(m.ID, false))
						b := tree(root)
						for _, x := range []map[string]string{a, b} {
							delete(x, "plugins/prone-firing.ini")
							delete(x, "shvi/plugins/zoelife_life.ini")
							delete(x, "plugins/modmee.ini")
							delete(x, "plugins/ExtendedShops/ExtendedShops.ini")
							delete(x, "Total Pain R61/runtime/pcport_slowmo/total_pain_settings.json")
							delete(x, "plugins/ExtendedShops/data/install_check_seen.txt")
						} // made by this app, and harmless
						same(t, a, b, m.ID+" tuned and back")
						ok(t, e.Tune(m.ID, true))
					}
				}
			}
		}
		like(t, root)
		if !strings.Contains(rd(root, "shvi/plugins/zoelife_life.ini"), "dirty_on=1") || !strings.Contains(rd(root, "plugins/ExtendedShops/ExtendedShops.ini"), "all_styles_everywhere=1") || !strings.Contains(rd(root, "Total Pain R61/runtime/pcport_slowmo/total_pain_settings.json"), ": 80") {
			t.Error("choices made in the game did not come along")
		}
		if !strings.Contains(rd(root, "vise.ini"), "frame_gen_compat = off") || !strings.Contains(rd(root, "vise.ini"), "enable_overlay = true") || bare(rd(root, "plugins/modmee.ini")) != bare(rd(his, "plugins/modmee.ini")) {
			t.Error("vise or modmee settings", rd(root, "vise.ini"))
		}
		if !strings.Contains(rd(root, "vise.ini"), "max_scripts = 64") || !strings.Contains(rd(root, "shvi/plugins/zoelife.ini"), "dirty_threshold = 2000000000") || rd(root, "mods/TotalPain.dll") != "<none>" {
			t.Error("not set up")
		}
		for f := range tree(his) { // and nothing of his that is missing
			d := strings.SplitN(f, "/", 3)
			if (d[0] == "scripts" || d[0] == "plugins" || d[0] == "mods") && rd(root, f) == "<none>" && !strings.Contains(f, "Backpack") && !strings.Contains(f, "Homestead") && !strings.Contains(f, ".data/") {
				t.Log("only in his:", f)
			}
		}
		if plain { // each one set up like mine again, so off and on is the same
			ok(t, e.SetSame(true))
		}
		mid := tree(root)
		for _, id := range []string{"zoelife", "contractor", "painstart", "slide", "arms"} {
			ok(t, e.Turn(id, false))
			if st(e, id).On {
				t.Error(id, "off is wrong")
			}
			ok(t, e.Turn(id, true))
		}
		same(t, mid, tree(root), "off and on")
		// a file two mods use stays while one of them is there
		ok(t, e.Remove("broke"))
		ok(t, e.Turn("robbery", false))
		if rd(root, "scripts/lib/zoe_notes.luau") == "<none>" {
			t.Error("took a file the others need")
		}
		ok(t, e.Turn("robbery", true))
		w(t, root, "mods/TotalPain.dll", "newer pain") // its installer ran again
		if st(e, "painstart").On {
			t.Error("does not see Total Pain's own starter")
		}
		ok(t, e.Turn("painstart", true))
		if rd(root, "mods/TotalPain.dll") != "<none>" || !st(e, "painstart").On {
			t.Error("two starters")
		}
		ok(t, e.Turn("painstart", false))
		if rd(root, "mods/TotalPain.dll") != "newer pain" {
			t.Error("their starter is gone")
		}
		w(t, root, "mods/TotalPain.dll", "pain")
		ok(t, e.Undo())
		same(t, before, tree(root), "undo all")
	}
	e, root := game(t) // A newer one is left as it came.
	p := filepath.Join(t.TempDir(), "sorryofficer.luau")
	_ = os.WriteFile(p, []byte("new version"), 0o644)
	_, err := e.Install("officer", p)
	ok(t, err)
	if rd(root, "scripts/sorryofficer.luau") != "new version" || e.Tune("officer", true) == nil {
		t.Error("changed a version it does not know")
	}
}

// What 0.8.1 left behind (made by its own engine, OLDOUT) brought up to this one.
func TestUpdate(t *testing.T) {
	o := "../testdata/old"
	if _, err := os.Stat(o + "/root/vodka.exe"); err != nil {
		t.Skip()
	}
	d := t.TempDir()
	ok(t, os.CopyFS(d, os.DirFS(o)))
	root := filepath.Join(d, "root")
	e, err := New(filepath.Join(d, "store"), os.DirFS("../payload"), func() bool { return false })
	ok(t, err)
	e.St.Root = root
	w(t, root, "shvi/plugins/zoelife_life.ini", "heat=3\ndirty_on=0\nrep0=9\n") // somebody who has played
	n := 0
	for i := range Catalog {
		m := &Catalog[i]
		s := st(e, m.ID)
		if !s.Here {
			continue
		}
		if m.Main != "" {
			if s.Other {
				n++
				if s.On {
					ok(t, e.Turn(m.ID, true))
				}
			}
		} else if s.Old {
			n++
			_, err := e.Install(m.ID, dl(t, m))
			ok(t, err)
		}
		if s := st(e, m.ID); s.On && (s.Old || s.Other || (s.Tunable && !s.Tuned)) {
			t.Error(m.ID, "old", s.Old, "other", s.Other, "tuned", s.Tuned)
		}
	}
	t.Log("updated", n)
	like(t, root)
	if v := st(e, "robbery").Values["every_hours"]; v != 9.0 {
		t.Error("their setting is gone", v)
	}
	if v := st(e, "hurt").Values["bleed_out_s"]; v != 240.0 {
		t.Error("their setting is gone", v)
	}
	if v := rd(root, "shvi/plugins/zoelife_life.ini"); v != "heat=3\ndirty_on=1\nrep0=9\n" {
		t.Error("their progress", v)
	}
	i := rd(root, "vise.ini")
	if strings.Count(i, "[luau]") != 1 || !strings.Contains(i, "max_scripts = 64") {
		t.Error(i)
	}
	// Somebody who put a newer one in by hand keeps it.
	w(t, root, "scripts/sorryofficer.luau", "by hand")
	e.St.Mods["officer"].Ver = ""
	if st(e, "officer").Old {
		t.Error("would go over theirs")
	}
	_ = os.Remove(filepath.Join(root, "scripts/sorryofficer.luau"))
	ok(t, e.Undo())
	same(t, map[string]string{"vodka.exe": sha([]byte("exe")), "shvi/plugins/zoelife_life.ini": sha([]byte("heat=3\ndirty_on=0\nrep0=9\n"))}, tree(root), "undo all")
}
func TestFetch(t *testing.T) {
	body := strings.Repeat("x", 200000)
	s := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/a.zip", "/bad.zip", "/long.zip":
			_, _ = w.Write([]byte(body))
		case "/cut.zip":
			w.Header().Set("Content-Length", "300000")
			_, _ = w.Write([]byte(body))
		default:
			w.WriteHeader(404)
		}
	}))
	defer s.Close()
	d := t.TempDir()
	g := &Get{s.URL + "/a.zip", sha([]byte(body)), int64(len(body))}
	var last int64
	p, err := Fetch(g, d, func(n int64) { last = n })
	ok(t, err)
	if b, _ := os.ReadFile(p); string(b) != body || last != g.Size {
		t.Error("not all of it")
	}
	_ = os.Remove(p)
	for _, b := range []*Get{{s.URL + "/bad.zip", "00", g.Size}, {s.URL + "/long.zip", g.Sha, 10}, {s.URL + "/cut.zip", g.Sha, g.Size + 100000}, {s.URL + "/gone.zip", g.Sha, g.Size}} {
		if _, err := Fetch(b, d, func(int64) {}); err == nil {
			t.Error(b.URL, "was taken")
		}
	}
	if l, _ := os.ReadDir(d); len(l) != 0 {
		t.Error("bad downloads are left there")
	}
}

// Extended Shops writes its note with CR LF and looks for it with LF alone, so its own never counts.
func TestShopsNote(t *testing.T) {
	if _, err := os.Stat(zips); err != nil {
		t.Skip()
	}
	const f = "plugins/ExtendedShops/data/install_check_seen.txt"
	e, root := game(t)
	_, err := e.Install("shops", zips+"ExtendedShops-1.3.0.zip")
	ok(t, err)
	for i := 0; i < 2; i++ {
		if rd(root, f) != "mods\\vicehook.dll\n" || !st(e, "shops").Tuned {
			t.Fatalf("%q", rd(root, f))
		}
		w(t, root, f, "mods\\vicehook.dll\r\n")
		if st(e, "shops").Tuned {
			t.Error("the mod's own note counts")
		}
		_, err = e.Install("shops", zips+"ExtendedShops-1.3.0.zip")
		ok(t, err)
	}
	ok(t, e.Tune("shops", false))
	ok(t, e.Tune("shops", true))
}
