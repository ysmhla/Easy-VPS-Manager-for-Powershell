#Requires -Version 5.0

$VERSION = "2.0.0"
$VPS_DIR = "$HOME\vps-manager"
$DB      = "$VPS_DIR\vps_db.txt"
$CFG     = "$VPS_DIR\config.txt"
$BAK_DIR = "$VPS_DIR\backups"

if (!(Test-Path $VPS_DIR)) { New-Item -ItemType Directory -Path $VPS_DIR | Out-Null }
if (!(Test-Path $DB))      { New-Item -ItemType File      -Path $DB      | Out-Null }
if (!(Test-Path $BAK_DIR)) { New-Item -ItemType Directory -Path $BAK_DIR | Out-Null }

#  UI helpers 
function Write-OK($msg)   { Write-Host "  [+] $msg" -ForegroundColor Green }
function Write-Err($msg)  { Write-Host "  [!] $msg" -ForegroundColor Red }
function Write-Info($msg) { Write-Host "  [>] $msg" -ForegroundColor Yellow }
function Write-Dim($msg)  { Write-Host "  $msg"     -ForegroundColor DarkGray }
function Write-Sep        { Write-Host "  ----------------------------------------" -ForegroundColor DarkGray }

function Show-Header {
    param([string]$Title = "")
    Write-Host ""
    Write-Host "  +================================+" -ForegroundColor Cyan
    Write-Host "  |         VPS  MANAGER           |" -ForegroundColor Cyan
    Write-Host "  +================================+" -ForegroundColor Cyan
    Write-Host "  v$VERSION" -ForegroundColor DarkGray
    if ($Title) {
        Write-Host ""
        Write-Host "  >> $Title" -ForegroundColor Yellow
    }
    Write-Host ""
}

#  Config 
function Get-Config {
    $cfg = @{ default_user = ""; default_port = "22"; default_key = ""; setup_done = "false"; version = "" }
    if (!(Test-Path $CFG)) { return $cfg }
    foreach ($line in (Get-Content $CFG)) {
        if ($line -match '^([^=]+)=(.*)$') { $cfg[$matches[1].Trim()] = $matches[2].Trim() }
    }
    return $cfg
}

function Save-Config($cfg) {
    $cfg.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" } | Set-Content $CFG -Encoding UTF8
}

#  DB helpers 
function Get-Servers {
    if (!(Test-Path $DB)) { return @() }
    return @(Get-Content $DB | Where-Object { $_.Trim() -ne "" })
}

function Save-Servers($servers) {
    $arr = @($servers | Where-Object { $_ })
    if ($arr.Count -eq 0) { Set-Content $DB -Value "" -Encoding UTF8 }
    else { $arr | Set-Content $DB -Encoding UTF8 }
}

function Parse-Line($line) {
    $parts = $line -split "\|"
    # Legacy format: name|ip|user|key  (4 fields)
    if ($parts.Count -eq 4) {
        return @{ name = $parts[0]; ip = $parts[1]; user = $parts[2]; port = "22"; auth = "key"; key = $parts[3] }
    }
    # Current format: name|ip|user|port|auth|key  (6 fields)
    if ($parts.Count -ge 6) {
        return @{ name = $parts[0]; ip = $parts[1]; user = $parts[2]; port = $parts[3]; auth = $parts[4]; key = $parts[5] }
    }
    return $null
}

function Encode-Line($s) {
    return "$($s.name)|$($s.ip)|$($s.user)|$($s.port)|$($s.auth)|$($s.key)"
}

#  First-time setup 
function Invoke-Setup {
    param([switch]$Reinstall)
    Show-Header "SETUP WIZARD"

    if (!$Reinstall) {
        Write-Host "  Welcome to VPS Manager!" -ForegroundColor White
        Write-Host "  Let's configure a few defaults before you start." -ForegroundColor DarkGray
        Write-Host ""
    }

    # Check SSH
    $sshCmd = Get-Command ssh -ErrorAction SilentlyContinue
    if ($null -eq $sshCmd) {
        Write-Err "SSH not found in PATH."
        Write-Info "Windows: Settings > Apps > Optional Features > OpenSSH Client"
        Write-Host ""
        return
    }
    Write-OK "SSH found: $($sshCmd.Source)"
    Write-Host ""

    $cfg = Get-Config

    $defUser = Read-Host "  Default SSH username    (Enter to skip)"
    $defPort = Read-Host "  Default SSH port        [22]"
    $defKey  = Read-Host "  Default SSH key path    (Enter to skip)"

    if ($defUser) { $cfg["default_user"] = $defUser }
    $cfg["default_port"] = if ($defPort) { $defPort } else { "22" }

    if ($defKey) {
        if (Test-Path $defKey) { $cfg["default_key"] = $defKey; Write-OK "Default key saved." }
        else                   { Write-Err "Key not found  skipping default key." }
    }

    $cfg["setup_done"] = "true"
    $cfg["version"]    = $VERSION
    Save-Config $cfg

    Write-Host ""
    Write-OK "Setup complete!  Run 'vps' to see all commands."
    Write-Host ""
}

