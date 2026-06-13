param(
  [string]$ProjectRoot = ""
)

$ErrorActionPreference = "Stop"

if ([string]::IsNullOrWhiteSpace($ProjectRoot)) {
  $ProjectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
}

$repoRoot = (Resolve-Path $ProjectRoot).Path
$deployRoot = Join-Path $repoRoot "deploy"
$serverRoot = Join-Path $repoRoot "server"
$apiRoot = Join-Path $deployRoot "api"
$appRoot = Join-Path $deployRoot "app"
$sqlRoot = Join-Path $deployRoot "sql"
$docsRoot = Join-Path $deployRoot "docs"
$logsRoot = Join-Path $deployRoot "logs"
$releaseDir = Join-Path $repoRoot "build\windows\x64\runner\Release"

function Write-Step([string]$Message) {
  Write-Host "==> $Message" -ForegroundColor Cyan
}

function Stop-ProcessIfRunning([string]$Name) {
  $processes = Get-Process -Name $Name -ErrorAction SilentlyContinue
  if ($null -ne $processes) {
    Write-Step "Stopping process: $Name"
    $processes | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
  }
}

function Reset-OutputFolder([string]$Path) {
  if (-not (Test-Path $Path)) {
    New-Item -ItemType Directory -Path $Path -Force | Out-Null
    return
  }

  Get-ChildItem -LiteralPath $Path -Force | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Step "Preparing deploy folders"
New-Item -ItemType Directory -Path $apiRoot, $appRoot, $sqlRoot, $logsRoot, $docsRoot -Force | Out-Null
Reset-OutputFolder $apiRoot
Reset-OutputFolder $appRoot
Get-ChildItem -LiteralPath $sqlRoot -Filter *.sql -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue

Stop-ProcessIfRunning "document_archive_api"
Stop-ProcessIfRunning "document_archiving_server"

Write-Step "Building backend API exe"
Push-Location $serverRoot
try {
  dart pub get
  dart compile exe "bin/server.dart" -o (Join-Path $apiRoot "document_archiving_server.exe")
} finally {
  Pop-Location
}

Write-Step "Building Flutter desktop release"
Push-Location $repoRoot
try {
  flutter pub get
  flutter build windows --release
} finally {
  Pop-Location
}

if (-not (Test-Path $releaseDir)) {
  throw "Flutter release output was not found: $releaseDir"
}

Write-Step "Copying desktop app files"
Copy-Item -Path (Join-Path $releaseDir "*") -Destination $appRoot -Recurse -Force

Write-Step "Preparing API runtime folders"
New-Item -ItemType Directory -Path (Join-Path $apiRoot "uploads") -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $apiRoot "backups") -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $apiRoot "database") -Force | Out-Null
Copy-Item -Path (Join-Path $serverRoot "database\schema.sql") -Destination (Join-Path $apiRoot "database\schema.sql") -Force

$envExample = @'
# API Runtime Environment
DATABASE_URL=postgresql://postgres:change-me@localhost:5432/document_archiving?sslmode=disable
API_HOST=0.0.0.0
API_PORT=8081
JWT_SECRET=replace-with-a-long-random-secret
BACKUP_DIR=backups
BACKUP_RETENTION_DAYS=30
LICENSE_ENFORCEMENT=false
ADMIN_USERNAME=archive_admin
ADMIN_PASSWORD=replace-with-a-strong-password
ADMIN_FULL_NAME=مدير النظام
'@

Set-Content -Path (Join-Path $apiRoot ".env.example") -Value $envExample -Encoding UTF8

Write-Step "Writing SQL files"
Copy-Item -Path (Join-Path $serverRoot "database\schema.sql") -Destination (Join-Path $sqlRoot "001_customer_database_setup.sql") -Force

$seedSql = @'
-- لا توجد seeds مطلوبة حالياً داخل قاعدة البيانات.
-- أول مستخدم إداري يتم إنشاؤه من داخل الـ API عند أول تشغيل إذا كان جدول users فارغاً.
'@
Set-Content -Path (Join-Path $sqlRoot "002_seed_data.sql") -Value $seedSql -Encoding UTF8

Write-Step "Validating package output"
if (-not (Test-Path (Join-Path $apiRoot "document_archiving_server.exe"))) {
  throw "API exe was not generated."
}

if (-not (Test-Path (Join-Path $appRoot "document_archive_api.exe"))) {
  throw "Desktop app exe was not copied."
}

Write-Step "Build completed successfully"
Write-Host "API  : $apiRoot" -ForegroundColor Green
Write-Host "APP  : $appRoot" -ForegroundColor Green
Write-Host "SQL  : $sqlRoot" -ForegroundColor Green
Write-Host "DOCS : $docsRoot" -ForegroundColor Green
