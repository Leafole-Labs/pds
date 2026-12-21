<#
.SYNOPSIS
  Installs and configures Leafole PDS for native Windows execution.

.DESCRIPTION
  Leafole PDS is a Windows-portable distribution based on the official Bluesky PDS.
  This script prepares a local data directory, generates secrets, writes pds.env,
  and installs service dependencies. It does NOT disable invite codes.

.PARAMETER DataDir
  Data directory for PDS state (SQLite, blobs, config). Default: C:\leafole-pds\data

.PARAMETER Hostname
  Public hostname for the PDS (e.g. pds.example.com). Use "localhost" only for local testing.

.PARAMETER AdminEmail
  Admin contact email (optional).

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\scripts\windows\install.ps1 -Hostname pds.example.com
#>
[CmdletBinding()]
param(
  [string]$DataDir = "C:\leafole-pds\data",
  [string]$Hostname = "",
  [string]$AdminEmail = ""
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Step([string]$msg) { Write-Host "[leafole-pds] $msg" -ForegroundColor Cyan }
function Write-Warn([string]$msg) { Write-Host "[leafole-pds] WARNING: $msg" -ForegroundColor Yellow }
function Fail([string]$msg) { Write-Host "[leafole-pds] ERROR: $msg" -ForegroundColor Red; exit 1 }

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$ServiceDir = Join-Path $RepoRoot "service"
$EnvFile = Join-Path $DataDir "pds.env"

Write-Step "Leafole PDS (Windows native) installer"
Write-Step "Repo: $RepoRoot"
Write-Step "Data dir: $DataDir"

if (-not (Test-Path (Join-Path $ServiceDir "package.json"))) {
  Fail "service/package.json not found. Run this script from the Leafole PDS repository."
}

# --- prerequisites ---
$node = Get-Command node -ErrorAction SilentlyContinue
if (-not $node) { Fail "Node.js was not found. Install Node.js 20+ (recommended: Node 24 LTS) and re-run." }
$nodeVersion = (& node -v).Trim()
Write-Step "Node.js: $nodeVersion"

$pnpm = Get-Command pnpm -ErrorAction SilentlyContinue
$npm = Get-Command npm -ErrorAction SilentlyContinue
if (-not $pnpm -and -not $npm) { Fail "Neither pnpm nor npm was found. Install pnpm (recommended) or npm." }

# --- hostname ---
if ([string]::IsNullOrWhiteSpace($Hostname)) {
  $Hostname = Read-Host "Enter public PDS hostname (e.g. pds.example.com; use localhost for local testing)"
}
if ([string]::IsNullOrWhiteSpace($Hostname)) { Fail "Hostname is required." }
if ($Hostname -match '^\d{1,3}(\.\d{1,3}){3}$') { Fail "Hostname must be a DNS name, not an IP address." }

if ([string]::IsNullOrWhiteSpace($AdminEmail)) {
  $AdminEmail = Read-Host "Admin email (optional, press Enter to skip)"
}

# --- data dir ---
if (-not (Test-Path $DataDir)) {
  Write-Step "Creating data directory"
  New-Item -ItemType Directory -Force -Path $DataDir | Out-Null
}
$blobDir = Join-Path $DataDir "blocks"
if (-not (Test-Path $blobDir)) { New-Item -ItemType Directory -Force -Path $blobDir | Out-Null }

# --- deps ---
if (-not (Test-Path (Join-Path $ServiceDir "node_modules\@atproto\pds\package.json"))) {
  Write-Step "Installing service dependencies"
  Push-Location $ServiceDir
  try {
    if ($pnpm) {
      & pnpm install --frozen-lockfile
    } else {
      Write-Warn "pnpm not found; falling back to npm install (pnpm is recommended for this repo)."
      & npm install
    }
    if ($LASTEXITCODE -ne 0) { Fail "Dependency installation failed." }
  } finally {
    Pop-Location
  }
} else {
  Write-Step "Service dependencies already present (skipping install)"
}

# --- secrets / env ---
if (Test-Path $EnvFile) {
  Write-Warn "Config already exists: $EnvFile"
  $overwrite = Read-Host "Overwrite existing pds.env? (y/N)"
  if ($overwrite -notmatch '^[Yy]$') {
    Write-Step "Keeping existing config. Installation checks complete."
    Write-Step "Start with: powershell -ExecutionPolicy Bypass -File .\scripts\windows\start.ps1 -EnvFile `"$EnvFile`""
    exit 0
  }
}

Write-Step "Generating secrets"
$jwt = (& node -e "console.log(require('crypto').randomBytes(32).toString('hex'))").Trim()
$adminPassword = (& node -e "console.log(require('crypto').randomBytes(16).toString('hex'))").Trim()
$plc = (& node -e "const {generateKeyPairSync}=require('crypto'); const {privateKey}=generateKeyPairSync('ec',{namedCurve:'secp256k1'}); const der=privateKey.export({format:'der',type:'pkcs8'}); console.log(Buffer.from(der).subarray(-32).toString('hex'))").Trim()

if ([string]::IsNullOrWhiteSpace($jwt) -or [string]::IsNullOrWhiteSpace($adminPassword) -or [string]::IsNullOrWhiteSpace($plc)) {
  Fail "Failed to generate secrets with Node.js crypto."
}

$isLocal = $Hostname -eq "localhost" -or $Hostname -eq "127.0.0.1"
$serviceDidLine = ""
$devModeLine = ""
if ($isLocal) {
  $serviceDidLine = "PDS_SERVICE_DID=did:web:localhost"
  $devModeLine = "PDS_DEV_MODE=true"
  Write-Warn "localhost selected: enabling PDS_DEV_MODE for local testing. Do NOT use dev mode on a public server."
}

$adminEmailLine = ""
if (-not [string]::IsNullOrWhiteSpace($AdminEmail)) {
  $adminEmailLine = "PDS_ADMIN_EMAIL=$AdminEmail"
}

$content = @(
  "# Leafole PDS configuration (generated for Windows native runtime)"
  "PDS_HOSTNAME=$Hostname"
  "PDS_JWT_SECRET=$jwt"
  "PDS_ADMIN_PASSWORD=$adminPassword"
  "PDS_PLC_ROTATION_KEY_K256_PRIVATE_KEY_HEX=$plc"
  "PDS_DATA_DIRECTORY=$DataDir"
  "PDS_BLOBSTORE_DISK_LOCATION=$blobDir"
  "PDS_BLOB_UPLOAD_LIMIT=314572800"
  "PDS_DID_PLC_URL=https://plc.directory"
  "PDS_BSKY_APP_VIEW_URL=https://api.bsky.app"
  "PDS_BSKY_APP_VIEW_DID=did:web:api.bsky.app"
  "PDS_REPORT_SERVICE_URL=https://mod.bsky.app"
  "PDS_REPORT_SERVICE_DID=did:plc:ar7c4by46qjdydhdevvrndac"
  "PDS_CRAWLERS=https://bsky.network"
  "LOG_ENABLED=true"
  "PDS_RATE_LIMITS_ENABLED=true"
  "# Invite codes must stay required on any PDS reachable from the internet."
  "# Disabling them lets anyone script mass signups on your server. See README."
  "PDS_INVITE_REQUIRED=true"
  $adminEmailLine
  $devModeLine
  $serviceDidLine
) | Where-Object { $_ -ne "" }

Set-Content -Path $EnvFile -Value $content -Encoding UTF8
Write-Step "Wrote config: $EnvFile"

Write-Host ""
Write-Host "Leafole PDS Windows setup complete." -ForegroundColor Green
Write-Host "Data directory: $DataDir"
Write-Host "Config:         $EnvFile"
Write-Host "Admin password: $adminPassword"
Write-Host ""
Write-Host "IMPORTANT: Save the admin password now. It is stored in pds.env."
Write-Host ""
Write-Host "Next steps:" 
Write-Host "  1. Review $EnvFile"
Write-Host "  2. Start: powershell -ExecutionPolicy Bypass -File .\scripts\windows\start.ps1 -EnvFile `"$EnvFile`""
Write-Host "  3. Health check: http://localhost:3000/xrpc/_health (or your configured port)"
Write-Host ""
if (-not $isLocal) {
  Write-Host "For a public server, also configure DNS, TLS/reverse proxy, and firewall rules." -ForegroundColor Yellow
  Write-Host "Do NOT expose a PDS to the public internet without invite codes enabled." -ForegroundColor Yellow
}
