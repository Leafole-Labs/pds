<#
.SYNOPSIS
  Starts Leafole PDS natively on Windows.

.DESCRIPTION
  Loads environment variables from a pds.env file and starts the PDS service.
  Run install.ps1 first to generate the config.

.PARAMETER EnvFile
  Path to pds.env. Default: C:\leafole-pds\data\pds.env

.PARAMETER Port
  Optional port override (sets PDS_PORT for this process).
#>
[CmdletBinding()]
param(
  [string]$EnvFile = "C:\leafole-pds\data\pds.env",
  [int]$Port = 0
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Step([string]$msg) { Write-Host "[leafole-pds] $msg" -ForegroundColor Cyan }
function Fail([string]$msg) { Write-Host "[leafole-pds] ERROR: $msg" -ForegroundColor Red; exit 1 }

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$ServiceDir = Join-Path $RepoRoot "service"
$Entry = Join-Path $ServiceDir "index.ts"

if (-not (Test-Path $EnvFile)) { Fail "Env file not found: $EnvFile. Run scripts/windows/install.ps1 first." }
if (-not (Test-Path $Entry)) { Fail "Service entrypoint not found: $Entry" }
if (-not (Get-Command node -ErrorAction SilentlyContinue)) { Fail "Node.js was not found in PATH." }

# Load env file (KEY=VALUE, ignores blank lines and # comments)
Get-Content -Path $EnvFile -Encoding UTF8 | ForEach-Object {
  $line = $_.Trim()
  if ($line.Length -eq 0 -or $line.StartsWith('#')) { return }
  $idx = $line.IndexOf('=')
  if ($idx -lt 1) { return }
  $name = $line.Substring(0, $idx).Trim()
  $value = $line.Substring($idx + 1)
  # strip optional surrounding quotes
  if (($value.StartsWith('"') -and $value.EndsWith('"')) -or ($value.StartsWith("'") -and $value.EndsWith("'"))) {
    if ($value.Length -ge 2) { $value = $value.Substring(1, $value.Length - 2) }
  }
  [Environment]::SetEnvironmentVariable($name, $value, 'Process')
}

if ($Port -gt 0) { [Environment]::SetEnvironmentVariable('PDS_PORT', "$Port", 'Process') }
if ([string]::IsNullOrWhiteSpace($env:PDS_PORT)) { $env:PDS_PORT = '3000' }

if (-not (Test-Path (Join-Path $ServiceDir "node_modules\@atproto\pds\package.json"))) {
  Fail "Dependencies are missing. Run: cd `"$ServiceDir`"; pnpm install --frozen-lockfile"
}

Write-Step "Starting Leafole PDS"
Write-Step "Hostname: $($env:PDS_HOSTNAME)"
Write-Step "Data dir: $($env:PDS_DATA_DIRECTORY)"
Write-Step "Port: $($env:PDS_PORT)"
Write-Step "Health check: http://localhost:$($env:PDS_PORT)/xrpc/_health"
Write-Host ""

Push-Location $ServiceDir
try {
  & node --enable-source-maps index.ts
  exit $LASTEXITCODE
} finally {
  Pop-Location
}
