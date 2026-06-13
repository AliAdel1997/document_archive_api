param()

$ErrorActionPreference = "Stop"

$taskName = "DocumentArchiveDatabaseBackup"

Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue

Write-Host "Scheduled backup task removed: $taskName" -ForegroundColor Green
