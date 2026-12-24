package core

import "testing"

// Total Pain's settings only go in where Total Pain is.
func TestPainNear(t *testing.T) {
	e, root := game(t)
	ok(t, e.Turn("painstart", true))
	const f = "Total Pain R61/runtime/pcport_slowmo/total_pain_settings.json"
	if rd(root, f) != "<none>" {
		t.Error("made Total Pain's folder")
	}
	ok(t, e.Turn("painstart", false))
	w(t, root, "Total Pain R61/manifest.json", "{}")
	w(t, root, f, "theirs")
	ok(t, e.Turn("painstart", true))
	if rd(root, f) != "theirs" {
		t.Error("went over theirs")
	}
}
