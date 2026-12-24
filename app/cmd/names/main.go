// names writes the mod list as JSON, for the guide.
package main

import (
	"encoding/json"
	"os"

	"thesetup/core"
)

func main() {
	var l []map[string]any
	for _, m := range core.Catalog {
		b, _ := json.Marshal(m)
		x := map[string]any{}
		_ = json.Unmarshal(b, &x)
		x["auto"] = m.Get != nil || m.Main != ""
		l = append(l, x)
	}
	_ = json.NewEncoder(os.Stdout).Encode(l)
}
