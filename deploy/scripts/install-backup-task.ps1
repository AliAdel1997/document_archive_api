param(
  [string]$InstallRoot = "D:\document_archive_api\deploy",
  [string]$DailyAt = "02:00",
  [string]$PgDumpPath = "pg_dump"
)

$ErrorActionPreference = "Stop"

$taskName = "DocumentArchiveDatabaseBackup"
$scriptPath = Join-Path $InstallRoot "scripts\run-database-backup.ps1"

if (-not (Test-Path $scriptPath)) {
  throw "Backup script was not found: $scriptPath"
}

$existingTask = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
if ($null -ne $existingTask) {
  Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
}

$arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$scriptPath`" -InstallRoot `"$InstallRoot`" -PgDumpPath `"$PgDumpPath`""
$action = New-ScheduledTaskAction -Execute "PowerShell.exe" -Argument $arguments
$trigger = New-ScheduledTaskTrigger -Daily -At $DailyAt
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
$principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest

Register-ScheduledTask `
  -TaskName $taskName `
  -Action $action `
  -Trigger $trigger `
  -Settings $settings `
  -Principal $principal `
  -Force | Out-Null

Write-Host "Scheduled backup task created: $taskName" -ForegroundColor Green
