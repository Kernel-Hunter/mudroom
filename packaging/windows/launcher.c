// mudroom-launcher.exe: runs the mudroom.exe in its own folder.
//
// winget puts a symlink to the program in another folder on PATH. Windows
// looks for DLLs next to the link, so mudroom.exe, which loads the Swift
// runtime from its own folder, would exit with 0xC0000135 and print nothing.
// This program needs no DLL but kernel32 (built with /MT), so it starts
// through a link, follows the link to the real folder and runs mudroom.exe
// there with the same command line, standard handles and exit code.
//
// Built by scripts/windows-package.ps1.

#include <windows.h>
#include <stdio.h>
#include <string.h>
#include <wchar.h>

#define LONGEST 32768

static HANDLE child;

// Ctrl+C and Ctrl+Break reach mudroom.exe too, which decides what to do with
// them. When the window closes, stay until it has finished cleaning up.
static BOOL WINAPI on_console_event(DWORD event) {
    if (event != CTRL_C_EVENT && event != CTRL_BREAK_EVENT && child)
        WaitForSingleObject(child, INFINITE);
    return TRUE;
}

static int fail(const wchar_t *what) {
    DWORD error = GetLastError();
    fwprintf(stderr, L"mudroom: %ls (Windows error %lu)\n", what, error);
    return 1;
}

int wmain(void) {
    static wchar_t self[LONGEST], real[LONGEST], command[LONGEST];

    DWORD n = GetModuleFileNameW(NULL, self, LONGEST);
    if (n == 0 || n >= LONGEST) return fail(L"can't find its own path");

    // Opening the file follows the link; the handle's path is the target's.
    HANDLE file = CreateFileW(self, 0, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                              NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
    if (file == INVALID_HANDLE_VALUE) return fail(L"can't open its own file");
    n = GetFinalPathNameByHandleW(file, real, LONGEST, FILE_NAME_NORMALIZED | VOLUME_NAME_DOS);
    CloseHandle(file);
    if (n == 0 || n >= LONGEST) return fail(L"can't resolve its own path");

    // \\?\C:\... becomes C:\..., and \\?\UNC\server\... becomes \\server\...
    wchar_t *path = real;
    if (wcsncmp(path, L"\\\\?\\UNC\\", 8) == 0) {
        path += 6;
        path[0] = L'\\';
    } else if (wcsncmp(path, L"\\\\?\\", 4) == 0) {
        path += 4;
    }
    wchar_t *slash = wcsrchr(path, L'\\');
    static const wchar_t name[] = L"mudroom.exe";
    if (!slash || (size_t)(slash + 1 - real) + wcslen(name) >= LONGEST) return fail(L"unexpected install path");
    wcscpy_s(slash + 1, LONGEST - (size_t)(slash + 1 - real), name);

    // CreateProcessW may write into the command line, so pass a copy.
    if (wcscpy_s(command, LONGEST, GetCommandLineW()) != 0) return fail(L"command line too long");

    // If this process is killed, mudroom.exe goes with it. Processes that
    // mudroom.exe starts are left out of the job, as without the launcher.
    HANDLE job = CreateJobObjectW(NULL, NULL);
    if (job) {
        JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits = {0};
        limits.BasicLimitInformation.LimitFlags =
            JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE | JOB_OBJECT_LIMIT_SILENT_BREAKAWAY_OK;
        SetInformationJobObject(job, JobObjectExtendedLimitInformation, &limits, sizeof limits);
    }

    STARTUPINFOW startup;
    GetStartupInfoW(&startup);
    PROCESS_INFORMATION process;
    SetConsoleCtrlHandler(on_console_event, TRUE);
    if (!CreateProcessW(path, command, NULL, NULL, TRUE, CREATE_SUSPENDED, NULL, NULL, &startup, &process))
        return fail(L"can't start mudroom.exe");
    child = process.hProcess;
    if (job) AssignProcessToJobObject(job, child);
    ResumeThread(process.hThread);

    DWORD code = 1;
    WaitForSingleObject(child, INFINITE);
    if (!GetExitCodeProcess(child, &code)) return fail(L"can't read mudroom.exe's exit code");
    ExitProcess(code);
}
