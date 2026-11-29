# Changelog

## 1.0.0 — 2026-11-28

First public release.

- Menu bar app (SwiftUI) listing external NTFS drives with state, free space
  and actions: enable writing, open, eject safely, mount read-only, unmount,
  verify, always mount read-only.
- Automatic read-write mounting when a drive is connected (optional).
- Privileged helper with strict input validation, per-device locking, mount
  confirmation and read-only fallback.
- Installer that builds ntfs-3g 2026.9.28 from verified sources into a
  root-owned prefix, with a statically linked engine.
- macFUSE FSKit backend on macOS 26+ (no kernel extension).
- English and Brazilian Portuguese; light and dark mode.
