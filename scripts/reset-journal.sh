#!/bin/bash
#
# reset-journal.sh — make an NTFS volume writable again when the Windows
# machine that left its journal open is gone (power loss, disk unplugged
# while in use, Fast Startup on a PC you no longer have).
#
# ntfs-3g refuses to write to such volumes ("Metadata kept in Windows cache"
# or "unclean file system") because only Windows can replay the operations
# that were in flight. If that Windows is gone, they can never be replayed.
# This script closes the journal so the volume can be written again.
#
# What it does — and nothing else:
#   1. validates that <diskNsM> is an external NTFS partition;
#   2. asks you to confirm;
#   3. saves an exact, checksum-verified UNDO SNAPSHOT of every area ntfsfix
#      may modify (boot sectors, the first 16 MFT records, $MFTMirr and the
#      $LogFile journal) plus a restore.sh, in ~/NTFSDriver-snapshots/;
#   4. runs ntfsfix, which empties the journal and flags the volume to be
#      checked by Windows. It does NOT touch the contents of your files;
#   5. checks the volume again (read-only).
#
# Only the metadata operations Windows had in flight when it stopped are
# discarded — typically whatever was being saved at that moment.
#
# Usage:  sudo scripts/reset-journal.sh diskNsM
#         (find the identifier with: diskutil list external)

set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
export LC_ALL=C

readonly NTFSINFO=/opt/ntfsdriver/bin/ntfsinfo
readonly NTFSFIX=/opt/ntfsdriver/bin/ntfsfix

bold=$'\033[1m'; dim=$'\033[2m'; green=$'\033[1;32m'; red=$'\033[1;31m'; reset=$'\033[0m'
die()  { printf '%serror:%s %s\n' "$red" "$reset" "$*" >&2; exit 1; }
step() { printf '\n%s==>%s %s%s%s\n' "$green" "$reset" "$bold" "$*" "$reset"; }

ASSUME_YES=false
DEV=""
for arg in "$@"; do
  case $arg in
    --yes) ASSUME_YES=true ;;
    -h|--help) sed -n '2,27p' "$0"; exit 0 ;;
    *) DEV=$arg ;;
  esac
done

[[ $DEV =~ ^disk[0-9]{1,3}s[0-9]{1,3}$ ]] || die "usage: sudo $0 diskNsM   (see: diskutil list external)"
[[ -x $NTFSFIX && -x $NTFSINFO ]] || die "the ntfs-3g engine is not installed — run scripts/install.sh first"
[[ -b /dev/$DEV ]] || die "no such device: /dev/$DEV"
[[ -r /dev/r$DEV && -w /dev/r$DEV ]] || die "no access to /dev/$DEV — run with sudo"

# ---------------------------------------------------------------------------
step "Checking /dev/$DEV"

INFO=$(diskutil info -plist "/dev/$DEV") || die "cannot read device info"
key() { plutil -extract "$1" raw -o - - <<<"$INFO" 2>/dev/null || true; }
[[ $(key WholeDisk) == false ]] || die "pass a partition, not a whole disk"
[[ $(key Internal) == false ]] || die "refusing internal disks"
OEM=$(dd if="/dev/r$DEV" bs=4096 count=1 2>/dev/null | dd bs=1 skip=3 count=8 2>/dev/null)
[[ $OEM == "NTFS    " ]] || die "/dev/$DEV is not an NTFS partition"

VOLNAME=$(key VolumeName)
# IOKitSize is the size of the partition itself. TotalSize is not usable:
# it reports the (smaller) file system size while the volume is mounted.
SIZE=$(key IOKitSize)
[[ $SIZE =~ ^[0-9]+$ ]] || die "cannot determine partition size"

pgrep -f "ntfs-3g /dev/$DEV( |$)" >/dev/null && die "the volume is mounted read-write by ntfs-3g — eject it in NTFS Driver first"

