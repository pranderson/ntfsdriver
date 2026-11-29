# Changelog

## 1.0.0 — 2026-11-29

First public release.

### App
- Menu bar app (SwiftUI) listing external NTFS drives with state, free space
  and actions: enable writing, open, eject safely, mount read-only, unmount,
  verify, always mount read-only.
- Optional automatic read-write mounting when a drive is connected.
- **Journal repair**: when Windows left a disk's journal open (power loss,
  unplugged while in use, Fast Startup) and that PC is gone, *Repair…* closes
  it after saving an exact, checksum-verified undo snapshot.
- Clear explanations for every failure (hibernated volume, disk in use,
  macFUSE extension disabled…).
- Diagnostic log at `~/Library/Logs/NTFSDriver.log`.
- English and Brazilian Portuguese; light and dark mode.

### Engine and helper
- ntfs-3g 2026.9.28 built from checksum-verified sources into a root-owned
  prefix, statically linked, with two small patches:
  `0001` (no Linux-only fuseblk mode on macOS) and
  `0002` (`ntfsfix --no-action` never mounts read-write).
- macFUSE FSKit backend on macOS 26+ — no kernel extension.
- ntfs-3g runs as the logged-in user; the root helper only validates the
  partition (external, NTFS boot-sector signature) and grants access to it.
- Safe unmount waits for ntfs-3g to flush every pending write; eject always
  goes through it.
- Volumes left hibernated/unclean by Windows are never written; read-only
  access is restored automatically.
- Verify runs with kernel-enforced read-only access to the device.
- Extended attributes (Finder tags, quarantine, resource forks) supported.

### Tooling
- `scripts/install.sh`, `uninstall.sh`, `build-app.sh`, `build-ntfs3g.sh`,
  `reset-journal.sh` (with `restore.sh` undo).
- Builds with the Xcode Command Line Tools only.
