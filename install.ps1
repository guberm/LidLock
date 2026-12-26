<#
.SYNOPSIS
    Installs LidLock: locks the Windows session when the laptop lid closes
    while keeping the computer awake and running.

.DESCRIPTION
    - Builds dist\LidLock.exe if it is missing.
    - Copies LidLock.exe to C:\ProgramData\LidLock.
    - Sets the lid-close action of the active power plan to "Do nothing"
      (AC and battery), so the machine keeps running with the lid shut.
    - Registers the "LidLock" scheduled task to start the watcher at logon
      in the user's interactive session.
    - Starts the watcher now.

    Requires an elevated PowerShell window. If not elevated, the script
    re-launches itself with an UAC prompt.

.PARAMETER NoBuild
    Do not run build.ps1; fail if dist\LidLock.exe is missing.

.PARAMETER SkipPowerSettings
    Leave the lid-close power action untouched.
#>
param(
    [switch]$NoBuild,
    [switch]$SkipPowerSettings
)

$ErrorActionPreference = 'Stop'

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $pArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath)
    if ($NoBuild) { $pArgs += '-NoBuild' }
    if ($SkipPowerSettings) { $pArgs += '-SkipPowerSettings' }
    Start-Process powershell -Verb RunAs -ArgumentList $pArgs -Wait
    exit $LASTEXITCODE
}

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$installDir = Join-Path $env:ProgramData 'LidLock'
$buildExe = Join-Path $root 'dist\LidLock.exe'
$targetExe = Join-Path $installDir 'LidLock.exe'
$taskName = 'LidLock'

if (-not (Test-Path $buildExe)) {
    if ($NoBuild) { throw "dist\LidLock.exe not found; run build.ps1 first" }
    & (Join-Path $root 'build.ps1')
    if (-not (Test-Path $buildExe)) { throw 'build.ps1 did not produce dist\LidLock.exe' }
}

# Stop a running copy so the exe can be replaced.
Get-Process LidLock -ErrorAction SilentlyContinue | ForEach-Object {
    try { $_.Kill() } catch { }
}
Start-Sleep -Milliseconds 800

New-Item -ItemType Directory -Force -Path $installDir | Out-Null
Copy-Item $buildExe $targetExe -Force

if (-not $SkipPowerSettings) {
    # LIDACTION: 0 = Do nothing (machine stays running), AC and DC, active scheme.
    $lid = '5ca83367-6e45-459f-a27b-476b1d01c936'
    $buttons = '4f971e89-eebd-4455-a8de-9e59040e7347'
    & powercfg /setacvalueindex SCHEME_CURRENT $buttons $lid 0
    & powercfg /setdcvalueindex SCHEME_CURRENT $buttons $lid 0
    & powercfg /setactive SCHEME_CURRENT
}

$user = "$env:USERDOMAIN\$env:USERNAME"
$action = New-ScheduledTaskAction -Execute $targetExe -WorkingDirectory $installDir
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
$taskPrincipal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
$settings = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew `
    -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -StartWhenAvailable

Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger `
    -Principal $taskPrincipal -Settings $settings `
    -Description 'Locks the session when the laptop lid is closed (watches GUID_LIDSWITCH_STATE_CHANGE).' -Force | Out-Null

Start-ScheduledTask -TaskName $taskName
Start-Sleep -Seconds 2

$log = Join-Path $env:LOCALAPPDATA 'LidLock\lidlock.log'
Write-Host "Installed: $targetExe"
Write-Host "Task:      $taskName ($( (Get-ScheduledTask -TaskName $taskName).State ))"
Get-CimInstance Win32_Process | Where-Object { $_.Name -eq 'LidLock.exe' } |
    ForEach-Object { Write-Host "Running:   pid $($_.ProcessId) $($_.ExecutablePath)" }
if (Test-Path $log) {
    Write-Host "Log:       $log"
    Get-Content $log -Tail 3
}