cat <<EOF

  Volume:   ${bold}${VOLNAME:-untitled}${reset}  (/dev/$DEV, $((SIZE / 1000000000)) GB)

  This will close the NTFS journal that a Windows machine left open.
  Metadata operations Windows had in flight when it stopped are discarded.
  Your files' contents are not modified. An exact undo snapshot is saved first.

EOF
if [[ $ASSUME_YES == false ]]; then
  printf '  Type %sYES%s to continue: ' "$bold" "$reset"
  read -r answer </dev/tty
  [[ $answer == YES ]] || die "cancelled — nothing was changed"
fi

if mount | grep -q "^/dev/$DEV on "; then
  diskutil unmount "/dev/$DEV" >/dev/null || die "could not unmount /dev/$DEV — close any open files and retry"
  echo "  unmounted the read-only mount"
fi

# ---------------------------------------------------------------------------
step "Reading the volume layout"

LAYOUT=$("$NTFSINFO" -m "/dev/$DEV" 2>/dev/null) || die "ntfsinfo could not read the volume"
field() { awk -F': ' -v k="$1" '$0 ~ k {gsub(/[ \t]/, "", $2); print $2; exit}' <<<"$LAYOUT"; }
CS=$(field "Cluster Size")
RECSIZE=$(field "MFT Record Size")
MFT_LCN=$(field "LCN of Data Attribute for FILE_MFT")
MIRR_RECS=$(field "FILE_MFTMirr Size")
MIRR_LCN=$(field "LCN of Data Attribute for File_MFTMirr")
for v in CS RECSIZE MFT_LCN MIRR_RECS MIRR_LCN; do
  [[ ${!v} =~ ^[0-9]+$ ]] || die "could not parse $v from ntfsinfo"
done

# $LogFile is MFT record 2; its data runs are "VCN LCN Length" in hex.
RUNS=$("$NTFSINFO" -i 2 -v "/dev/$DEV" 2>/dev/null \
  | awk '/Runlist:/ {f=1; next} f && /^\t\t\t/ {print $2, $3; next} f {exit}')
[[ -n $RUNS ]] || die "could not read the location of the journal"

# Pieces to snapshot: name offset length (bytes).
PIECES=()
add() { PIECES+=("$1 $2 $3"); }
add boot 0 8192
add altboot $((SIZE - 4096)) 4096
add mft $((MFT_LCN * CS)) $((16 * RECSIZE))
add mftmirr $((MIRR_LCN * CS)) $((MIRR_RECS * RECSIZE))
n=0
while read -r lcn len; do
  [[ $lcn =~ ^0x[0-9a-fA-F]+$ && $len =~ ^0x[0-9a-fA-F]+$ ]] || die "unexpected journal run: $lcn $len"
  add "logfile$n" $((lcn * CS)) $((len * CS))
  n=$((n + 1))
done <<<"$RUNS"

# Raw devices need sector-aligned I/O: use 4 KiB blocks when everything is
# aligned to 4 KiB (512e and 4Kn disks), 512 bytes otherwise.
BLK=4096
for p in "${PIECES[@]}"; do
  read -r _ off len <<<"$p"
  if (( off % 4096 || len % 4096 )); then BLK=512; fi
done
TOTAL=0
for p in "${PIECES[@]}"; do read -r _ _ len <<<"$p"; TOTAL=$((TOTAL + len)); done
echo "  cluster size $CS, $n journal run(s), snapshot $((TOTAL / 1048576)) MiB"

# ---------------------------------------------------------------------------
step "Saving the undo snapshot"

USER_HOME=$HOME
if [[ -n ${SUDO_USER:-} ]]; then
  USER_HOME=$(dscl . -read "/Users/$SUDO_USER" NFSHomeDirectory | awk '{print $2}')
fi
SNAP="$USER_HOME/NTFSDriver-snapshots/${VOLNAME:-volume}-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$SNAP"
SERIAL=$(dd if="/dev/r$DEV" bs=4096 count=1 2>/dev/null | dd bs=1 skip=72 count=8 2>/dev/null | xxd -p)

