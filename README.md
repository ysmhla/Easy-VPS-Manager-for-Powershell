# Easy VPS Manager for Powershell

**Created by Ram Yash**

A lightweight PowerShell-based SSH connection manager that lives entirely inside your terminal — no extra windows, no GUI apps, no dependencies beyond OpenSSH.

![PowerShell 5+](https://img.shields.io/badge/PowerShell-5%2B-blue)
![Platform](https://img.shields.io/badge/platform-Windows-lightgrey)
![License](https://img.shields.io/badge/license-MIT-green)

---

## Features

- **First-run setup wizard** — configures defaults on first launch
- **Multiple auth types** — SSH key, password, or no-auth (agent forwarding)
- **Custom port** per server — not locked to port 22
- **Quick connect** — `vps myserver` connects instantly by name
- **Full CRUD** — add, list, connect, delete, rename, edit, info
- **Backup & restore** — timestamped backups with auto-backup before restore
- **Export / import** — share or migrate your server list between machines
- **Settings menu** — change defaults without re-running setup
- **Backward compatible** — reads old 4-field DB format automatically
- **No external dependencies** — pure PowerShell + system SSH

---

## Installation

### One-liner (recommended)

```powershell
# Clone or download the repo, then:
cd C:\path\to\vps-manager
.\install.ps1
```

Restart your terminal (or `. $PROFILE`) and you're done.

### Manual

1. Copy `vps.ps1` somewhere permanent (e.g. `$HOME\vps-manager\vps.ps1`)
2. Add this line to your PowerShell profile (`notepad $PROFILE`):

```powershell
function vps { & "$HOME\vps-manager\vps.ps1" @args }
```

3. Restart your terminal.

### Uninstall

```powershell
.\install.ps1 -Uninstall
```

---

## Usage

```
vps                  Show help
vps add              Add a new VPS entry
vps list             List all saved entries
vps connect          Interactive connect menu
vps delete           Remove an entry
vps rename           Rename an entry
vps edit             Edit all fields of an entry
vps info             Show full details for an entry

vps backup           Backup the database
vps restore          Restore from a backup
vps export           Export entries to a file
vps import           Import entries from a file

vps settings         View / change default settings
vps setup            Re-run the setup wizard

vps <name>           Quick connect by name
```

### Examples

```powershell
# Add a server with an SSH key
vps add
# > Name: prod-web
# > IP: 192.168.1.10
# > User: ubuntu
# > Port: 22
# > Auth: [1] SSH Key

# Quick connect
vps prod-web

# Add a password-auth server on a custom port
vps add
# > Auth: [2] Password
# > Port: 2222

# Back up everything
vps backup

# Export for use on another machine
vps export
```

---

## Data storage

| File | Purpose |
|------|---------|
| `~\vps-manager\vps_db.txt` | Server entries database |
| `~\vps-manager\config.txt` | User settings / defaults |
| `~\vps-manager\backups\`   | Timestamped backups |

### Database format

```
name|ip|user|port|auth|key
```

- `auth` is one of: `key`, `password`, `none`
- `key` is the path to the private key file (empty for non-key auth)

Old 4-field entries (`name|ip|user|key`) are read transparently and upgraded when edited.

---

## Requirements

- Windows with **PowerShell 5.0+** (built-in since Windows 10)
- **OpenSSH client** — install via *Settings > Apps > Optional Features > OpenSSH Client*

---

## License

MIT — do whatever you want with it.
