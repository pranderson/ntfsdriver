#!/bin/bash
#
# NTFS Driver installer.
#
#   ./scripts/install.sh                    install everything (components + app)
#   ./scripts/install.sh --components-only  macFUSE, ntfs-3g engine and helper only
#
# What it does, in order:
#   1. installs macFUSE with Homebrew (if missing)
#   2. installs the build tools it needs (only the missing ones)
#   3. builds ntfs-3g from the official sources (checksum verified)
#   4. installs the engine into /opt/ntfsdriver and the helper into
#      /Library/PrivilegedHelperTools, both owned by root
#   5. authorizes the helper in /etc/sudoers.d/ntfsdriver (validated by visudo)
#   6. builds and installs "NTFS Driver.app" into /Applications
#
# It never touches the contents of your disks.

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
COMPONENTS_ONLY=false
for arg in "$@"; do
  case $arg in
    --components-only) COMPONENTS_ONLY=true ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) echo "unknown option: $arg" >&2; exit 64 ;;
  esac
done

readonly PREFIX="/opt/ntfsdriver"
readonly HELPER_DEST="/Library/PrivilegedHelperTools/com.pranderson.ntfsdriver.helper"
readonly SUDOERS_DEST="/etc/sudoers.d/ntfsdriver"
readonly LOG="/var/log/ntfsdriver.log"
readonly APP_DEST="/Applications/NTFS Driver.app"
readonly SYSTEM_LIBFUSE="/usr/local/lib/libfuse.2.dylib"

bold=$'\033[1m'; dim=$'\033[2m'; blue=$'\033[1;34m'; green=$'\033[1;32m'; yellow=$'\033[1;33m'; red=$'\033[1;31m'; reset=$'\033[0m'
step() { printf '\n%s==>%s %s%s%s\n' "$blue" "$reset" "$bold" "$*" "$reset"; }
ok()   { printf '  %s✓%s %s\n' "$green" "$reset" "$*"; }
warn() { printf '  %s!%s %s\n' "$yellow" "$reset" "$*"; }
fail() { printf '\n%s✗ %s%s\n' "$red" "$*" "$reset" >&2; exit 1; }

cat <<EOF

  ${bold}NTFS Driver${reset} — read & write NTFS drives on macOS
  ${dim}Free software, provided "as is" without warranty. Keep backups.${reset}

EOF

# ---------------------------------------------------------------------------
step "Checking your system"
[[ $(uname -s) == Darwin ]] || fail "This installer only runs on macOS."
MACOS_MAJOR=$(sw_vers -productVersion | cut -d. -f1)
(( MACOS_MAJOR >= 14 )) || fail "macOS 14 Sonoma or later is required."
ok "macOS $(sw_vers -productVersion) ($(uname -m))"

xcode-select -p >/dev/null 2>&1 || fail "Command Line Tools are missing. Run: xcode-select --install"
ok "Command Line Tools"

if ! command -v brew >/dev/null 2>&1; then
  for candidate in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    [[ -x $candidate ]] && eval "$("$candidate" shellenv)" && break
  done
fi
command -v brew >/dev/null 2>&1 || fail "Homebrew is required: https://brew.sh"
ok "Homebrew"

# Keep Homebrew from upgrading unrelated packages as a side effect.
export HOMEBREW_NO_AUTO_UPDATE=1
export HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1
export HOMEBREW_NO_INSTALL_UPGRADE=1

# ---------------------------------------------------------------------------
step "macFUSE"
if [[ -d /Library/Filesystems/macfuse.fs && -f $SYSTEM_LIBFUSE ]]; then
  ok "already installed ($(defaults read /Library/Filesystems/macfuse.fs/Contents/Info.plist CFBundleShortVersionString 2>/dev/null || echo '?'))"
else
  echo "  Installing macFUSE (you may be asked for your password)…"
  brew install --cask macfuse
  ok "installed"
fi

# macFUSE's FSKit extensions are sometimes not discovered by PluginKit, and
# then never show up in System Settings. Registering them explicitly fixes it.
MACFUSE_CLI="/Library/Filesystems/macfuse.fs/Contents/Resources/macfuse.app/Contents/MacOS/macfuse"
if (( MACOS_MAJOR >= 26 )) && [[ -x $MACFUSE_CLI ]]; then
  if "$MACFUSE_CLI" install --force >/dev/null 2>&1; then
    ok "file system extension registered"
  else
    warn "could not register the macFUSE file system extension automatically"
  fi
fi

# ---------------------------------------------------------------------------
step "Build tools"
missing=()
for formula in autoconf automake libtool pkgconf; do
  brew list --formula "$formula" >/dev/null 2>&1 || missing+=("$formula")