#  Add VPS 
function Add-VPS {
    Show-Header "ADD NEW VPS"
    $cfg = Get-Config

    $name = Read-Host "  Friendly name"
    if (!$name) { Write-Err "Name cannot be empty."; return }

    # Duplicate check
    foreach ($line in (Get-Servers)) {
        $s = Parse-Line $line
        if ($s -and $s.name -eq $name) { Write-Err "A VPS named '$name' already exists."; return }
    }

    $ip   = Read-Host "  IP / Hostname"
    if (!$ip) { Write-Err "IP/Hostname cannot be empty."; return }

    $user = Read-Host "  SSH Username            [$($cfg.default_user)]"
    if (!$user) { $user = $cfg.default_user }
    if (!$user) { Write-Err "Username is required."; return }

    $port = Read-Host "  SSH Port                [$($cfg.default_port)]"
    if (!$port) { $port = $cfg.default_port }
    if (!$port) { $port = "22" }

    Write-Host ""
    Write-Host "  Authentication type:" -ForegroundColor Yellow
    Write-Host "  [1] SSH Key      (recommended)" -ForegroundColor Cyan
    Write-Host "  [2] Password     (enter password at prompt)" -ForegroundColor Cyan
    Write-Host "  [3] No auth      (e.g. host-based / agent forwarding)" -ForegroundColor Cyan
    Write-Host ""
    $authChoice = Read-Host "  Select [1]"
    if (!$authChoice) { $authChoice = "1" }

    $auth = "key"
    $key  = ""

    switch ($authChoice) {
        "1" {
            $auth = "key"
            $key  = Read-Host "  SSH Key Path            [$($cfg.default_key)]"
            if (!$key) { $key = $cfg.default_key }
            if (!$key)              { Write-Err "Key path is required for key auth."; return }
            if (!(Test-Path $key))  { Write-Err "Key file not found: $key"; return }
        }
        "2" { $auth = "password"; $key = "" }
        "3" { $auth = "none";     $key = "" }
        default { Write-Err "Invalid choice."; return }
    }

    $tags = Read-Host "  Tags / notes (optional, e.g. 'prod web')"

    Encode-Line @{ name = $name; ip = $ip; user = $user; port = $port; auth = $auth; key = $key } |
        Add-Content $DB -Encoding UTF8

    Write-Host ""
    Write-OK "VPS '$name' added."
    Write-Dim "Quick connect: vps $name"
    Write-Host ""
}

#  List VPS 
function List-VPS {
    param([switch]$Silent)
    $servers = Get-Servers
    if ($servers.Count -eq 0) {
        if (!$Silent) { Write-Info "No entries saved. Use 'vps add' to add one." }
        return $false
    }
    Write-Host ("  {0,-4} {1,-20} {2,-30} {3,-6} {4}" -f "#", "Name", "User@Host", "Port", "Auth") -ForegroundColor DarkGray
    Write-Host ("  {0,-4} {1,-20} {2,-30} {3,-6} {4}" -f "--", "----", "---------", "----", "----") -ForegroundColor DarkGray
    $i = 1
    foreach ($line in $servers) {
        $s = Parse-Line $line
        if ($null -eq $s) { continue }
        $hostStr = "$($s.user)@$($s.ip)"
        Write-Host "  " -NoNewline
        Write-Host ("{0,-4}" -f "[$i]")   -NoNewline -ForegroundColor Cyan
        Write-Host ("{0,-20}" -f $s.name) -NoNewline -ForegroundColor White
        Write-Host ("{0,-30}" -f $hostStr)-NoNewline -ForegroundColor DarkCyan
        Write-Host ("{0,-6}" -f $s.port)  -NoNewline -ForegroundColor DarkGray
        switch ($s.auth) {
            "key"      { Write-Host "key"      -ForegroundColor Green }
            "password" { Write-Host "password" -ForegroundColor Yellow }
            "none"     { Write-Host "none"     -ForegroundColor DarkGray }
            default    { Write-Host $s.auth    -ForegroundColor DarkGray }
        }
        $i++
    }
    Write-Host ""
    return $true
}

