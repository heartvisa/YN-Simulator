/* Total Pain Late 1.0, by Heartvisa. Starts Total Pain R61 when the game is ready for it.
 * R61 sets itself up as soon as the player exists, which can be during loading, before the game's dive clips are in
 * memory ("tp_setup_dir left failed: -20"). This waits until game scripts run (ViceHook.log says so) and all 12 clips
 * have been there for 3 s in a row, then loads Total Pain's own, unchanged file: "Total Pain R61\TotalPain.component" (the same bytes as mods\TotalPain.dll).
 * It only reads the game's memory. If mods\TotalPain.dll is there as well it does nothing. Log: mods\total-pain-late.log */
#include <windows.h>
#include "lookup.h"
#ifndef WAIT_SCRIPTS
#define WAIT_SCRIPTS 600
#endif
static wchar_t root[MAX_PATH], path[MAX_PATH + 64];
static void put(const char *fmt, ...) {
    char s[600]; SYSTEMTIME t; GetLocalTime(&t);
    int n = wsprintfA(s, "%02d:%02d:%02d  ", t.wHour, t.wMinute, t.wSecond);
    va_list a; va_start(a, fmt); n += wvsprintfA(s + n, fmt, a); va_end(a);
    s[n++] = '\r'; s[n++] = '\n';
    wsprintfW(path, L"%ls\\mods\\total-pain-late.log", root);
    HANDLE f = CreateFileW(path, FILE_APPEND_DATA, FILE_SHARE_READ | FILE_SHARE_WRITE, 0, OPEN_ALWAYS, 0, 0);
    if (f != INVALID_HANDLE_VALUE) { DWORD w; WriteFile(f, s, n, &w, 0); CloseHandle(f); }
}
static int rd(uint64_t at, void *out, uint32_t n) {
    SIZE_T got = 0;
    return at >= 0x10000 && ReadProcessMemory(GetCurrentProcess(), (void *)at, out, n, &got) && got == n;
}
static uint64_t find_game(void) { /* as Total Pain does: the first image with this build's stamp and size */
    MEMORY_BASIC_INFORMATION m; uint64_t at = 0;
    while (at < 0x7FFFFFFF0000ull && VirtualQuery((void *)at, &m, sizeof m)) {
        uint64_t b = (uint64_t)m.BaseAddress; uint16_t mz; uint32_t pe, v;
        if (m.State == MEM_COMMIT && m.Type == MEM_IMAGE && m.BaseAddress == m.AllocationBase && rd(b, &mz, 2) && mz == 0x5A4D
            && rd(b + 0x3C, &pe, 4) && pe < 0x3C0 && rd(b + pe + 8, &v, 4) && v == 0x6AF783D4 && rd(b + pe + 0x50, &v, 4) && v == 0xB06D000)
            return b;
        at = b + m.RegionSize;
    }
    return 0;
}
static int scripts_run(void) { /* ViceHook starts a new log each launch and writes this line at the first script tick */
    static char b[65536]; static const char want[] = "scripts run in game script thread"; DWORD n = 0;
    wsprintfW(path, L"%ls\\mods\\ViceHook.log", root);
    HANDLE f = CreateFileW(path, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, 0, OPEN_EXISTING, 0, 0);
    if (f == INVALID_HANDLE_VALUE) return 0;
    BOOL ok = ReadFile(f, b, sizeof b, &n, 0); CloseHandle(f);
    if (!ok) return 0;
    for (DWORD i = 0; i + sizeof want - 1 <= n; i++) { DWORD j = 0; while (j < sizeof want - 1 && b[i + j] == want[j]) j++; if (j == sizeof want - 1) return 1; }
    return 0;
}
static uint64_t base; static int last = -1;
static int missing(void) {
    int miss = 0, first = -1, why = 0;
    for (int i = 0; i < 12; i++) { int r = look(rd, base, CLIPS[i].dict, CLIPS[i].clip); if (r) { miss++; if (first < 0) { first = i; why = r; } } }
    if (miss != last) { last = miss; if (miss) put("%d of 12 dive clips missing (first: %s, step %d)", miss, CLIPS[first].name, why); else put("all 12 dive clips are in"); }
    return miss;
}
static DWORD WINAPI wait_and_start(void *unused) {
    (void)unused;
    DWORD n = GetModuleFileNameW(0, root, MAX_PATH);
    if (!n || n >= MAX_PATH) return 0;
    while (n && root[n - 1] != L'\\') n--;
    if (!n) return 0;
    root[n - 1] = 0;
    wsprintfW(path, L"%ls\\mods\\total-pain-late.log", root); DeleteFileW(path);
    Sleep(5000);
    if (GetModuleHandleW(L"TotalPain.dll")) { put("mods\\TotalPain.dll is loaded by itself: nothing to do"); return 0; }
    int good = 0, run = 0, waited = 0; DWORD began = GetTickCount();
    for (;;) {
        Sleep(500);
        if (!base) { base = find_game(); if (!base) { Sleep(1500); continue; } put("game found"); }
        int miss = missing();
        if (!run && (run = scripts_run())) { put("game scripts are running"); good = 0; }
        if (miss) { good = 0; waited = 0; continue; }
        if (!run && ++waited < WAIT_SCRIPTS) continue; /* 5 min with every clip in but no word from ViceHook: go on */
        if (++good >= 6) break;
    }
    if (GetModuleHandleW(L"TotalPain.dll")) { put("mods\\TotalPain.dll is loaded by itself: nothing to do"); return 0; }
    wsprintfW(path, L"%ls\\Total Pain R61\\TotalPain.component", root);
    HMODULE h = LoadLibraryW(path); DWORD e = GetLastError();
    if (h) put("Total Pain started, %d s after the game", (int)((GetTickCount() - began) / 1000)); else put("Total Pain didn't load, error %d", (int)e);
    for (int i = 0; h && i < 180; i++) { Sleep(500); missing(); } /* 90 s more, so the log shows if one leaves again */
    return 0;
}
BOOL WINAPI DllMain(HINSTANCE h, DWORD why, void *r) {
    (void)r;
    if (why == DLL_PROCESS_ATTACH) { DisableThreadLibraryCalls(h); HANDLE t = CreateThread(0, 0, wait_and_start, 0, 0, 0); if (t) CloseHandle(t); }
    return TRUE;
}
