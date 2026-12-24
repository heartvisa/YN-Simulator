package main

import (
	"encoding/json"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"syscall"
	"unsafe"

	webview2 "github.com/jchv/go-webview2"
	"github.com/jchv/go-webview2/webviewloader"
	"thesetup/core"
)

var (
	user32   = syscall.NewLazyDLL("user32.dll")
	shell32  = syscall.NewLazyDLL("shell32.dll")
	comdlg32 = syscall.NewLazyDLL("comdlg32.dll")
	ole32    = syscall.NewLazyDLL("ole32.dll")
	hwnd     uintptr
)

func u(s string) *uint16 { p, _ := syscall.UTF16PtrFromString(s); return p }
func box(s string) {
	_, _, _ = user32.NewProc("MessageBoxW").Call(hwnd, uintptr(unsafe.Pointer(u(s))), uintptr(unsafe.Pointer(u(Name))), 0x30)
}

// each running program's name
func programs(f func(name string, pid uint32) bool) {
	h, err := syscall.CreateToolhelp32Snapshot(syscall.TH32CS_SNAPPROCESS, 0)
	if err != nil {
		return
	}
	defer syscall.CloseHandle(h)
	var e syscall.ProcessEntry32
	e.Size = uint32(unsafe.Sizeof(e))
	for err = syscall.Process32First(h, &e); err == nil; err = syscall.Process32Next(h, &e) {
		if !f(strings.ToLower(syscall.UTF16ToString(e.ExeFile[:])), e.ProcessID) {
			return
		}
	}
}
func running() bool {
	on := false
	programs(func(n string, _ uint32) bool {
		on = n == "vodka.exe" || strings.HasPrefix(n, "game_scarlett")
		return !on
	})
	return on
}

func findRoot() string {
	b, err := os.ReadFile(filepath.Join(os.Getenv("APPDATA"), "app.skuza.vodka", "launcher-config.json"))
	if err == nil {
		var c struct {
			Paths struct {
				LarpExe string `json:"larpExe"`
			} `json:"paths"`
		}
		if json.Unmarshal(b, &c) == nil && c.Paths.LarpExe != "" {
			if d := filepath.Dir(c.Paths.LarpExe); core.IsRoot(d) {
				return d
			}
		}
	}
	for _, d := range []string{filepath.Join(os.Getenv("LOCALAPPDATA"), "Programs", "VODKA"), filepath.Join(os.Getenv("LOCALAPPDATA"), "VODKA"), filepath.Join(os.Getenv("ProgramFiles"), "VODKA"), `C:\VODKA`, `D:\VODKA`, `E:\VODKA`} {
		if core.IsRoot(d) {
			return d
		}
	}
	return ""
}

type openName struct {
	size               uint32
	owner, inst        uintptr
	filter, custom     *uint16
	maxCustom, index   uint32
	file               *uint16
	maxFile            uint32
	title              *uint16
	maxTitle           uint32
	dir, caption       *uint16
	flags              uint32
	offset, ext        uint16
	defExt             *uint16
	data, hook         uintptr
	template           *uint16
	reserved           uintptr
	reserved2, flagsEx uint32
}

func pickRoot() (string, error) {
	buf := make([]uint16, 4096)
	f := []uint16{}
	for _, s := range []string{"vodka.exe", "vodka.exe", ""} {
		x, _ := syscall.UTF16FromString(s)
		f = append(f, x...)
	}
	o := openName{owner: hwnd, filter: &f[0], file: &buf[0], maxFile: uint32(len(buf)), caption: u("Pick vodka.exe"), flags: 0x1000 | 0x800 | 0x8 | 0x4 | 0x80000}
	o.size = uint32(unsafe.Sizeof(o))
	r, _, _ := comdlg32.NewProc("GetOpenFileNameW").Call(uintptr(unsafe.Pointer(&o)))
	runtime.KeepAlive(f)
	if r == 0 {
		return "", nil
	}
	return filepath.Dir(syscall.UTF16ToString(buf)), nil
}

type guid struct {
	a    uint32
	b, c uint16
	d    [8]byte
}

func folder(g guid, name string) string {
	var p *uint16
	r, _, _ := shell32.NewProc("SHGetKnownFolderPath").Call(uintptr(unsafe.Pointer(&g)), 0, 0, uintptr(unsafe.Pointer(&p)))
	if r == 0 && p != nil {
		s := syscall.UTF16ToString((*[32768]uint16)(unsafe.Pointer(p))[:])
		_, _, _ = ole32.NewProc("CoTaskMemFree").Call(uintptr(unsafe.Pointer(p)))
		return s
	}
	return filepath.Join(os.Getenv("USERPROFILE"), name)
}