#  SSH invoke 
function Invoke-SSH($s) {
    $portFlag = if ($s.port -and $s.port -ne "22") { @("-p", $s.port) } else { @() }
    Write-Host ""
    switch ($s.auth) {
        "key" {
            if (!(Test-Path $s.key)) { Write-Err "SSH key not found: $($s.key)"; return }
            Write-Info "Connecting to $($s.name) [$($s.user)@$($s.ip):$($s.port)] via key..."
            & ssh @portFlag -i "$($s.key)" "$($s.user)@$($s.ip)"
        }
        "password" {
            Write-Info "Connecting to $($s.name) [$($s.user)@$($s.ip):$($s.port)]  enter password when prompted..."
            & ssh @portFlag "$($s.user)@$($s.ip)"
        }
        "none" {
            Write-Info "Connecting to $($s.name) [$($s.user)@$($s.ip):$($s.port)]..."
            & ssh @portFlag "$($s.user)@$($s.ip)"
        }
        default {
            Write-Info "Connecting to $($s.name)..."
            & ssh @portFlag "$($s.user)@$($s.ip)"
        }
    }
}

#  Connect by name (quick) 
function Connect-ByName($name) {
    foreach ($line in (Get-Servers)) {
        $s = Parse-Line $line
        if ($s -and $s.name -ieq $name) { Invoke-SSH $s; return }
    }
    Write-Err "VPS '$name' not found.  Use 'vps list' to see all entries."
}

#  Connect (interactive) 
function Connect-VPS {
    $servers = Get-Servers
    if ($servers.Count -eq 0) { Write-Info "No VPS saved."; return }
    Show-Header "CONNECT"
    List-VPS
    $num = Read-Host "  Select number"
    if (-not ($num -match '^\d+$')) { Write-Err "Invalid input."; return }
    $idx = [int]$num - 1
    if ($idx -lt 0 -or $idx -ge $servers.Count) { Write-Err "Out of range."; return }
    Invoke-SSH (Parse-Line $servers[$idx])
}

#  Delete VPS 
function Delete-VPS {
    $servers = @(Get-Servers)
    if ($servers.Count -eq 0) { Write-Info "No VPS saved."; return }
    Show-Header "DELETE VPS"
    List-VPS
    $num = Read-Host "  Select number (or 'q' to cancel)"
    if ($num -eq 'q' -or $num -eq 'Q') { return }
    if (-not ($num -match '^\d+$')) { Write-Err "Invalid input."; return }
    $idx = [int]$num - 1
    if ($idx -lt 0 -or $idx -ge $servers.Count) { Write-Err "Out of range."; return }
    $removed = Parse-Line $servers[$idx]
    Write-Host ""
    $confirm = Read-Host "  Delete '$($removed.name)'? [y/N]"
    if ($confirm -ne 'y' -and $confirm -ne 'Y') { Write-Info "Cancelled."; return }
    $target  = $servers[$idx]
    $servers = @($servers | Where-Object { $_ -ne $target })
    Save-Servers $servers
    Write-OK "VPS '$($removed.name)' deleted."
    Write-Host ""
}

#  Rename VPS 
function Rename-VPS {
    $servers = @(Get-Servers)
    if ($servers.Count -eq 0) { Write-Info "No VPS saved."; return }
    Show-Header "RENAME VPS"
    List-VPS
    $num = Read-Host "  Select number"
    if (-not ($num -match '^\d+$')) { return }
    $idx = [int]$num - 1
    if ($idx -lt 0 -or $idx -ge $servers.Count) { Write-Err "Out of range."; return }
    $s   = Parse-Line $servers[$idx]
    $new = Read-Host "  New name for '$($s.name)'"
    if (!$new) { Write-Err "Name cannot be empty."; return }
    $s.name       = $new
    $servers[$idx] = Encode-Line $s
    Save-Servers $servers
    Write-OK "Renamed to '$new'."
    Write-Host ""
}

