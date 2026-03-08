#Requires -Version 5.0
<#
.SYNOPSIS
    Installs VPS Manager and registers the 'vps' command in your PowerShell profile.
.EXAMPLE
    .\install.ps1
    .\install.ps1 -Uninstall
#>

param([switch]$Uninstall)

$INSTALL_DIR  = "$HOME\vps-manager"
$SCRIPT_DEST  = "$INSTALL_DIR\vps.ps1"
$PROFILE_MARK = "# VPS Manager"
$PROFILE_LINE = "function vps { & `"$INSTALL_DIR\vps.ps1`" @args }"

function Write-OK($m)   { Write-Host "  [+] $m" -ForegroundColor Green }
function Write-Err($m)  { Write-Host "  [!] $m" -ForegroundColor Red }
function Write-Info($m) { Write-Host "  [>] $m" -ForegroundColor Yellow }

Write-Host ""
Write-Host "  +================================+" -ForegroundColor Cyan
Write-Host "  |     VPS MANAGER  INSTALLER     |" -ForegroundColor Cyan
Write-Host "  +================================+" -ForegroundColor Cyan
Write-Host ""

# ── Uninstall ────────────────────────────────────────────────────────────────
if ($Uninstall) {
    Write-Info "Uninstalling VPS Manager..."
    Write-Host ""

    # Remove profile entry
    if (Test-Path $PROFILE) {
        $content = Get-Content $PROFILE -Raw
        if ($content -match [regex]::Escape($PROFILE_MARK)) {
            $content = $content -replace "`r?`n$([regex]::Escape($PROFILE_MARK))`r?`n$([regex]::Escape($PROFILE_LINE))", ""
            Set-Content $PROFILE -Value $content -Encoding UTF8
            Write-OK "Removed 'vps' from profile."
        } else {
            Write-Info "'vps' not found in profile — skipping."
        }
    }

    $confirm = Read-Host "  Also DELETE all data in $INSTALL_DIR? [y/N]"
    if ($confirm -eq 'y' -or $confirm -eq 'Y') {
        Remove-Item $INSTALL_DIR -Recurse -Force
        Write-OK "Deleted: $INSTALL_DIR"
    } else {
        Write-Info "Data kept at: $INSTALL_DIR"
    }

    Write-Host ""
    Write-OK "Uninstall complete. Restart your terminal."
    Write-Host ""
    return
}

# ── Install ──────────────────────────────────────────────────────────────────

# Check PowerShell version
if ($PSVersionTable.PSVersion.Major -lt 5) {
    Write-Err "PowerShell 5.0 or later is required."
    exit 1
}

# Check SSH
$sshCmd = Get-Command ssh -ErrorAction SilentlyContinue
if ($null -eq $sshCmd) {
    Write-Err "OpenSSH client not found in PATH."
    Write-Info "Install it via: Settings > Apps > Optional Features > OpenSSH Client"
    Write-Host ""
    $continue = Read-Host "  Continue anyway? [y/N]"
    if ($continue -ne 'y' -and $continue -ne 'Y') { exit 1 }
} else {
    Write-OK "OpenSSH found: $($sshCmd.Source)"
}

# Create install directory
if (!(Test-Path $INSTALL_DIR)) {
    New-Item -ItemType Directory -Path $INSTALL_DIR | Out-Null
    Write-OK "Created directory: $INSTALL_DIR"
} else {
    Write-Info "Directory exists: $INSTALL_DIR"
}

# Copy script
$scriptSrc = Join-Path $PSScriptRoot "vps.ps1"
if (!(Test-Path $scriptSrc)) {
    Write-Err "vps.ps1 not found next to install.ps1 ($scriptSrc)"
    exit 1
}
Copy-Item $scriptSrc -Destination $SCRIPT_DEST -Force
Write-OK "Installed: $SCRIPT_DEST"

# Create backups dir
$bakDir = "$INSTALL_DIR\backups"
if (!(Test-Path $bakDir)) {
    New-Item -ItemType Directory -Path $bakDir | Out-Null
}

# Add to PowerShell profile
if (!(Test-Path $PROFILE)) {
    New-Item -ItemType File -Path $PROFILE -Force | Out-Null
}

$profileContent = Get-Content $PROFILE -Raw -ErrorAction SilentlyContinue
if ($profileContent -and $profileContent -match [regex]::Escape("vps-manager\vps.ps1")) {
    Write-Info "'vps' command already in profile — skipping."
} else {
    Add-Content $PROFILE -Value "`n$PROFILE_MARK`n$PROFILE_LINE" -Encoding UTF8
    Write-OK "Added 'vps' to profile: $PROFILE"
}

Write-Host ""
Write-OK "Installation complete!"
Write-Info "Restart your terminal (or run: . `$PROFILE) and then type 'vps' to start."
Write-Host ""
