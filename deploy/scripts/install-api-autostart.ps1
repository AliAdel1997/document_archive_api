param(
  [string]$InstallRoot = "D:\document_archive_api\deploy"
)

$ErrorActionPreference = "Stop"

$taskName = "DocumentArchiveAPI"
$watchdogPath = Join-Path $InstallRoot "scripts\document-archive-api-watchdog.ps1"

if (-not (Test-Path $watchdogPath)) {
  throw "Watchdog script was not found: $watchdogPath"
}

$existingTask = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
if ($null -ne $existingTask) {
  Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
}

$arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$watchdogPath`" -InstallRoot `"$InstallRoot`""
$action = New-ScheduledTaskAction -Execute "PowerShell.exe" -Argument $arguments
$trigger = New-ScheduledTaskTrigger -AtStartup
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
$principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest

Register-ScheduledTask `
  -TaskName $taskName `
  -Action $action `
  -Trigger $trigger `
  -Settings $settings `
  -Principal $principal `
  -Force | Out-Null

Start-ScheduledTask -TaskName $taskName

Write-Host "Scheduled Task created: $taskName" -ForegroundColor Green
