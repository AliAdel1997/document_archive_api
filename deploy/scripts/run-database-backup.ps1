param(
  [string]$InstallRoot = "D:\document_archive_api\deploy",
  [string]$PgDumpPath = "pg_dump",
  [int]$RetentionDays = -1
)

$ErrorActionPreference = "Stop"

. (Join-Path $PSScriptRoot "env-helpers.ps1")

$apiRoot = Join-Path $InstallRoot "api"
$envPath = Join-Path $apiRoot ".env"

$envValues = Get-EnvFileValues -EnvPath $envPath
$dbParts = Get-DatabaseUrlParts -DatabaseUrl $envValues["DATABASE_URL"]
$backupDirName = if ($envValues.ContainsKey("BACKUP_DIR")) { $envValues["BACKUP_DIR"] } else { "backups" }
$retention = if ($RetentionDays -ge 0) { $RetentionDays } elseif ($envValues.ContainsKey("BACKUP_RETENTION_DAYS")) { [int]$envValues["BACKUP_RETENTION_DAYS"] } else { 30 }
$backupRoot = Join-Path $apiRoot $backupDirName

New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null

$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$backupFile = Join-Path $backupRoot "backup_$timestamp.sql"

$env:PGPASSWORD = $dbParts["Password"]

try {
  & $PgDumpPath `
    -h $dbParts["Host"] `
    -p $dbParts["Port"] `
    -U $dbParts["Username"] `
    -d $dbParts["DatabaseName"] `
    --no-owner `
    --no-privileges `
    --encoding=UTF8 `
    --file=$backupFile

  if ($LASTEXITCODE -ne 0) {
    throw "pg_dump failed with exit code $LASTEXITCODE"
  }

  Get-ChildItem -Path $backupRoot -Filter *.sql |
    Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-$retention) } |
    Remove-Item -Force -ErrorAction SilentlyContinue
} finally {
  Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
}

Write-Host "Backup created: $backupFile" -ForegroundColor Green
