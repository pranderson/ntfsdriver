# How NTFS Driver works

NTFS Driver is deliberately small. It does not implement NTFS itself: writing
NTFS correctly is hard, and a home-grown implementation would put your data at
risk. Instead it orchestrates two mature projects and adds a safe, pleasant
user experience on top.

```
┌──────────────────────────┐   sudo -n   ┌─────────────────────────────┐
│ NTFS Driver.app (user)   │ ──────────▶ │ ntfsdriver-helper (root)    │
│ SwiftUI · DiskArbitration│             │ validates every argument    │
└──────────────────────────┘             └──────────────┬──────────────┘
                                                        │ exec
                                          ┌─────────────▼──────────────┐
                                          │ /opt/ntfsdriver/bin/ntfs-3g │
                                          └─────────────┬──────────────┘
                                                        │ libfuse
                                          ┌─────────────▼──────────────┐
                                          │ macFUSE (FSKit or kext)     │
                                          └─────────────┬──────────────┘
                                                        ▼
                                                 External NTFS disk
```

## Components

| Component | Location | Runs as | Source |
| --- | --- | --- | --- |
| Menu bar app | `/Applications/NTFS Driver.app` | you | this repo (`App/`) |
| Privileged helper | `/Library/PrivilegedHelperTools/com.pranderson.ntfsdriver.helper` | root, via sudo | this repo (`helper/`) |
| sudo rule | `/etc/sudoers.d/ntfsdriver` | — | written by `install.sh` |
| ntfs-3g engine | `/opt/ntfsdriver` | root | built from Tuxera's sources |
| macFUSE | `/Library/Filesystems/macfuse.fs` | system | Homebrew cask |
| Log | `/var/log/ntfsdriver.log` | — | helper |

## Mount flow

1. You connect a disk. macOS mounts it **read-only** with its built-in driver.
2. The app sees the new partition through **Disk Arbitration**. If it is an
   external NTFS partition, automatic mode is on, and the volume is not marked
   "always read-only", it calls `sudo -n helper mount diskNsM`.
3. The helper:
   - checks the identifier matches `^disk[0-9]+s[0-9]+$`;
   - asks `diskutil` for the device's facts and refuses **internal disks,
     whole disks, and non-NTFS partitions**;
   - checks that the engine and macFUSE exist and that the engine is **owned
     by root and not writable by anyone else**;
   - takes a per-device lock;
   - unmounts the read-only system mount;
   - runs `ntfs-3g` with safe options (`windows_names`, `noatime`, your
     uid/gid, `nodev`, `nosuid`) and the FSKit backend on macOS 26+;
   - **confirms the mount really appeared** (FSKit mounts complete
     asynchronously). If it did not, nothing was written, so it stops the
     waiting process;
   - on any failure, **remounts the disk read-only** so you keep access.
4. If Windows left the volume hibernated or unclean, ntfs-3g refuses to mount
   it read-write (exit codes 14/15). The app explains how to fix it.

## Unmount and eject flow

1. `sync`, then `umount` of the ntfs-3g mount.
2. The helper **waits (up to 60 s) for the ntfs-3g process to exit**: that is
   when every pending write has been flushed. It never kills ntfs-3g after a
   successful mount.
3. Only then does the app call `diskutil eject` and show "safe to unplug".

## Security model

The only code that runs with elevated privileges is a ~300-line Bash script
that you can read in full: [`helper/ntfsdriver-helper`](../helper/ntfsdriver-helper).

- **No shell evaluation of input.** Arguments are matched against strict
  patterns and passed as discrete argv entries.
- **Least privilege.** The app itself never runs as root. The sudo rule allows
  exactly one executable, for members of the `admin` group, and is validated
  with `visudo -c` before installation.
- **Root-owned chain.** The helper, the engine directory and the engine
  binary must be owned by root and not group/world-writable, or the helper
  refuses to run (exit 66).
- **No user-writable libraries.** ntfs-3g is linked statically against
  libntfs-3g and refers to a root-owned copy of `libfuse` in
  `/opt/ntfsdriver/lib`. `/usr/local/lib` and `/opt/homebrew` can be
  writable by the user, so the build fails if the engine links against them.
- **Verified sources.** The ntfs-3g tarball is pinned by SHA-256.
- **External disks only.** Internal disks are always refused.

### What the sudo rule means

Any process running as an administrator account can ask the helper to mount,
unmount or verify an external NTFS partition without a password. It cannot
do anything else. If that trade-off is not acceptable for you, remove
`/etc/sudoers.d/ntfsdriver` — the app will then show the setup card, and you
can still mount from Terminal with `sudo` manually.

## Why not a kernel extension or a custom NTFS implementation?

- Kernel extensions are deprecated, require lowering security on Apple
  Silicon, and a bug can panic the whole Mac.
- A new NTFS implementation would need years of testing to be trustworthy.
  ntfs-3g already has them.
- macFUSE 5 can run file systems through Apple's **FSKit** in user space, so
  on macOS 26+ nothing runs in the kernel.

## Choosing the macFUSE backend

The helper uses the FSKit backend on macOS 26+ and the kernel extension
before that. To force one, create a root-owned
`/Library/Application Support/NTFSDriver/helper.conf` with:

```
backend=kext
```

or `backend=fskit`.