{
  echo "# NTFS Driver undo snapshot"
  echo "volume=${VOLNAME}"
  echo "device_at_snapshot=$DEV"
  echo "size=$SIZE"
  echo "serial=$SERIAL"
  echo "block=$BLK"
  echo "# piece name offset length sha256"
} >"$SNAP/manifest.txt"

for p in "${PIECES[@]}"; do
  read -r name off len <<<"$p"
  dd if="/dev/r$DEV" of="$SNAP/$name.bin" bs="$BLK" skip=$((off / BLK)) count=$((len / BLK)) 2>/dev/null \
    || die "failed to read $name"
  sum=$(shasum -a 256 "$SNAP/$name.bin" | awk '{print $1}')
  # Read it again and compare, to be sure the snapshot is exact.
  again=$(dd if="/dev/r$DEV" bs="$BLK" skip=$((off / BLK)) count=$((len / BLK)) 2>/dev/null | shasum -a 256 | awk '{print $1}')
  [[ $sum == "$again" ]] || die "snapshot of $name is not stable — aborting, nothing was changed"
  echo "piece $name $off $len $sum" >>"$SNAP/manifest.txt"
  printf '  ✓ %-9s %10d bytes\n' "$name" "$len"
done

cat >"$SNAP/restore.sh" <<'RESTORE'
#!/bin/bash
# Restores the exact bytes saved in this snapshot (undoes reset-journal.sh).
# Usage: sudo ./restore.sh diskNsM   (the identifier may differ from before)
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin LC_ALL=C
cd "$(dirname "$0")"
DEV=${1:?usage: sudo ./restore.sh diskNsM}
[[ $DEV =~ ^disk[0-9]+s[0-9]+$ ]] || { echo "invalid device"; exit 1; }
get() { sed -n "s/^$1=//p" manifest.txt; }
SIZE=$(get size); SERIAL=$(get serial); BLK=$(get block)
now_size=$(diskutil info -plist "/dev/$DEV" | plutil -extract IOKitSize raw -o - -) || { echo "cannot read /dev/$DEV"; exit 1; }
now_serial=$(dd if="/dev/r$DEV" bs=4096 count=1 2>/dev/null | dd bs=1 skip=72 count=8 2>/dev/null | xxd -p) || { echo "cannot read /dev/$DEV — run with sudo"; exit 1; }
[[ $now_size == "$SIZE" && $now_serial == "$SERIAL" ]] || { echo "this is not the same volume — refusing"; exit 1; }
grep "^piece " manifest.txt | while read -r _ name off len sum; do
  [[ $(shasum -a 256 "$name.bin" | awk '{print $1}') == "$sum" ]] || { echo "snapshot file $name.bin is damaged"; exit 1; }
done
diskutil unmount "/dev/$DEV" >/dev/null 2>&1 || true
grep "^piece " manifest.txt | while read -r _ name off len sum; do
  dd if="$name.bin" of="/dev/r$DEV" bs="$BLK" seek=$((off / BLK)) conv=notrunc 2>/dev/null
  echo "restored $name"
done
sync
echo "Done. The volume is back to the state it had before reset-journal.sh."
RESTORE
chmod 755 "$SNAP/restore.sh"
if [[ -n ${SUDO_UID:-} ]]; then chown -R "$SUDO_UID:${SUDO_GID:-20}" "$USER_HOME/NTFSDriver-snapshots"; fi
echo "  saved in $SNAP"

# ---------------------------------------------------------------------------
step "Closing the journal (ntfsfix)"
"$NTFSFIX" "/dev/$DEV" || die "ntfsfix failed — restore with: sudo '$SNAP/restore.sh' $DEV"

step "Checking the volume (read-only)"
"$NTFSFIX" --no-action "/dev/$DEV" || die "the check reported problems — restore with: sudo '$SNAP/restore.sh' $DEV"

cat <<EOF

  ${green}✓ Done.${reset} The journal is closed and the volume can be written again.
  Mount it with "Enable Writing" in NTFS Driver.

  ${dim}Undo snapshot: $SNAP
  To undo:        sudo '$SNAP/restore.sh' $DEV${reset}

EOF
