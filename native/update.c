// Update notice. Asks github.com which release is latest and compares version
// numbers. It sends no identifiers, downloads nothing and installs nothing.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <shellapi.h>
#include <winhttp.h>
#include <stdint.h>
#include <wchar.h>

#define UPDATE_HOST L"github.com"
#define UPDATE_PATH L"/nethangabrielb/redline/releases/latest"
#define UPDATE_TAG L"/nethangabrielb/redline/releases/tag/v"
#define UPDATE_FAILED 1ull

static volatile LONG64 update_result;
static volatile LONG update_busy;

static uint64_t update_pack(uint64_t a, uint64_t b, uint64_t c) { return a << 40 | b << 20 | c; }

// Accept only ".../releases/tag/vN.N.N". Text from the network never leaves
// this function; the app only ever sees three numbers.
uint64_t rl_update_parse(const wchar_t *url) {
    const wchar_t *p = url;
    if (!wcsncmp(p, L"https://" UPDATE_HOST, 18)) p += 18;
    size_t n = wcslen(UPDATE_TAG);
    if (wcsncmp(p, UPDATE_TAG, n)) return 0;
    p += n;
    uint64_t part[3];
    for (int i = 0; i < 3; ++i) {
        int digits = 0;
        for (part[i] = 0; *p >= L'0' && *p <= L'9' && digits < 5; ++p, ++digits) part[i] = part[i] * 10 + (*p - L'0');
        if (!digits || *p != (i < 2 ? L'.' : 0)) return 0;
        ++p;
    }
    return part[0] ? update_pack(part[0], part[1], part[2]) : 0;
}

// Loaded on the first check, so Redline never carries WinHTTP when checks are
// off. It stays loaded: closed handles can still finish on its worker threads.
static uint64_t update_fetch(void) {
    HMODULE dll = LoadLibraryExW(L"winhttp.dll", NULL, LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (!dll) return 0;
#define F(name) __typeof__(&name) p##name = (__typeof__(&name))(void *)GetProcAddress(dll, #name)
    F(WinHttpOpen); F(WinHttpSetTimeouts); F(WinHttpConnect); F(WinHttpOpenRequest); F(WinHttpSetOption);
    F(WinHttpSendRequest); F(WinHttpReceiveResponse); F(WinHttpQueryHeaders); F(WinHttpCloseHandle);
#undef F
    uint64_t version = 0;
    HINTERNET session = NULL, server = NULL, request = NULL;
    if (pWinHttpOpen && pWinHttpSetTimeouts && pWinHttpConnect && pWinHttpOpenRequest && pWinHttpSetOption &&
        pWinHttpSendRequest && pWinHttpReceiveResponse && pWinHttpQueryHeaders && pWinHttpCloseHandle) {
        session = pWinHttpOpen(L"Redline", WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY, NULL, NULL, 0);
        if (session && pWinHttpSetTimeouts(session, 8000, 8000, 8000, 8000))
            server = pWinHttpConnect(session, UPDATE_HOST, INTERNET_DEFAULT_HTTPS_PORT, 0);
        if (server) request = pWinHttpOpenRequest(server, L"HEAD", UPDATE_PATH, NULL, NULL, NULL, WINHTTP_FLAG_SECURE);
        DWORD off = WINHTTP_DISABLE_REDIRECTS | WINHTTP_DISABLE_COOKIES | WINHTTP_DISABLE_AUTHENTICATION;
        wchar_t location[512];
        DWORD size = sizeof location;
        if (request && pWinHttpSetOption(request, WINHTTP_OPTION_DISABLE_FEATURE, &off, sizeof off) &&
            pWinHttpSendRequest(request, NULL, 0, NULL, 0, 0, 0) && pWinHttpReceiveResponse(request, NULL) &&
            pWinHttpQueryHeaders(request, WINHTTP_QUERY_LOCATION, NULL, location, &size, NULL))
            version = rl_update_parse(location);
        if (request) pWinHttpCloseHandle(request);
        if (server) pWinHttpCloseHandle(server);
        if (session) pWinHttpCloseHandle(session);
    }
    return version;
}

static DWORD WINAPI update_thread(void *unused) {
    (void)unused;
    uint64_t v = update_fetch();
    InterlockedExchange64(&update_result, (LONG64)(v ? v : UPDATE_FAILED));
    InterlockedExchange(&update_busy, 0);
    return 0;
}

// Starts one background check. Returns 0 if one is already running.
int rl_update_start(void) {
    if (InterlockedCompareExchange(&update_busy, 1, 0)) return 0;
    HANDLE thread = CreateThread(NULL, 0, update_thread, NULL, 0, NULL);
    if (!thread) { InterlockedExchange(&update_busy, 0); return 0; }
    CloseHandle(thread);
    return 1;
}

// 0: nothing new. 1: the check failed. Otherwise the latest packed version.
uint64_t rl_update_poll(void) { return (uint64_t)InterlockedExchange64(&update_result, 0); }

// This program's own version, from its PE version resource.
uint64_t rl_update_current(void) {
    static _Alignas(8) BYTE data[8192];
    wchar_t path[32768];
    VS_FIXEDFILEINFO *info;
    UINT n;
    DWORD length = GetModuleFileNameW(NULL, path, 32768);
    if (!length || length >= 32768 || !GetFileVersionInfoW(path, 0, sizeof data, data) ||
        !VerQueryValueW(data, L"\\", (void **)&info, &n) || n < sizeof *info) return 0;
    return update_pack(HIWORD(info->dwFileVersionMS), LOWORD(info->dwFileVersionMS), HIWORD(info->dwFileVersionLS));
}

// Explorer opens the page, so an elevated Redline never starts an elevated browser.
int rl_update_open(void) {
    wchar_t explorer[MAX_PATH + 16];
    UINT n = GetWindowsDirectoryW(explorer, MAX_PATH);
    if (!n || n >= MAX_PATH) return 0;
    wcscat_s(explorer, MAX_PATH + 16, L"\\explorer.exe");
    return (INT_PTR)ShellExecuteW(NULL, L"open", explorer, L"\"https://" UPDATE_HOST UPDATE_PATH L"\"", NULL, SW_SHOWNORMAL) > 32;
}
