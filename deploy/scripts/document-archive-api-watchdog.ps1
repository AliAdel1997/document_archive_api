param(
  [string]$InstallRoot = "D:\document_archive_api\deploy"
)

$ErrorActionPreference = "Stop"

. (Join-Path $PSScriptRoot "env-helpers.ps1")

$apiRoot = Join-Path $InstallRoot "api"
$logsRoot = Join-Path $InstallRoot "logs"
$envPath = Join-Path $apiRoot ".env"
$exePath = Join-Path $apiRoot "document_archiving_server.exe"
$outLog = Join-Path $logsRoot "document_archiving_server.out.log"
$errLog = Join-Path $logsRoot "document_archiving_server.err.log"
$processName = "document_archiving_server"

if (-not (Test-Path $envPath)) {
  throw ".env was not found: $envPath"
}

if (-not (Test-Path $exePath)) {
  throw "document_archiving_server.exe was not found: $exePath"
}

New-Item -ItemType Directory -Path $logsRoot -Force | Out-Null
$envValues = Get-EnvFileValues -EnvPath $envPath
$apiPort = if ($envValues.ContainsKey("API_PORT")) { $envValues["API_PORT"] } else { "8081" }
$healthUrl = "http://127.0.0.1:$apiPort/health"

function Get-ServerProcess {
  return Get-Process -Name $processName -ErrorAction SilentlyContinue | Select-Object -First 1
}

function Start-ServerProcess {
  Start-Process `
    -FilePath $exePath `
    -WorkingDirectory $apiRoot `
    -RedirectStandardOutput $outLog `
    -RedirectStandardError $errLog `
    -WindowStyle Hidden

  Start-Sleep -Seconds 5
}

function Test-ServerHealth {
  try {
    Invoke-WebRequest -Uri $healthUrl -UseBasicParsing -TimeoutSec 5 | Out-Null
    return $true
  } catch {
    return $false
  }
}

while ($true) {
  $process = Get-ServerProcess

  if ($null -eq $process) {
    Start-ServerProcess
    Start-Sleep -Seconds 10
    continue
  }

  if (-not (Test-ServerHealth)) {
    Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    Start-ServerProcess
  }

  Start-Sleep -Seconds 15
}
