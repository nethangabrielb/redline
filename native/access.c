// Permission to read frame events: administrators and Performance Log Users.
// Redline asks once through UAC, adds only the requesting user to that group,
// and never changes another account, policy or trace session.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <lm.h>
#include <sddl.h>
#include <shellapi.h>
#include <stdint.h>
#include <wchar.h>

static int access_token_elevated(HANDLE process) {
    HANDLE token;
    if (!OpenProcessToken(process, TOKEN_QUERY, &token)) return -1;
    TOKEN_ELEVATION e = {0};
    DWORD n;
    int ok = GetTokenInformation(token, TokenElevation, &e, sizeof e, &n);
    CloseHandle(token);
    return ok ? e.TokenIsElevated != 0 : -1;
}

static int access_user(BYTE *buffer, DWORD size) {
    HANDLE token;
    if (!OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token)) return 0;
    int ok = GetTokenInformation(token, TokenUser, buffer, size, &size);
    CloseHandle(token);
    return ok;
}

static int access_group(BYTE *sid, wchar_t *name) {
    DWORD size = SECURITY_MAX_SID_SIZE, chars = 256, domain_chars = 256;
    wchar_t domain[256];
    SID_NAME_USE use;
    return CreateWellKnownSid(WinBuiltinPerfLoggingUsersSid, NULL, sid, &size) &&
        LookupAccountSidW(NULL, sid, name, &chars, domain, &domain_chars, &use);
}

int rl_access_elevated(void) { return access_token_elevated(GetCurrentProcess()) == 1; }

// 0: this process may capture. 1: not permitted. 2: permitted at next sign-in.
uint32_t rl_access_state(void) {
    BYTE sid[SECURITY_MAX_SID_SIZE];
    DWORD size = sizeof sid;
    BOOL member = FALSE;
    if (CreateWellKnownSid(WinBuiltinAdministratorsSid, NULL, sid, &size) &&
        CheckTokenMembership(NULL, sid, &member) && member) return 0;
    wchar_t name[256];
    if (!access_group(sid, name)) return 1;
    if (CheckTokenMembership(NULL, sid, &member) && member) return 0;
    _Alignas(void *) BYTE user[256];
    if (!access_user(user, sizeof user)) return 1;
    LOCALGROUP_MEMBERS_INFO_0 *list = NULL;
    DWORD count = 0, total = 0;
    uint32_t state = 1;
    NET_API_STATUS rc = NetLocalGroupGetMembers(NULL, name, 0, (BYTE **)&list, MAX_PREFERRED_LENGTH, &count, &total, NULL);
    if (rc == NERR_Success)
        for (DWORD i = 0; i < count; ++i)
            if (EqualSid(list[i].lgrmi0_sid, ((TOKEN_USER *)user)->User.Sid)) state = 2;
    if (list) NetApiBufferFree(list);
    return state;
}

// Shows the Windows consent prompt. Returns 0, or 1223 when the user declines.
uint32_t rl_access_request(uint64_t owner) {
    _Alignas(void *) BYTE user[256];
    wchar_t image[32768], args[256], *text;
    DWORD n = GetModuleFileNameW(NULL, image, 32768);
    if (!n || n >= 32768 || !access_user(user, sizeof user)) return ERROR_GEN_FAILURE;
    if (!ConvertSidToStringSidW(((TOKEN_USER *)user)->User.Sid, &text)) return GetLastError();
    _snwprintf_s(args, 256, _TRUNCATE, L"--grant-capture %s", text);
    LocalFree(text);
    SHELLEXECUTEINFOW info = {.cbSize = sizeof info, .fMask = SEE_MASK_NOASYNC | SEE_MASK_FLAG_NO_UI,
        .hwnd = (HWND)(uintptr_t)owner, .lpVerb = L"runas", .lpFile = image, .lpParameters = args, .nShow = SW_SHOWNORMAL};
    return ShellExecuteExW(&info) ? 0 : GetLastError();
}

// Elevated side. 0: granted to this user. 1: granted to a different (standard)
// user, so this process must not go on under the administrator's profile.
uint32_t rl_access_grant(void) {
    int argc;
    wchar_t **argv = CommandLineToArgvW(GetCommandLineW(), &argc);
    if (!argv) return GetLastError();
    PSID sid = NULL;
    for (int i = 1; i + 1 < argc; ++i)
        if (!wcscmp(argv[i], L"--grant-capture")) { ConvertStringSidToSidW(argv[i + 1], &sid); break; }
    LocalFree(argv);
    if (!sid) return ERROR_INVALID_SID;
    wchar_t name[256], domain[256], group[256];
    DWORD chars = 256, domain_chars = 256;
    SID_NAME_USE use;
    BYTE group_sid[SECURITY_MAX_SID_SIZE];
    _Alignas(void *) BYTE user[256];
    uint32_t rc = ERROR_NONE_MAPPED;
    if (LookupAccountSidW(NULL, sid, name, &chars, domain, &domain_chars, &use) && use == SidTypeUser &&
        access_group(group_sid, group)) {
        LOCALGROUP_MEMBERS_INFO_0 member = {sid};
        rc = NetLocalGroupAddMembers(NULL, group, 0, (BYTE *)&member, 1);
        if (rc == ERROR_MEMBER_IN_ALIAS) rc = 0;
        if (!rc && !(access_user(user, sizeof user) && EqualSid(sid, ((TOKEN_USER *)user)->User.Sid))) rc = 1;
    }
    LocalFree(sid);
    return rc;
}

// An elevated launch replaces a copy that cannot capture. It asks that copy to
// quit normally, so recordings are saved. Returns 1 once it is gone.
int rl_access_takeover(uint64_t window) {
    HWND hwnd = (HWND)(uintptr_t)window;
    DWORD pid = 0;
    if (!rl_access_elevated() || !GetWindowThreadProcessId(hwnd, &pid)) return 0;
    HANDLE process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION | SYNCHRONIZE, FALSE, pid);
    if (!process) return 0;
    int gone = access_token_elevated(process) == 0 && PostMessageW(hwnd, WM_CLOSE, 0, 0) &&
        WaitForSingleObject(process, 15000) == WAIT_OBJECT_0;
    CloseHandle(process);
    return gone;
}

// Let a normal shortcut launch and Explorer reach an elevated tray window.
void rl_access_allow(uint64_t window, uint32_t message) {
    if (message) ChangeWindowMessageFilterEx((HWND)(uintptr_t)window, message, MSGFLT_ALLOW, NULL);
}
