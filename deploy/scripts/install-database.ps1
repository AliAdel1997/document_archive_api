param(
  [string]$InstallRoot = "D:\document_archive_api\deploy",
  [Parameter(Mandatory = $true)]
  [string]$DatabasePassword,
  [string]$DatabaseHost = "localhost",
  [string]$DatabasePort = "5432",
  [string]$DatabaseUser = "postgres",
  [string]$DatabaseName = "document_archiving",
  [string]$PsqlPath = "psql",
  [switch]$RecreateDatabase
)

$ErrorActionPreference = "Stop"

$sqlRoot = Join-Path $InstallRoot "sql"
if (-not (Test-Path $sqlRoot)) {
  throw "SQL folder was not found: $sqlRoot"
}

function Invoke-Psql {
  param(
    [string[]]$Arguments
  )

  & $PsqlPath @Arguments
  if ($LASTEXITCODE -ne 0) {
    throw "psql failed with exit code $LASTEXITCODE"
  }
}

function ConvertTo-TrimmedText {
  param(
    [AllowNull()]
    [object]$Value
  )

  if ($null -eq $Value) {
    return ""
  }

  if ($Value -is [array]) {
    return ($Value -join "").Trim()
  }

  return $Value.ToString().Trim()
}

$env:PGPASSWORD = $DatabasePassword

try {
  $databaseExists = & $PsqlPath -h $DatabaseHost -p $DatabasePort -U $DatabaseUser -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname = '$DatabaseName';"
  if ($LASTEXITCODE -ne 0) {
    throw "Could not check database existence."
  }
  $databaseExists = ConvertTo-TrimmedText $databaseExists

  if ($RecreateDatabase -and $databaseExists -eq '1') {
    Invoke-Psql -Arguments @(
      '-h', $DatabaseHost,
      '-p', $DatabasePort,
      '-U', $DatabaseUser,
      '-d', 'postgres',
      '-c', "DROP DATABASE IF EXISTS $DatabaseName WITH (FORCE);"
    )
    $databaseExists = ''
  }

  if ($databaseExists -ne '1') {
    Invoke-Psql -Arguments @(
      '-h', $DatabaseHost,
      '-p', $DatabasePort,
      '-U', $DatabaseUser,
      '-d', 'postgres',
      '-c', "CREATE DATABASE $DatabaseName;"
    )
  }

  $sqlFiles = Get-ChildItem -Path $sqlRoot -Filter *.sql | Sort-Object Name
  foreach ($sqlFile in $sqlFiles) {
    Write-Host "Running SQL file: $($sqlFile.Name)" -ForegroundColor Cyan
    Invoke-Psql -Arguments @(
      '-h', $DatabaseHost,
      '-p', $DatabasePort,
      '-U', $DatabaseUser,
      '-d', $DatabaseName,
      '-f', $sqlFile.FullName
    )
  }
} finally {
  Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
}

Write-Host "Database setup completed for: $DatabaseName" -ForegroundColor Green
