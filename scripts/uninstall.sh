#!/bin/bash
#
# Removes NTFS Driver: the app, the ntfs-3g engine, the helper and its sudo
# rule. macFUSE is left installed because other software may use it
# (remove it with: brew uninstall --cask macfuse).
#
# Any disk currently mounted read-write is unmounted safely first.

set -euo pipefail

readonly HELPER="/Library/PrivilegedHelperTools/com.pranderson.ntfsdriver.helper"

echo "Uninstalling NTFS Driver…"
sudo -v

# Unmount read-write NTFS volumes cleanly (waits for pending writes).
if [[ -x $HELPER ]]; then
  while read -r dev; do
    [[ -n $dev ]] || continue
    echo "  unmounting $dev"
    sudo "$HELPER" unmount "$dev" || { echo "Could not unmount $dev — close open files and retry." >&2; exit 1; }
  done < <(pgrep -lf '^/opt/ntfsdriver/bin/ntfs-3g /dev/disk' | sed -nE 's|.* /dev/(disk[0-9]+s[0-9]+) .*|\1|p' | sort -u)
fi

pkill -x NTFSDriver 2>/dev/null || true
rm -rf "/Applications/NTFS Driver.app"
sudo rm -f /etc/sudoers.d/ntfsdriver "$HELPER"
sudo rm -rf /opt/ntfsdriver "/Library/Application Support/NTFSDriver"
sudo rm -f /var/log/ntfsdriver.log
defaults delete com.pranderson.ntfsdriver 2>/dev/null || true

echo "Done. macFUSE was kept; remove it with: brew uninstall --cask macfuse"