done
if (( ${#missing[@]} )); then
  brew install "${missing[@]}"
fi
ok "autoconf, automake, libtool, pkgconf"

# ---------------------------------------------------------------------------
step "Building the ntfs-3g engine"
WORK=$(mktemp -d -t ntfsdriver)
trap 'rm -rf "$WORK"' EXIT
"$ROOT/scripts/build-ntfs3g.sh" "$WORK"
STAGE="$WORK/stage$PREFIX"
# The journal repair tool is run by the helper as root, so it lives in the
# root-owned prefix next to the engine.
mkdir -p "$STAGE/libexec"
cp "$ROOT/scripts/reset-journal.sh" "$STAGE/libexec/reset-journal.sh"
chmod 755 "$STAGE/libexec/reset-journal.sh"

# ---------------------------------------------------------------------------
step "Installing system components (administrator password required)"
sudo -v || fail "administrator rights are required"

sudo rm -rf "$PREFIX.new"
sudo mkdir -p "$PREFIX.new"
sudo ditto "$STAGE" "$PREFIX.new"
sudo mkdir -p "$PREFIX.new/lib"
sudo cp "$SYSTEM_LIBFUSE" "$PREFIX.new/lib/libfuse.2.dylib"
sudo chown -R root:wheel "$PREFIX.new"
sudo chmod -R go-w "$PREFIX.new"
sudo rm -rf "$PREFIX.old"
if [[ -d $PREFIX ]]; then sudo mv "$PREFIX" "$PREFIX.old"; fi
sudo mv "$PREFIX.new" "$PREFIX"
sudo rm -rf "$PREFIX.old"
ok "engine → $PREFIX"

sudo install -o root -g wheel -m 755 "$ROOT/helper/ntfsdriver-helper" "$HELPER_DEST"
ok "helper → $HELPER_DEST"

SUDOERS_TMP="$WORK/ntfsdriver.sudoers"
cat >"$SUDOERS_TMP" <<EOF
# NTFS Driver — lets administrators run the NTFS mount helper without a
# password prompt. The helper only mounts, unmounts or verifies EXTERNAL NTFS
# partitions and validates every argument. Remove with scripts/uninstall.sh.
%admin ALL=(root) NOPASSWD: $HELPER_DEST
EOF
/usr/sbin/visudo -cf "$SUDOERS_TMP" >/dev/null || fail "generated sudoers rule failed validation"
sudo install -o root -g wheel -m 440 "$SUDOERS_TMP" "$SUDOERS_DEST"
ok "authorization → $SUDOERS_DEST"

sudo touch "$LOG"
sudo chmod 644 "$LOG"

# Drop cached credentials so the next check proves the rule really works.
sudo -k
if sudo -n "$HELPER_DEST" version >/dev/null 2>&1; then
  ok "helper authorized ($(sudo -n "$HELPER_DEST" version))"
else
  fail "the helper could not be run through sudo — is your account an administrator?"
fi

# ---------------------------------------------------------------------------
if [[ $COMPONENTS_ONLY == false ]]; then
  step "Building NTFS Driver.app"
  "$ROOT/scripts/build-app.sh" "$WORK/app"
  pkill -x NTFSDriver 2>/dev/null || true
  rm -rf "$APP_DEST"
  ditto "$WORK/app/NTFS Driver.app" "$APP_DEST"
  ok "app → $APP_DEST"
  open "$APP_DEST"
fi

# ---------------------------------------------------------------------------
step "Done"
FSKIT_ENABLED="$HOME/Library/Group Containers/group.com.apple.fskit.settings/enabledModules.plist"
if (( MACOS_MAJOR >= 26 )); then
  if plutil -p "$FSKIT_ENABLED" 2>/dev/null | grep -q '"io.macfuse.app.fsmodule.macfuse-local"'; then
    ok "macFUSE file system extension is enabled"
  else
    cat <<EOF

  ${yellow}One last step:${reset} allow macFUSE to run as a file system extension.
  System Settings › General › Login Items & Extensions › Extensions
  › File System Extensions › turn on ${bold}macFUSE${reset} and ${bold}macFUSE (local)${reset}.

  ${dim}If the switches turn themselves off again, see "macFUSE switches do not
  stay on" in docs/TROUBLESHOOTING.md.${reset}

EOF
    open "x-apple.systempreferences:com.apple.LoginItems-Settings.extension" 2>/dev/null || true
  fi
fi
cat <<EOF
  Click the drive icon in the menu bar to manage your NTFS disks.
  ${dim}Always use "Eject" before unplugging a disk.${reset}

EOF
