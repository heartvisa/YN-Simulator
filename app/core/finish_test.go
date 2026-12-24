package core

import (
	"os"
	"testing"
	"time"
)

func TestFinish(t *testing.T) {
	Settle = 0
	defer func() { Settle = 12 * time.Second }()
	e, root := game(t)
	did := func(want int) {
		t.Helper()
		if d := e.Finish(); len(d) != want {
			t.Error("did", d)
		}
	}
	pain := func(s string) {
		w(t, root, "Total Pain R61/TotalPain.component", s)
		w(t, root, "Total Pain R61/manifest.json", "{}")
		w(t, root, "mods/TotalPain.dll", s)
	}
	did(0)
	pain("1") // its installer
	did(1)
	if rd(root, "mods/TotalPain.dll") != "<none>" || rd(root, "mods/total-pain-late.dll") == "<none>" || rd(root, "Total Pain R61/runtime/pcport_slowmo/total_pain_settings.json") == "<none>" {
		t.Error("not fixed")
	}
	did(0)
	pain("2") // an update of it
	did(1)
	if rd(root, "mods/TotalPain.dll") != "<none>" {
		t.Error("not fixed again")
	}
	ok(t, e.Turn("painstart", false)) // turned off stays off
	did(0)
	ok(t, e.Turn("painstart", true))
	ok(t, e.Remove("painstart"))
	did(0)

	w(t, root, "mods/homestead.dll", "h") // the safe needs VISE too
	did(0)
	for _, f := range Find("vise").Switch {
		w(t, root, f, "v")
	}
	did(1)
	if !e.isOn(Find("safe")) {
		t.Error("no safe")
	}

	// put in by hand: not without asking, then again when its files come back plain
	w(t, root, "mods/GunEcho.asi", "g1")
	w(t, root, "mods/GunEcho.ini", "volume=1.0\nshot_boost=1.0\nbody=1.0\n")
	did(0)
	if !st(e, "gunecho").Bare {
		t.Error("does not say it is plain")
	}
	ok(t, e.Tune("gunecho", true))
	w(t, root, "mods/GunEcho.ini", "volume=0.9\nshot_boost=0.7\nbody=0.25\n") // the player's own
	did(0)
	w(t, root, "mods/GunEcho.asi", "g2")
	did(1)
	if s := rd(root, "mods/GunEcho.ini"); s != "volume=0.5\nshot_boost=0.7\nbody=0.25\n" {
		t.Error(s)
	}
	ok(t, e.Tune("gunecho", false))
	w(t, root, "mods/GunEcho.asi", "g3")
	did(0)

	// another version than the changes were made for: it says so
	_, err := e.Install("arms", zipOf(t, "arms.zip", map[string]string{"scripts/vente_armes.luau": "other"}))
	ok(t, err)
	if s := st(e, "arms"); !s.Miss || !s.On {
		t.Error("does not say it is another version")
	}
	did(0)
	ok(t, e.Undo())
	did(0)
}
func TestFinishWaits(t *testing.T) {
	e, root := game(t)
	w(t, root, "Total Pain R61/TotalPain.component", "1")
	w(t, root, "mods/TotalPain.dll", "1")
	if len(e.Finish()) != 0 || rd(root, "mods/TotalPain.dll") != "1" {
		t.Error("did not wait for the installer")
	}
	e.St.Plain, Settle = true, 0
	defer func() { Settle = 12 * time.Second }()
	if len(e.Finish()) != 0 {
		t.Error("went in without being asked")
	}
}

func TestWrongVersion(t *testing.T) {
	if _, err := os.Stat("../testdata/zips"); err != nil {
		t.Skip("needs the mods' own zips")
	}
	const zips = "../testdata/zips/"
	e, root := game(t)
	if _, err := e.Install("", zips+"TAMED-0.7.51-beta.zip"); err != nil {
		t.Fatal(err)
	}
	if st(e, "tamed").Wrong == "" {
		t.Error("does not say 0.7.51 is a problem")
	}
	w(t, root, "mods/TAMED/pets.txt", "mine")
	for _, s := range e.List(zips) {
		if s.ID == "tamed" && s.Found != "TAMED-0.7.44-beta.zip" {
			t.Error("found", s.Found)
		}
	}
	_, err := e.Install("tamed", zips+"TAMED-0.7.44-beta.zip")
	ok(t, err)
	if s := st(e, "tamed"); s.Wrong != "" || !s.On || rd(root, "mods/TAMED/pets.txt") != "mine" {
		t.Error("0.7.44 did not go in right", s.Wrong)
	}
}
