param(
  [string]$InstallRoot = "D:\document_archive_api\deploy"
)

$ErrorActionPreference = "Stop"

$taskName = "DocumentArchiveAPI"

Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue

Get-CimInstance Win32_Process |
  Where-Object {
    $_.CommandLine -like "*document-archive-api-watchdog.ps1*" -and
    $_.CommandLine -like "*$InstallRoot*"
  } |
  ForEach-Object {
    Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
  }

Get-Process -Name "document_archiving_server" -ErrorAction SilentlyContinue |
  Stop-Process -Force -ErrorAction SilentlyContinue

Write-Host "Scheduled Task removed: $taskName" -ForegroundColor Green
