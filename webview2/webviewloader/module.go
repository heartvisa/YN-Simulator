package webviewloader

// Changed for YN Simulator: Microsoft's WebView2Loader.dll is saved as a normal file and
// loaded by Windows from there. The original loads it straight from memory.

import (
	"bytes"
	"fmt"
	"os"
	"path/filepath"
	"sync"
	"unsafe"

	"golang.org/x/sys/windows"
)

// Dir is the full path of the folder the loader is kept in. Set it before opening a window.
var Dir string

var (
	once   sync.Once
	create *windows.Proc
	failed error
)

func load() error {
	once.Do(func() {
		if !filepath.IsAbs(Dir) {
			failed = fmt.Errorf("no folder set for WebView2Loader.dll")
			return
		}
		p := filepath.Join(Dir, "WebView2Loader.dll")
		if b, err := os.ReadFile(p); err != nil || !bytes.Equal(b, WebView2Loader) {
			if failed = os.MkdirAll(Dir, 0o755); failed != nil {
				return
			}
			if failed = os.WriteFile(p, WebView2Loader, 0o644); failed != nil {
				return
			}
		}
		d, err := windows.LoadDLL(p)
		if err != nil {
			failed = err
			return
		}
		create, failed = d.FindProc("CreateCoreWebView2EnvironmentWithOptions")
	})
	return failed
}

// CreateCoreWebView2EnvironmentWithOptions opens the WebView2 that comes with Windows.
func CreateCoreWebView2EnvironmentWithOptions(browserExecutableFolder, userDataFolder *uint16, environmentOptions uintptr, environmentCompletedHandle uintptr) (uintptr, error) {
	if err := load(); err != nil {
		return 0, err
	}
	r, _, _ := create.Call(uintptr(unsafe.Pointer(browserExecutableFolder)), uintptr(unsafe.Pointer(userDataFolder)), environmentOptions, environmentCompletedHandle)
	return r, nil
}
