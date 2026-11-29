<div align="center">

<img src="docs/images/icon.png" width="128" alt="NTFS Driver icon">

# NTFS Driver

**Read _and write_ Windows (NTFS) drives on your Mac — free and open source.**

A beautiful menu bar app that makes NTFS drives writable the moment you plug them in,
powered by the battle-tested [ntfs-3g](https://github.com/tuxera/ntfs-3g) engine and [macFUSE](https://macfuse.github.io).

[![License: MIT](https://img.shields.io/badge/License-MIT-6E56F8.svg)](LICENSE)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-2D9CF6.svg)
![Apple Silicon & Intel](https://img.shields.io/badge/Apple%20Silicon%20%26%20Intel-supported-34C759.svg)
![No kernel extension](https://img.shields.io/badge/kernel%20extension-not%20required-FF9F0A.svg)

[**Português (Brasil)**](README.pt-BR.md) · [How it works](docs/HOW-IT-WORKS.md) · [Troubleshooting](docs/TROUBLESHOOTING.md)

<br>

<img src="docs/images/screenshot-light.png" width="380" alt="NTFS Driver menu — light"> &nbsp;
<img src="docs/images/screenshot-dark-ptbr.png" width="380" alt="NTFS Driver menu — dark, Portuguese">

</div>

---

> [!WARNING]
> **Use at your own risk.** This software is provided **"as is", without warranty of any kind** (see [LICENSE](LICENSE)).
> The authors are not liable for any data loss or damage. **Always keep a backup of important files** before writing to any disk.

## Why

macOS can only **read** NTFS drives. Commercial drivers fix that, but cost money every major macOS release.
**NTFS Driver** gives you the same everyday experience for free:

- 🔌 **Plug in and write** — NTFS drives are remounted read-write automatically (can be turned off).
- 🎛️ **Menu bar control** — see every NTFS drive, its state and free space at a glance.
- ⏏️ **Safe eject** — waits until every pending write reaches the disk before letting you unplug.
- 🔒 **Per-drive read-only** — mark drives you never want to modify.
- 🩺 **Verify** — read-only NTFS consistency check (`ntfsfix --no-action`).
- 🏷️ **Finder-friendly** — extended attributes, tags and resource forks work (`user_xattr`); names Windows can't handle are blocked.
- 🛡️ **Protects your data** — refuses to write to disks Windows left hibernated (Fast Startup), which is the #1 cause of NTFS corruption.
- 🔧 **Repair orphaned journals** — disk from a Windows PC you no longer have? Close the journal it left open, with an exact undo snapshot first.
- 🚫 **No kernel extension** — uses macFUSE's FSKit backend on macOS 26+, no need to lower your Mac's security.
- 🌍 **English and Português (Brasil)**, light and dark mode.

## Install

You need [Homebrew](https://brew.sh) and the Xcode Command Line Tools (`xcode-select --install`). Xcode itself is **not** required.

```bash
git clone https://github.com/pranderson/ntfsdriver.git
cd ntfsdriver
./scripts/install.sh
```

The installer explains each step and asks for your administrator password once. It:

1. installs **macFUSE** with Homebrew (if missing);
2. downloads the official **ntfs-3g** source, **verifies its SHA-256**, and builds it locally;
3. installs the engine and a small privileged helper, both **owned by root**;
4. builds and installs **NTFS Driver.app** into `/Applications`.

### Last step on macOS 26 and later — enable macFUSE

Open **System Settings › General › Login Items & Extensions**, scroll to **Extensions**, choose
**File System Extensions** (ⓘ) and turn on **macFUSE**. Without this, macOS blocks the mount.

## Use

Click the drive icon in the menu bar.

| Button | What it does |
| --- | --- |
| **Enable Writing** | Remounts the drive with read & write access. |
| **Open** | Opens the drive in Finder. |
| ⏏ **Eject** | Flushes all data, then ejects. Wait for "safe to unplug". |
| ⋯ **More** | Mount read-only · Unmount · Verify volume · Always mount read-only |
| 🔧 **Repair…** | Shown when Windows left the disk's journal open and that PC is gone — closes it after saving an undo snapshot. |

Settings (gear icon): automatic write mode, open at login, component status, logs.

### Golden rules for NTFS drives

1. **Always eject** before unplugging.
2. **Shut Windows down completely** (Shift + Shut Down) or disable *Fast Startup*. Otherwise the drive is left in a hibernated state and NTFS Driver will keep it read-only to protect it.
3. **Keep backups.** No driver can protect you from a failing disk or a yanked cable.

## How it works

```mermaid
flowchart LR
    A[Menu bar app<br/>SwiftUI] -- "sudo -n (no prompt)" --> B[Privileged helper<br/>root-owned, validates input]
    B -- mount / unmount / verify --> C[ntfs-3g<br/>built from source]
    C <--> D[macFUSE<br/>FSKit or kext backend]
    D <--> E[(External<br/>NTFS drive)]
```

- The **app** never runs as root. It watches disks with Disk Arbitration and calls the helper through `sudo -n`.
- The **helper** accepts only `mount | unmount | verify <diskNsM>`, refuses internal disks, whole disks and anything that is not NTFS, and is authorized by a single, `visudo`-validated rule in `/etc/sudoers.d/ntfsdriver`.
- **ntfs-3g runs as you**, never as root (required by FSKit, and safer): the helper only grants your user access to the one validated external partition while it is mounted.

Details and the full security model: [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md).

## Uninstall

```bash
./scripts/uninstall.sh            # app, engine, helper and sudo rule
brew uninstall --cask macfuse     # optional
```

## FAQ

<details>
<summary><b>Is this as good as Paragon / Tuxera?</b></summary>

For everyday copying, editing and deleting files: it does the same job. Commercial drivers are faster (kernel-level) and come with support. NTFS Driver relies on ntfs-3g, which has been the standard open-source NTFS driver on Linux for more than 15 years.
</details>

<details>
<summary><b>Will it format or erase my drive?</b></summary>

No. NTFS Driver never formats, repairs or rewrites a volume. It only mounts it with write access.
</details>

<details>
<summary><b>Why does a drive stay read-only?</b></summary>

Usually because Windows hibernated it (Fast Startup) or did not unmount it cleanly. Shut Windows down completely, or run `chkdsk /f` on the drive in Windows. See [Troubleshooting](docs/TROUBLESHOOTING.md).
</details>

<details>
<summary><b>Does it work on Intel Macs and older macOS?</b></summary>

Yes, macOS 14 Sonoma or later on Apple Silicon or Intel. Before macOS 26, macFUSE uses its kernel extension, which on Apple Silicon requires allowing kernel extensions from identified developers in Recovery.
</details>

<details>
<summary><b>Where are the logs?</b></summary>

`/var/log/ntfsdriver.log` (also via Settings › Log).
</details>

## Building from source

```bash
./scripts/build-app.sh          # → build/NTFS Driver.app  (Command Line Tools only)
```

```
App/                 SwiftUI menu bar app (Swift Package)
  Sources/NTFSDriver/  Model · Services · Views · Support
  Resources/           Info.plist, icon, translations
helper/              ntfsdriver-helper — the only code that runs as root
scripts/             install, uninstall, build-app, build-ntfs3g, make-icon
docs/                documentation and images
```

Contributions are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md). Security issues: [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE) © 2026 pranderson — provided **as is, without warranty**.

ntfs-3g (GPL) and macFUSE (own license) are third-party projects, installed separately and not distributed here — see [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
This project is not affiliated with Microsoft, Paragon Software, Tuxera or macFUSE.
