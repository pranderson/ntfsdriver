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
| ntfs-3g engine | `/opt/ntfsdriver` | **you** (started by the helper) | built from Tuxera's sources + [one small patch](../patches) |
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
   - gives **your user** access to that one partition's device node (it is
     handed back to `root:operator` on unmount);
   - starts `ntfs-3g` **as you** (`launchctl asuser` + `sudo -u`) with safe
     options (`windows_names`, `user_xattr`, `noatime`, `nodev`, `nosuid`)
     and the FSKit backend on macOS 26+;
   - **confirms the mount really appeared** (FSKit mounts complete
     asynchronously). If it did not, nothing was written, so it stops the
     waiting process;
   - on any failure, **remounts the disk read-only** so you keep access.
4. If Windows left the volume hibernated or unclean, ntfs-3g refuses to write
   and falls back to read-only. The helper detects this, gives the volume
   back to the built-in read-only driver and returns exit code 14/15; the
   app explains how to fix it.

### Why ntfs-3g runs as you, not as root

macFUSE's FSKit extensions are registered **per user**. A root process
cannot use the FSKit backend at all ("file system extension not found").
Running the engine unprivileged is also safer: the code that parses
on-disk structures of an external, possibly untrusted disk never runs with
root privileges.

ntfs-3g normally refuses to run unprivileged on block devices because, on
Linux, it switches to `fuseblk` mode. macOS has no `fuseblk`, so
[`patches/0001-macos-no-fuseblk.patch`](../patches/0001-macos-no-fuseblk.patch)
disables that switch on macOS only (7 lines).

## Unmount and eject flow

1. `sync`, then `umount` of the ntfs-3g mount (refused if files are open —
   nothing is ever force-unmounted).
2. The helper **waits (up to 60 s) for the ntfs-3g process to exit**: that is
   when every pending write has been flushed. It never kills ntfs-3g after a
   successful mount.
3. Only then does the app call `diskutil eject` and show "safe to unplug".

## Journal repair (opt-in)

When ntfs-3g refuses to write because Windows left the journal open (exit
14/15), the app offers **Repair…**. Only after the user confirms a dialog
that explains what is discarded, the helper runs
`/opt/ntfsdriver/libexec/reset-journal.sh` (root-owned), which:

1. re-validates the partition (external, NTFS signature);
2. saves an exact, checksum-verified snapshot of every area `ntfsfix` may
   modify — boot sectors, the first 16 MFT records, `$MFTMirr`, `$LogFile` —
   plus a `restore.sh` that checks size and NTFS serial before writing back;
3. runs `ntfsfix` (empties the journal, flags the volume for a Windows
   check) and verifies the result read-only.

On a test volume, the SHA-256 of the whole partition after *repair + restore*
is identical to the original — every byte `ntfsfix` touches is covered by the
snapshot.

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
- **Unprivileged engine.** ntfs-3g runs as the logged-in user. The helper
  only grants that user access to the one validated external partition
  while it is mounted.
- **No user-writable libraries.** ntfs-3g is linked statically against
  libntfs-3g and refers to a root-owned copy of `libfuse` in
  `/opt/ntfsdriver/lib`. `/usr/local/lib` and `/opt/homebrew` can be
  writable by the user, so the build fails if the engine links against them.
- **NTFS signature check.** Partitions are accepted only if their boot
  sector carries the `NTFS    ` OEM ID — partition labels and GPT types are
  not trusted (exFAT uses the same GPT type).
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
