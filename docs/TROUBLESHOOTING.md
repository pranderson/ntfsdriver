# Troubleshooting

Start with the log — it records every helper action and ntfs-3g's own messages:

```bash
tail -50 /var/log/ntfsdriver.log
```

## "macFUSE could not mount the disk"

On macOS 26 and later, macOS must be allowed to run macFUSE as a file system
extension:

**System Settings › General › Login Items & Extensions › Extensions ›
File System Extensions (ⓘ) › turn on macFUSE**

You can confirm the cause with:

```bash
log show --last 5m --predicate 'subsystem BEGINSWITH "io.macfuse"' | grep -i "not enabled"
```

### macFUSE does not appear under File System Extensions

macOS sometimes fails to discover macFUSE's extensions. Register them
explicitly, then quit and reopen System Settings:

```bash
/Library/Filesystems/macfuse.fs/Contents/Resources/macfuse.app/Contents/MacOS/macfuse install --force
pluginkit -mAv -p com.apple.fskit.fsmodule | grep -i fuse   # should list two entries
```

(`install.sh` already does this for you.)

### macFUSE switches do not stay on

On some systems (seen on macOS 27) the switches under *File System
Extensions* flip back off when clicked. macOS keeps the list of enabled FSKit
modules in a per-user file; you can add macFUSE to it yourself. This is the
same change the switch is supposed to make, and it is reversible:

```bash
F="$HOME/Library/Group Containers/group.com.apple.fskit.settings/enabledModules.plist"
cp -p "$F" "$F.backup"                                    # keep a backup
N=$(plutil -p "$F" | grep -c '=>')
plutil -insert $N       -string io.macfuse.app.fsmodule.macfuse-local "$F"
plutil -insert $((N+1)) -string io.macfuse.app.fsmodule.macfuse       "$F"
```

Then **log out and back in** (or restart) so macOS reloads the list. To undo,
restore the backup (`mv "$F.backup" "$F"`) and log out again.

## "Windows did not shut down completely"

Windows *Fast Startup* and hibernation leave NTFS in a state where writing from
another system can destroy data. ntfs-3g refuses to write, and so does NTFS
Driver.

Fix (on the Windows PC):

1. Shut down with **Shift + Shut Down**, or run `shutdown /s /t 0`.
2. To stop it from happening again: *Control Panel › Power Options › Choose
   what the power buttons do › uncheck "Turn on fast startup"*.

Then reconnect the disk.

### The Windows PC is no longer available

Typical with disks from a machine that lost power, was unplugged while in
use, or used Fast Startup — ntfs-3g reports *"unclean file system"* /
*"Metadata kept in Windows cache"*. Only Windows can finish the operations
recorded in the journal; if that PC is gone, they can never be finished.

Click **Repair…** in the error message (or run
`sudo scripts/reset-journal.sh diskNsM`). After you confirm, NTFS Driver:

1. saves an **exact, checksum-verified undo snapshot** of every area it may
   change (boot sectors, first MFT records, `$MFTMirr`, `$LogFile`) in
   `~/NTFSDriver-snapshots/`, with a `restore.sh`;
2. closes the journal with `ntfsfix` and flags the volume for a check the next
   time it is connected to Windows;
3. verifies the volume and enables writing.

What is discarded: the metadata operations Windows had in flight when it
stopped — usually whatever was being saved at that moment. File contents are
not modified. To undo: `sudo ~/NTFSDriver-snapshots/<volume-date>/restore.sh diskNsM`
(it refuses to write to a different volume).

## "The volume needs repair"

Connect the disk to Windows and run, in an administrator Command Prompt:

```
chkdsk X: /f
```

(replace `X:` with the drive letter). NTFS Driver intentionally does not
repair volumes: only Microsoft's `chkdsk` fully understands NTFS repair.

## "The disk is in use"

Close Finder windows, documents, media players or Terminal sessions that use
the disk. To find the culprit:

```bash
lsof +D "/Volumes/<name>" 2>/dev/null | head
```

## "Helper not authorized" / setup card keeps showing

Run the installer again — it is safe to repeat:

```bash
./scripts/install.sh
```

Your account must be an administrator.

## The drive does not appear in the menu

- Only **external** NTFS partitions are listed.
- Check that macOS recognizes it: `diskutil list external`.
- BitLocker-encrypted drives are not supported (macOS cannot read them).

## Copying is slower than on Windows

ntfs-3g runs in user space; expect lower throughput than a kernel driver,
especially with many small files. Large files copy at a good fraction of the
disk's speed.

## After a macOS or macFUSE update

Run `./scripts/install.sh` again. It refreshes the root-owned copy of
`libfuse` used by the engine.