#  Edit VPS 
function Edit-VPS {
    $servers = @(Get-Servers)
    if ($servers.Count -eq 0) { Write-Info "No VPS saved."; return }
    Show-Header "EDIT VPS"
    List-VPS
    $num = Read-Host "  Select number"
    if (-not ($num -match '^\d+$')) { return }
    $idx = [int]$num - 1
    if ($idx -lt 0 -or $idx -ge $servers.Count) { Write-Err "Out of range."; return }
    $s = Parse-Line $servers[$idx]
    Write-Host ""
    Write-Dim "Leave blank to keep current value."
    Write-Host ""
    $v = Read-Host "  Name  [$($s.name)]"; if ($v) { $s.name = $v }
    $v = Read-Host "  IP    [$($s.ip)]";   if ($v) { $s.ip   = $v }
    $v = Read-Host "  User  [$($s.user)]"; if ($v) { $s.user = $v }
    $v = Read-Host "  Port  [$($s.port)]"; if ($v) { $s.port = $v }
    Write-Host ""
    Write-Host "  Auth: [1] Key  [2] Password  [3] None  (current: $($s.auth))" -ForegroundColor DarkGray
    $a = Read-Host "  Change auth? (Enter to keep)"
    switch ($a) {
        "1" {
            $s.auth = "key"
            $v = Read-Host "  Key path [$($s.key)]"
            if ($v) {
                if (!(Test-Path $v)) { Write-Err "Key not found: $v"; return }
                $s.key = $v
            }
        }
        "2" { $s.auth = "password"; $s.key = "" }
        "3" { $s.auth = "none";     $s.key = "" }
    }
    $servers[$idx] = Encode-Line $s
    Save-Servers $servers
    Write-OK "VPS '$($s.name)' updated."
    Write-Host ""
}

#  Info VPS 
function Info-VPS {
    $servers = @(Get-Servers)
    if ($servers.Count -eq 0) { Write-Info "No VPS saved."; return }
    Show-Header "VPS INFO"
    List-VPS
    $num = Read-Host "  Select number"
    if (-not ($num -match '^\d+$')) { return }
    $idx = [int]$num - 1
    if ($idx -lt 0 -or $idx -ge $servers.Count) { Write-Err "Out of range."; return }
    $s = Parse-Line $servers[$idx]
    Write-Host ""
    Write-Host "  +--------------------------------+" -ForegroundColor DarkCyan
    Write-Host "  Name    : " -NoNewline -ForegroundColor DarkGray; Write-Host $s.name -ForegroundColor White
    Write-Host "  Host    : " -NoNewline -ForegroundColor DarkGray; Write-Host $s.ip   -ForegroundColor Cyan
    Write-Host "  User    : " -NoNewline -ForegroundColor DarkGray; Write-Host $s.user -ForegroundColor Cyan
    Write-Host "  Port    : " -NoNewline -ForegroundColor DarkGray; Write-Host $s.port -ForegroundColor DarkGray
    Write-Host "  Auth    : " -NoNewline -ForegroundColor DarkGray
    switch ($s.auth) {
        "key"      { Write-Host "SSH Key"   -ForegroundColor Green }
        "password" { Write-Host "Password"  -ForegroundColor Yellow }
        "none"     { Write-Host "None"      -ForegroundColor DarkGray }
        default    { Write-Host $s.auth     -ForegroundColor DarkGray }
    }
    if ($s.key) {
        Write-Host "  Key     : " -NoNewline -ForegroundColor DarkGray; Write-Host $s.key -ForegroundColor DarkYellow
    }
    Write-Host "  +--------------------------------+" -ForegroundColor DarkCyan
    Write-Host ""
    Write-Dim "Quick connect: vps $($s.name)"
    Write-Host ""
}

#  Backup 
function Backup-DB {
    Show-Header "BACKUP"
    if (!(Test-Path $DB)) { Write-Err "No database found."; return }
    $ts   = Get-Date -Format "yyyyMMdd_HHmmss"
    $dest = "$BAK_DIR\vps_db_$ts.txt"
    Copy-Item $DB -Destination $dest
    Write-OK "Backup saved: $dest"
    Write-Host ""
    Write-Dim "All backups:"
    Get-ChildItem $BAK_DIR -Filter "*.txt" | Sort-Object LastWriteTime -Descending | ForEach-Object {
        Write-Dim "  $($_.Name)"
    }
    Write-Host ""
}

