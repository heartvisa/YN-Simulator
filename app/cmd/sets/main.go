package main

import (
	"encoding/json"
	"os"
	"thesetup/core"
)

// The settings every mod of ours has, with what they start at: for the guide.
func main() {
	out := map[string]any{}
	for i := range core.Catalog {
		m := &core.Catalog[i]
		x := map[string]any{"settings": m.Settings, "same": m.SameText}
		if m.Main != "" {
			b, _ := os.ReadFile("payload/" + m.Main)
			x["def"] = core.ReadSettings(string(b), m.Settings)
		}
		out[m.ID] = x
	}
	_ = json.NewEncoder(os.Stdout).Encode(out)
}
