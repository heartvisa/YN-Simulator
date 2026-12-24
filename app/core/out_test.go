package core

import (
	"os"
	"path/filepath"
	"testing"
)

func TestOut(t *testing.T) {
	o := os.Getenv("TREEOUT")
	if o == "" {
		t.Skip()
	}
	_ = os.RemoveAll(o)
	_ = os.MkdirAll(o+"/root", 0o755)
	_ = os.WriteFile(o+"/root/vodka.exe", []byte("exe"), 0o644)
	e, err := New(o+"/store", os.DirFS("../payload"), func() bool { return false })
	ok(t, err)
	ok(t, e.SetRoot(filepath.Join(o, "root")))
	everything(t, e, o+"/root")
}