// Windows' own "Text size" setting, in percent: pages in a window follow it.
func textSize() int {
	var k syscall.Handle
	if syscall.RegOpenKeyEx(syscall.HKEY_CURRENT_USER, u(`Software\Microsoft\Accessibility`), 0, syscall.KEY_READ, &k) != nil {
		return 100
	}
	defer syscall.RegCloseKey(k)
	var v, t uint32
	n := uint32(4)
	if syscall.RegQueryValueEx(k, u("TextScaleFactor"), nil, &t, (*byte)(unsafe.Pointer(&v)), &n) != nil || t != syscall.REG_DWORD || v < 100 || v > 225 {
		return 100
	}
	return int(v)
}

// alone: only one of these at a time. A second start brings the first window to the front.
func alone() bool {
	_, _, err := syscall.NewLazyDLL("kernel32.dll").NewProc("CreateMutexW").Call(0, 0, uintptr(unsafe.Pointer(u("YNSimulator-open"))))
	if err != syscall.ERROR_ALREADY_EXISTS {
		return true
	}
	if h, _, _ := user32.NewProc("FindWindowW").Call(0, uintptr(unsafe.Pointer(u(Name)))); h != 0 {
		_, _, _ = user32.NewProc("ShowWindow").Call(h, 9)
		_, _, _ = user32.NewProc("SetForegroundWindow").Call(h)
	}
	return false
}

func main() {
	runtime.LockOSThread()
	if !alone() {
		return
	}
	store := filepath.Join(os.Getenv("LOCALAPPDATA"), "YN Simulator")
	// It was called The Setup before: what that one kept comes along.
	if _, err := os.Stat(store); os.IsNotExist(err) {
		if old := filepath.Join(os.Getenv("LOCALAPPDATA"), "TheSetup"); core.Exists(old) {
			if err = os.Rename(old, store); err != nil {
				store = old
			}
		}
	}
	down := folder(guid{0x374DE290, 0x123F, 0x4565, [8]byte{0x91, 0x64, 0x39, 0xC4, 0x92, 0x5E, 0x46, 0x7B}}, "Downloads")
	desk := folder(guid{0xB4BFCC3A, 0xDB2C, 0x424C, [8]byte{0xB0, 0x29, 0x7F, 0xE9, 0x9A, 0x87, 0xC6, 0x41}}, "Desktop")
	a, err := NewApp(store, running, Sys{FindRoot: findRoot, PickRoot: pickRoot, User: filepath.Base(os.Getenv("USERPROFILE")),
		Downloads: func() string { return down }, Desktop: func() string { return desk },
		OpenURL: func(s string) error {
			_, _, _ = shell32.NewProc("ShellExecuteW").Call(hwnd, uintptr(unsafe.Pointer(u("open"))), uintptr(unsafe.Pointer(u(s))), 0, 0, 1)
			return nil
		}})
	if err != nil {
		box("This app couldn't open its own folder:\n\n" + err.Error())
		return
	}
	// Sized for the screen: 1120 x 780 at 100%.
	dpi, _, _ := user32.NewProc("GetDpiForSystem").Call()
	if dpi < 96 {
		dpi = 96
	}
	high, _, _ := user32.NewProc("GetSystemMetrics").Call(1)
	wide, _, _ := user32.NewProc("GetSystemMetrics").Call(0)
	scale := int(dpi) * textSize() / 96 // in percent
	ww, wh := 1120*scale/100, 780*scale/100
	if most := int(wide) * 88 / 100; ww > most && most > 0 {
		ww = most
	}
	if top := int(high) * 88 / 100; wh > top && top > 0 {
		wh = top
	}
	webviewloader.Dir = store
	w := webview2.NewWithOptions(webview2.WebViewOptions{AutoFocus: true, DataPath: filepath.Join(store, "window"),
		WindowOptions: webview2.WindowOptions{Title: Name, Width: uint(ww), Height: uint(wh), Center: true, IconId: 1}})
	if w == nil {
		box("This app needs Microsoft Edge WebView2, which comes with Windows 11. Search for \"WebView2 Runtime\" on microsoft.com, install it, then open this again.")
		return
	}
	defer w.Destroy()
	hwnd = uintptr(w.Window())
	w.SetSize(ww, wh, webview2.HintNone)
	if err = w.Bind("call", a.Call); err != nil {
		box(err.Error())
		return
	}
	w.SetHtml(page)
	w.Run()
}
