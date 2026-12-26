<#
.SYNOPSIS
    Uninstalls LidLock.

.DESCRIPTION
    Stops the watcher, removes the "LidLock" scheduled task and deletes
    C:\ProgramData\LidLock. By default the lid-close power action is left
    as it is; pass -RestoreLidAction to set it back to "Sleep" (1) for
    both AC and battery on the active plan.

    Requires an elevated PowerShell window. If not elevated, the script
    re-launches itself with an UAC prompt.
#>
param(
    [switch]$RestoreLidAction
)

$ErrorActionPreference = 'Stop'

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $pArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath)
    if ($RestoreLidAction) { $pArgs += '-RestoreLidAction' }
    Start-Process powershell -Verb RunAs -ArgumentList $pArgs -Wait
    exit $LASTEXITCODE
}

$taskName = 'LidLock'
$installDir = Join-Path $env:ProgramData 'LidLock'

Get-Process LidLock -ErrorAction SilentlyContinue | ForEach-Object { try { $_.Kill() } catch { } }
Start-Sleep -Milliseconds 800

if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) {
    Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
}

if (Test-Path $installDir) {
    Remove-Item $installDir -Recurse -Force
}

if ($RestoreLidAction) {
    $lid = '5ca83367-6e45-459f-a27b-476b1d01c936'
    $buttons = '4f971e89-eebd-4455-a8de-9e59040e7347'
    & powercfg /setacvalueindex SCHEME_CURRENT $buttons $lid 1
    & powercfg /setdcvalueindex SCHEME_CURRENT $buttons $lid 1
    & powercfg /setactive SCHEME_CURRENT
    Write-Host 'Lid-close action restored to Sleep.'
}

Write-Host 'LidLock uninstalled.'