#  Restore 
function Restore-DB {
    Show-Header "RESTORE"
    $backups = @(Get-ChildItem $BAK_DIR -Filter "*.txt" -ErrorAction SilentlyContinue |
                 Sort-Object LastWriteTime -Descending)
    if ($backups.Count -eq 0) { Write-Info "No backups found. Run 'vps backup' first."; return }

    Write-Host "  Available backups:" -ForegroundColor Yellow
    Write-Host ""
    for ($i = 0; $i -lt $backups.Count; $i++) {
        $cnt = @(Get-Content $backups[$i].FullName | Where-Object { $_.Trim() }).Count
        Write-Host "  " -NoNewline
        Write-Host ("[{0}]" -f ($i + 1)) -NoNewline -ForegroundColor Cyan
        Write-Host " $($backups[$i].Name)" -NoNewline -ForegroundColor White
        Write-Host "  ($cnt entries)" -ForegroundColor DarkGray
    }
    Write-Host ""
    $num = Read-Host "  Select backup (or 'q' to cancel)"
    if ($num -eq 'q' -or $num -eq 'Q') { return }
    if (-not ($num -match '^\d+$')) { return }
    $idx = [int]$num - 1
    if ($idx -lt 0 -or $idx -ge $backups.Count) { Write-Err "Out of range."; return }

    # Auto-backup current before restore
    $ts = Get-Date -Format "yyyyMMdd_HHmmss"
    Copy-Item $DB -Destination "$BAK_DIR\vps_db_pre_restore_$ts.txt"

    Copy-Item $backups[$idx].FullName -Destination $DB
    Write-OK "Restored: $($backups[$idx].Name)"
    Write-Dim "Previous DB saved as: vps_db_pre_restore_$ts.txt"
    Write-Host ""
}

#  Export 
function Export-VPS {
    Show-Header "EXPORT"
    $servers = Get-Servers
    if ($servers.Count -eq 0) { Write-Info "No VPS saved."; return }
    $path = Read-Host "  Export path  [default: Desktop\vps_export.txt]"
    if (!$path) { $path = "$HOME\Desktop\vps_export.txt" }
    $servers | Set-Content $path -Encoding UTF8
    Write-OK "Exported $($servers.Count) entries to: $path"
    Write-Host ""
}

#  Import 
function Import-VPS {
    Show-Header "IMPORT"
    $path = Read-Host "  File to import"
    if (!(Test-Path $path)) { Write-Err "File not found: $path"; return }
    $lines   = @(Get-Content $path | Where-Object { $_.Trim() -ne "" })
    $valid   = @($lines | Where-Object { $null -ne (Parse-Line $_) })
    $invalid = $lines.Count - $valid.Count
    Write-Host ""
    Write-Info "Found $($valid.Count) valid, $invalid invalid entries."
    if ($valid.Count -eq 0) { Write-Err "Nothing to import."; return }
    $confirm = Read-Host "  Append to existing database? [y/N]"
    if ($confirm -ne 'y' -and $confirm -ne 'Y') { Write-Info "Cancelled."; return }
    # Auto-backup before import
    $ts = Get-Date -Format "yyyyMMdd_HHmmss"
    Copy-Item $DB -Destination "$BAK_DIR\vps_db_pre_import_$ts.txt"
    $valid | Add-Content $DB -Encoding UTF8
    Write-OK "Imported $($valid.Count) entries."
    Write-Host ""
}

