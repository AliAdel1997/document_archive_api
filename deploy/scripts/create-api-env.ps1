param(
  [string]$InstallRoot = "D:\document_archive_api\deploy",
  [string]$DatabaseHost = "localhost",
  [string]$DatabasePort = "5432",
  [string]$DatabaseName = "document_archiving",
  [string]$DatabaseUser = "postgres",
  [Parameter(Mandatory = $true)]
  [string]$DatabasePassword,
  [string]$ApiHost = "0.0.0.0",
  [string]$ApiPort = "8081",
  [string]$BackupDir = "backups",
  [int]$BackupRetentionDays = 30,
  [string]$AdminUsername = "archive_admin",
  [Parameter(Mandatory = $true)]
  [string]$AdminPassword,
  [string]$AdminFullName = "System Administrator",
  [bool]$LicenseEnforcement = $false
)

$ErrorActionPreference = "Stop"

$apiRoot = Join-Path $InstallRoot "api"
$envPath = Join-Path $apiRoot ".env"

if (-not (Test-Path $apiRoot)) {
  throw "API folder was not found: $apiRoot"
}

$escapedUser = [System.Uri]::EscapeDataString($DatabaseUser)
$escapedPassword = [System.Uri]::EscapeDataString($DatabasePassword)
$databaseUrl = "postgresql://${escapedUser}:${escapedPassword}@${DatabaseHost}:${DatabasePort}/${DatabaseName}?sslmode=disable"
$jwtSecret = [guid]::NewGuid().ToString("N") + [guid]::NewGuid().ToString("N")

$content = @"
DATABASE_URL=$databaseUrl
API_HOST=$ApiHost
API_PORT=$ApiPort
JWT_SECRET=$jwtSecret
BACKUP_DIR=$BackupDir
BACKUP_RETENTION_DAYS=$BackupRetentionDays
LICENSE_ENFORCEMENT=$($LicenseEnforcement.ToString().ToLower())
ADMIN_USERNAME=$AdminUsername
ADMIN_PASSWORD=$AdminPassword
ADMIN_FULL_NAME=$AdminFullName
MAX_UPLOAD_MB=25
MAX_UPLOAD_TOTAL_MB=100
"@

Set-Content -Path $envPath -Value $content -Encoding UTF8
attrib +h $envPath | Out-Null

Write-Host "API .env created at: $envPath" -ForegroundColor Green
