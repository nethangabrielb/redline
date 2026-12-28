# Optional Bloodline Integration Contract

Redline is a **standalone** Windows 11 x64 performance monitor. Neither Redline nor Bloodline requires the other to be installed or running.

When both applications are installed on the same machine, Bloodline may optionally interact with Redline through the minimal process and read-only SQLite contract below — with no shared runtime, DLL injection, IPC daemon, or privileged helper.

## 1. Locating Redline

Default per-user install location (installed by `Redline-<version>-x64.msi`):

```text
%LOCALAPPDATA%\Programs\Redline\Redline.exe
```

Default local telemetry database:

```text
%LOCALAPPDATA%\Redline\redline.sqlite
```

(Overridable via `--db <path>` or the `REDLINE_DB` environment variable.)

## 2. Launching Redline & Opening Reports

Bloodline may spawn `Redline.exe` with standard command-line flags:

- **Start quietly in the tray before launching a game:**
  ```text
  Redline.exe --tray
  ```
  If Redline is already running (single-instance mutex `Local\Redline.Monitor.1`), the second process exits cleanly without disturbing capture.

- **Open the Redline dashboard directly to a specific saved run:**
  ```text
  Redline.exe --report <run_id>
  ```
  (Alias: `--open-report <run_id>`.)
  If Redline is already running, the launching process posts window message `0x8033` with `wParam = <run_id>` to `FindWindowA("Static", "Redline.Tray.1")` and exits immediately; the running instance opens its dashboard directly to that report.

## 3. Read-Only Telemetry Discovery (Schema v1)

If Bloodline wants to list a game's recent runs to offer an "Open in Redline" link, it may open `%LOCALAPPDATA%\Redline\redline.sqlite` using Windows `winsqlite3.dll` in **read-only mode** (`SQLITE_OPEN_READONLY`), verify `PRAGMA user_version = 1`, and query finished rows from `runs`:

```sql
SELECT id, benchmark, game, started, duration_us, interrupted,
       width, height, avg, low1, low01, p99, stutters, gaps
FROM runs
WHERE finished = 1 AND game = ?
ORDER BY started DESC, id DESC
LIMIT 20;
```

### Stability guarantees

- `id` is `INTEGER PRIMARY KEY AUTOINCREMENT` and is never reused after deletion.
- `started` is Unix UTC seconds; `duration_us` and `origin_us` are QPC microseconds.
- Bloodline must never write to `redline.sqlite` or modify `finished = 0` active rows.
- Absent `Redline.exe` or `redline.sqlite` must be treated gracefully as "Redline not installed".
