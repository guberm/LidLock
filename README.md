# LidLock

Lock your Windows session when you close the laptop lid — while the machine keeps running.

Windows power options only offer **Do nothing / Sleep / Hibernate / Shut down** for the lid.
There is no built-in "Lock" action. If you pick *Do nothing* the screen goes off but the
session stays unlocked; if you pick *Sleep* or *Hibernate* your downloads, renders,
servers and the rest of your work stop.

LidLock is a tiny watchdog (one 8 KB exe, no dependencies beyond the built-in .NET
Framework 4.x) that:

- listens for the ACPI lid-switch event (`GUID_LIDSWITCH_STATE_CHANGE`) and the
  display power event (`GUID_CONSOLE_DISPLAY_STATE`);
- calls `LockWorkStation()` (the same as `Win+L`) the moment the lid closes or the
  display turns off;
- does nothing else — no sleep, no hibernate, no UI, no tray icon, no network.

The lid-close power action is set to **Do nothing**, so processes keep running with
the lid shut. When you open the lid you get the Windows sign-in screen.

## Requirements

- Windows 10 or Windows 11 (any edition), x64
- .NET Framework 4.x (ships with Windows; used only as the compiler/runtime, no install)
- Administrator rights once, for installation

## Install

Open PowerShell **as Administrator** in this folder and run:

```powershell
.\install.ps1
```

The script:

1. builds `dist\LidLock.exe` from `src\LidLock.cs` with the built-in `csc.exe` (skipped if the exe exists);
2. copies it to `C:\ProgramData\LidLock\`;
3. sets the active power plan's lid-close action (AC and battery) to **Do nothing**;
4. registers the scheduled task **LidLock** to start the watcher at logon in your interactive session;
5. starts it immediately.

Options: `-NoBuild` (use the shipped exe only), `-SkipPowerSettings` (leave the lid action alone).

### Manual install (what the script does)

```powershell
# 1. copy the exe
mkdir "$env:ProgramData\LidLock" -Force
copy dist\LidLock.exe "$env:ProgramData\LidLock\LidLock.exe"

# 2. lid close = Do nothing (0), AC + DC, active plan
powercfg /setacvalueindex SCHEME_CURRENT SUB_BUTTONS LIDACTION 0
powercfg /setdcvalueindex SCHEME_CURRENT SUB_BUTTONS LIDACTION 0
powercfg /setactive SCHEME_CURRENT

# 3. schedule at logon (hidden, runs in your session, no time limit)
schtasks /create /tn LidLock /tr "C:\ProgramData\LidLock\LidLock.exe" /sc onlogon /rl limited
# then in Task Scheduler: start the task, "Run only when user is logged on",
# uncheck "Stop the task if it runs longer than"
```

## Uninstall

```powershell
.\uninstall.ps1
```

Add `-RestoreLidAction` to set the lid-close action back to **Sleep** (the Windows default).

## How it works

```
lid closes ──► ACPI lid switch ──► power manager broadcasts PBT_POWERSETTINGCHANGE
                                         │
                              LidLock's hidden window
                                         │  GUID_LIDSWITCH_STATE_CHANGE, data = 0 (closed)
                                         ▼
                               LockWorkStation()  ==  Win+L
                                         │
                                         ▼
                       session locks, processes keep running, screen off
```

Details:

- `RegisterPowerSettingNotification` for `GUID_LIDSWITCH_STATE_CHANGE`
  (`ba3e0f4d-b817-4094-a2d1-d56379e6a0f3`) and `GUID_CONSOLE_DISPLAY_STATE`
  (`6fe69556-704a-47a0-8f24-c28d936fda47`) on a hidden message window.
- Lid closed (0) → lock. Display off (0, after being on/dimmed) → lock as well,
  so any path that turns the display off also locks the session.
- Single instance (global mutex `Global\LidLockWatcher`).
- Log: `%LOCALAPPDATA%\LidLock\lidlock.log` (appended; rotated at 512 KB).

Sample log of a real lid close on a Lenovo 20SUS2UK4P running Windows 11 Pro 26H2:

```
2026-12-25 22:38:06.090 started pid=9304 regLid=15126576 err=0 regDisplay=15124272 err=0
2026-12-25 22:38:06.104 lid state=OPEN raw=1
2026-12-25 22:38:06.104 display state=1 prev=-1
2026-12-25 22:39:11.406 lid state=CLOSED raw=0
2026-12-25 22:39:11.409 LockWorkStation(lid-closed) ok=True
2026-12-25 22:39:19.716 lid state=OPEN raw=1
```

## Scope and limitations

- Per-user, per-session: the watcher runs in your interactive session and locks that session.
- If the machine sleeps or hibernates on lid close (you chose *Sleep*/*Hibernate* instead
  of *Do nothing*), the lock happens too but processes pause — that is the power plan's
  behaviour, not LidLock's.
- A lid close that turns the internal display off is what triggers the lock. If an external
  monitor keeps the display on, the display event does not fire, but the lid-switch event
  still does, so the session locks anyway.
- The exe is not code-signed, so SmartScreen may warn on first run.

## License

MIT — see [LICENSE](LICENSE).
