param(
  [string]$InstallRoot = "D:\document_archive_api\deploy"
)

$ErrorActionPreference = "Stop"

$apiRoot = Join-Path $InstallRoot "api"
$envPath = Join-Path $apiRoot ".env"
$exePath = Join-Path $apiRoot "document_archiving_server.exe"

if (-not (Test-Path $envPath)) {
  Write-Host ".env was not found. Run create-api-env.ps1 first." -ForegroundColor Yellow
  exit 1
}

if (-not (Test-Path $exePath)) {
  Write-Host "document_archiving_server.exe was not found." -ForegroundColor Red
  exit 1
}

Set-Location $apiRoot
Write-Host "Starting Document Archive API..." -ForegroundColor Cyan
& $exePath
