package main

import (
	"encoding/json"
	"net/http"
	"os"
	"path"
	"strings"

	"thesetup/core"
)

// For looking at the pages without Windows: go run . <folder with a vodka.exe> <store> <downloads>
func main() {
	if len(os.Args) > 4 { // downloads out of a folder
		d := os.Args[4]
		go func() { panic(http.ListenAndServe("127.0.0.1:8098", http.FileServer(http.Dir(d)))) }()
		for i := range core.Catalog {
			if g := core.Catalog[i].Get; g != nil {
				g.URL = "http://127.0.0.1:8098/" + path.Base(g.URL)
			}
		}
	}
	run := false
	a, err := NewApp(os.Args[2], func() bool { return run }, Sys{FindRoot: func() string { return os.Args[1] }, PickRoot: func() (string, error) { return os.Args[1], nil },
		OpenURL: func(string) error { return nil }, Downloads: func() string { return os.Args[3] }, Desktop: func() string { return os.Args[2] }, User: "nobody"})
	if err != nil {
		panic(err)
	}
	http.HandleFunc("/", func(w http.ResponseWriter, _ *http.Request) {
		_, _ = w.Write([]byte(strings.Replace(page, "<script>", `<script>window.call=(m,a)=>fetch('/call',{method:'POST',body:JSON.stringify([m,a])}).then(r=>r.text())</script><script>`, 1)))
	})
	http.HandleFunc("/run", func(http.ResponseWriter, *http.Request) { run = !run })
	http.HandleFunc("/call", func(w http.ResponseWriter, r *http.Request) {
		var l [2]string
		_ = json.NewDecoder(r.Body).Decode(&l)
		_, _ = w.Write([]byte(a.Call(l[0], l[1])))
	})
	panic(http.ListenAndServe("127.0.0.1:8099", nil))
}
