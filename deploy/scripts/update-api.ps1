param(
  [string]$InstallRoot = "D:\document_archive_api\deploy"
)

# Updates the Document Archive API to the build in api\document_archiving_server.exe
# and verifies it is running. Must be run from an elevated PowerShell
# (Run as administrator) because the current server runs elevated.
#
# Note: messages are in English on purpose. Windows PowerShell 5.1 reads
# script files without a BOM using the system code page, which corrupts
# Arabic text and can break the script's syntax.

$ErrorActionPreference = "Stop"

$apiRoot = Join-Path $InstallRoot "api"
$exePath = Join-Path $apiRoot "document_archiving_server.exe"
$processName = "document_archiving_server"

$principal = New-Object Security.Principal.WindowsPrincipal(
  [Security.Principal.WindowsIdentity]::GetCurrent()
)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  Write-Host "Run this script from PowerShell as Administrator." -ForegroundColor Red
  exit 1
}

if (-not (Test-Path $exePath)) {
  Write-Host "Server executable not found: $exePath" -ForegroundColor Red
  exit 1
}

. (Join-Path $PSScriptRoot "env-helpers.ps1")
$envValues = Get-EnvFileValues -EnvPath (Join-Path $apiRoot ".env")
$apiPort = if ($envValues.ContainsKey("API_PORT")) { $envValues["API_PORT"] } else { "8081" }
$healthUrl = "http://127.0.0.1:$apiPort/health"

# 1) Stop the old version.
$running = Get-Process -Name $processName -ErrorAction SilentlyContinue
if ($running) {
  Write-Host "Stopping current server (PID $($running.Id -join ', '))..." -ForegroundColor Cyan
  $running | Stop-Process -Force
  $running | ForEach-Object { $_.WaitForExit(10000) | Out-Null }
}

# 2) Give the watchdog a chance to restart it with the new build; otherwise start it.
Write-Host "Waiting for automatic restart (up to 20 seconds)..." -ForegroundColor Cyan
$deadline = (Get-Date).AddSeconds(20)
while ((Get-Date) -lt $deadline -and -not (Get-Process -Name $processName -ErrorAction SilentlyContinue)) {
  Start-Sleep -Seconds 1
}

if (-not (Get-Process -Name $processName -ErrorAction SilentlyContinue)) {
  Write-Host "No watchdog detected. Starting the server directly..." -ForegroundColor Yellow
  Start-Process -FilePath $exePath -WorkingDirectory $apiRoot -WindowStyle Hidden
}

# 3) Verify the server answers.
$healthy = $false
for ($i = 0; $i -lt 30; $i++) {
  try {
    Invoke-WebRequest -Uri $healthUrl -UseBasicParsing -TimeoutSec 3 | Out-Null
    $healthy = $true
    break
  } catch {
    Start-Sleep -Seconds 1
  }
}

if (-not $healthy) {
  Write-Host "Server did not respond at $healthUrl. Check the logs folder." -ForegroundColor Red
  exit 1
}

# 4) Verify it is running the new file, not a renamed old copy.
$proc = Get-Process -Name $processName | Select-Object -First 1
$runningPath = $proc.Path
$expected = (Resolve-Path $exePath).Path
if ($runningPath -and ($runningPath -ne $expected)) {
  Write-Host "Warning: server is running from a different file: $runningPath" -ForegroundColor Yellow
  exit 1
}

Write-Host "Update complete. Server running (PID $($proc.Id)) from $runningPath" -ForegroundColor Green
