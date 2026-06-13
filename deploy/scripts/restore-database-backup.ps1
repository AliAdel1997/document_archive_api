param(
  [string]$InstallRoot = "D:\document_archive_api\deploy",
  [Parameter(Mandatory = $true)]
  [string]$BackupFile,
  [string]$PsqlPath = "psql",
  [switch]$RecreateDatabase
)

$ErrorActionPreference = "Stop"

. (Join-Path $PSScriptRoot "env-helpers.ps1")

$apiRoot = Join-Path $InstallRoot "api"
$envPath = Join-Path $apiRoot ".env"

if (-not (Test-Path $BackupFile)) {
  throw "Backup file not found: $BackupFile"
}

$envValues = Get-EnvFileValues -EnvPath $envPath
$dbParts = Get-DatabaseUrlParts -DatabaseUrl $envValues["DATABASE_URL"]

function Invoke-Psql {
  param(
    [string[]]$Arguments
  )

  & $PsqlPath @Arguments
  if ($LASTEXITCODE -ne 0) {
    throw "psql failed with exit code $LASTEXITCODE"
  }
}

$env:PGPASSWORD = $dbParts["Password"]

try {
  if ($RecreateDatabase) {
    Invoke-Psql -Arguments @(
      '-h', $dbParts["Host"],
      '-p', $dbParts["Port"],
      '-U', $dbParts["Username"],
      '-d', 'postgres',
      '-c', "DROP DATABASE IF EXISTS $($dbParts["DatabaseName"]) WITH (FORCE);"
    )

    Invoke-Psql -Arguments @(
      '-h', $dbParts["Host"],
      '-p', $dbParts["Port"],
      '-U', $dbParts["Username"],
      '-d', 'postgres',
      '-c', "CREATE DATABASE $($dbParts["DatabaseName"]);"
    )
  }

  Invoke-Psql -Arguments @(
    '-h', $dbParts["Host"],
    '-p', $dbParts["Port"],
    '-U', $dbParts["Username"],
    '-d', $dbParts["DatabaseName"],
    '-f', $BackupFile
  )
} finally {
  Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
}

Write-Host "Backup restored successfully." -ForegroundColor Green
