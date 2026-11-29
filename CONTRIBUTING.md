# Contributing

Thanks for helping! A few guidelines keep this project safe for everyone's data.

## Ground rules

- **Data safety first.** Any change to the mount/unmount/eject flow must keep
  the guarantee that ntfs-3g is never killed after a successful mount and that
  eject happens only after ntfs-3g has exited.
- **The helper stays small.** `helper/ntfsdriver-helper` runs as root. Keep it
  readable, validate every input, and never pass caller data to a shell.
- **No bundled third-party binaries.** ntfs-3g (GPL) and macFUSE are installed
  by the user; this repository stays MIT-only.

## Development

```bash
./scripts/build-app.sh                          # build the app
"build/NTFS Driver.app/Contents/MacOS/NTFSDriver" --screenshot shot.png [--dark] [--settings]
bash -n scripts/*.sh helper/ntfsdriver-helper   # syntax check (macOS ships bash 3.2)
```

Notes:

- The project builds with the Command Line Tools alone. Recent SDKs implement
  SwiftUI's `@State` as a macro that ships only with Xcode, so local view state
  uses `@StateObject` + `ViewState` instead.
- Test risky changes on a disk image, never on a disk with real data:

  ```bash
  mkfile -n 256m /tmp/test.img
  DEV=$(hdiutil attach -nomount /tmp/test.img | awk 'NR==1{print $1}')
  diskutil partitionDisk "$DEV" GPT MS-DOS TEST 100%
  sudo /opt/ntfsdriver/sbin/mkntfs -f -L Test "${DEV}s1"
  ```

## Translations

Add `App/Resources/<lang>.lproj/Localizable.strings` (keys are the English
strings) and list the language in `App/Resources/Info.plist`.

## Pull requests

Describe what you changed and how you tested it (macOS version, Apple Silicon
or Intel, macFUSE backend).
