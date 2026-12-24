package main

import (
	"fmt"
	"os"

	"thesetup/core"
)

// Reads only: what the app would show for a folder.
func main() {
	e, _ := core.New(os.Args[2], os.DirFS(os.Args[3]), nil)
	e.St.Root = os.Args[1]
	for _, s := range e.List(os.Args[1]) {
		fmt.Println(s.ID, "on", s.On, "here", s.Here, "other", s.Other, "missing", s.Missing, s.Values)
	}
}