#  Settings 
function Show-Settings {
    Show-Header "SETTINGS"
    $cfg = Get-Config
    Write-Host "  Current configuration:" -ForegroundColor Yellow
    Write-Host ""
    Write-Host "  Default user : " -NoNewline -ForegroundColor DarkGray
    Write-Host (if ($cfg.default_user) { $cfg.default_user } else { "(not set)" }) -ForegroundColor White
    Write-Host "  Default port : " -NoNewline -ForegroundColor DarkGray
    Write-Host (if ($cfg.default_port) { $cfg.default_port } else { "22" }) -ForegroundColor White
    Write-Host "  Default key  : " -NoNewline -ForegroundColor DarkGray
    Write-Host (if ($cfg.default_key)  { $cfg.default_key  } else { "(not set)" }) -ForegroundColor White
    Write-Host "  DB path      : " -NoNewline -ForegroundColor DarkGray; Write-Host $DB      -ForegroundColor DarkGray
    Write-Host "  Version      : " -NoNewline -ForegroundColor DarkGray; Write-Host $VERSION -ForegroundColor DarkCyan
    Write-Host ""
    Write-Host "  [1] Set default user"   -ForegroundColor Cyan
    Write-Host "  [2] Set default port"   -ForegroundColor Cyan
    Write-Host "  [3] Set default key"    -ForegroundColor Cyan
    Write-Host "  [4] Re-run setup wizard" -ForegroundColor Cyan
    Write-Host "  [q] Cancel"             -ForegroundColor DarkGray
    Write-Host ""
    $choice = Read-Host "  Select"
    switch ($choice) {
        "1" { $v = Read-Host "  New default user"; if ($v) { $cfg.default_user = $v; Save-Config $cfg; Write-OK "Saved." } }
        "2" { $v = Read-Host "  New default port"; if ($v) { $cfg.default_port = $v; Save-Config $cfg; Write-OK "Saved." } }
        "3" {
            $v = Read-Host "  New default key path"
            if ($v) {
                if (Test-Path $v) { $cfg.default_key = $v; Save-Config $cfg; Write-OK "Saved." }
                else { Write-Err "Key not found: $v" }
            }
        }
        "4" { Invoke-Setup -Reinstall }
    }
    Write-Host ""
}

#  Help 
function Show-Help {
    Show-Header
    $col1 = 18
    Write-Host "  MANAGE" -ForegroundColor Yellow
    Write-Host ""
    @(
        @("vps add",     "Add a new VPS entry"),
        @("vps list",    "List all saved entries"),
        @("vps connect", "Interactive connect menu"),
        @("vps delete",  "Remove an entry"),
        @("vps rename",  "Rename an entry"),
        @("vps edit",    "Edit all fields of an entry"),
        @("vps info",    "Show full details for an entry")
    ) | ForEach-Object {
        Write-Host "  " -NoNewline
        Write-Host ("{0,-$col1}" -f $_[0]) -NoNewline -ForegroundColor Cyan
        Write-Host $_[1] -ForegroundColor Gray
    }
    Write-Host ""
    Write-Host "  DATA" -ForegroundColor Yellow
    Write-Host ""
    @(
        @("vps backup",  "Backup the database"),
        @("vps restore", "Restore from a backup"),
        @("vps export",  "Export entries to a file"),
        @("vps import",  "Import entries from a file")
    ) | ForEach-Object {
        Write-Host "  " -NoNewline
        Write-Host ("{0,-$col1}" -f $_[0]) -NoNewline -ForegroundColor Cyan
        Write-Host $_[1] -ForegroundColor Gray
    }
    Write-Host ""
    Write-Host "  CONFIG" -ForegroundColor Yellow
    Write-Host ""
    @(
        @("vps settings", "View / change settings"),
        @("vps setup",    "Re-run setup wizard")
    ) | ForEach-Object {
        Write-Host "  " -NoNewline
        Write-Host ("{0,-$col1}" -f $_[0]) -NoNewline -ForegroundColor Cyan
        Write-Host $_[1] -ForegroundColor Gray
    }
    Write-Host ""
    Write-Host "  QUICK CONNECT" -ForegroundColor Yellow
    Write-Host ""
    Write-Host "  " -NoNewline
    Write-Host ("{0,-$col1}" -f "vps <name>") -NoNewline -ForegroundColor Cyan
    Write-Host "Connect directly by name" -ForegroundColor Gray
    Write-Host ""
}

#  First-run check 
$_cfg = Get-Config
if ($_cfg.setup_done -ne "true") {
    Invoke-Setup
}

#  Router 
switch ($args[0]) {
    "add"      { Add-VPS }
    "list"     { Show-Header "ALL SERVERS"; List-VPS }
    "connect"  { Connect-VPS }
    "delete"   { Delete-VPS }
    "rename"   { Rename-VPS }
    "edit"     { Edit-VPS }
    "info"     { Info-VPS }
    "backup"   { Backup-DB }
    "restore"  { Restore-DB }
    "export"   { Export-VPS }
    "import"   { Import-VPS }
    "settings" { Show-Settings }
    "setup"    { Invoke-Setup -Reinstall }
    default {
        if ($args.Count -eq 1 -and $args[0]) {
            Connect-ByName $args[0]
            return
        }
        Show-Help
    }
}
