# Build it yourself

Want the 0.10.0 code? It's in the 0.10.0 release: https://github.com/heartvisa/YN-Simulator/releases/tag/v0.10.0 in the file called app.source.0.10.0.zip. The app was rewritten in Rust for that version. This folder and the webview2 folder are the old 0.9.0 code, and the rest of this page is for building 0.9.0.

This is the whole source of YN Simulator 0.9.0. Building it gives you the exact same file as the one in the release, so you can check that nothing was added.

You need [Go 1.24.7](https://go.dev/dl/). Keep the `app` and `webview2` folders next to each other, then run this inside `app`:

PowerShell:

    $env:GOOS="windows"; $env:GOARCH="amd64"; $env:CGO_ENABLED="0"
    go build -trimpath -buildvcs=false -ldflags "-s -w -H windowsgui" -o "YN Simulator.exe" .
    Get-FileHash "YN Simulator.exe"

Linux or Mac:

    GOOS=windows GOARCH=amd64 CGO_ENABLED=0 go build -trimpath -buildvcs=false -ldflags "-s -w -H windowsgui" -o "YN Simulator.exe" .
    sha256sum "YN Simulator.exe"

The SHA-256 should be:

    6a6c7175e40ab979969623ab9b330d7b2d6567ba5b844bf91206f8d3845efbdf

## Where things are

- `main_windows.go`: the window, finding VODKA, checking if the game is open.
- `api.go`: what the buttons do.
- `core/`: installing, backups, undo, downloads. `catalog.go` has every mod, its download link and the SHA-256 each download has to match.
- `payload/`: the files that come inside the app. My mods are in `payload/scripts/`.
- `total-pain-late/`: the source of `payload/mods/total-pain-late.dll`.
- `uisrc/`: the window's page and the guide. `ui/index.html` is made from it.
- `../webview2/`: go-webview2 by John Chadwick (MIT), with a small change so it loads Microsoft's own WebView2Loader.dll from a file.

`payload/glue/ViceHook.dll` is by Ethan Aldrich (MIT, https://github.com/0x000NULL/vicehook) and `payload/glue/ViseLoader.dll` is by sylvester (CC BY-NC 4.0). Those two are the makers' own files.

The code is here so you can read it and check it. Please don't sell it or upload it somewhere else.
