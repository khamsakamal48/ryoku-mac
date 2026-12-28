#!/usr/bin/env bash
# Install Ryoku OS on Arch Linux ARM (Aurora Silicon, Apple Silicon Mac).
#
#   ./install.sh            download the ARM packages, then run Ryoku's installer
#   ./install.sh --dry-run  set up the package source, then only print Ryoku's own steps
#   ./install.sh --yes      accept Ryoku's default choices without asking
#
# Run as your normal user, on the Mac, after Aurora's first boot. Safe to re-run.
# It never touches the boot loader, kernel or partitions: Aurora owns those.
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO=khamsakamal48/ryoku-mac
BASE=${RYOKU_MAC_RELEASE_URL:-https://github.com/$REPO/releases/latest/download}
CACHE=${XDG_CACHE_HOME:-$HOME/.cache}/ryoku-mac
DRY=0; YES=0
for a in "$@"; do case $a in
    --dry-run) DRY=1;; --yes) YES=1;;
    *) echo "unknown option: $a (use --dry-run or --yes)" >&2; exit 2;;
esac; done

step() { printf '\n\033[1;35m==>\033[0m \033[1m%s\033[0m\n' "$*"; }
die()  { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

# --- preflight --------------------------------------------------------------
[[ $EUID -ne 0 ]] || die "run as your normal user, not root"
[[ $(uname -m) == aarch64 ]] || die "this is for ARM only; on a PC use Ryoku's own installer"
command -v pacman >/dev/null || die "Arch Linux ARM is required (choose it in the Aurora installer)"
grep -q '^\[aurora\]' /etc/pacman.conf || [[ ${RYOKU_MAC_ALLOW_NON_AURORA:-0} == 1 ]] \
    || die "no [aurora] repository in /etc/pacman.conf: is this an Aurora install?"
sudo -v || die "your user needs sudo"
free=$(df --output=avail -BG / | tail -1 | tr -dc 0-9)
((free >= 25)) || die "need 25 GB free on /, found ${free} GB"

# --- 1. packages ------------------------------------------------------------
step "ARM package source"
sudo pacman -Syu --needed --noconfirm git curl jq
# Ryoku asks for the stock xorg-xwayland and iwd. Aurora ships its own builds, and its
# minimal image has neither, so install Aurora's first; the stock ones are then skipped.
for p in xorg-xwayland-aurora iwd-aurora; do
    if pacman -Si "aurora/$p" >/dev/null 2>&1; then sudo pacman -S --needed --noconfirm "aurora/$p"; fi
done
# The packages are built and signed by this repo's GitHub workflow. Trusting its key here is
# what lets "Update Ryoku" install new builds later.
FPR=$(gpg --show-keys --with-colons "$HERE/ryoku-mac.gpg" | awk -F: '$1=="fpr"{print $10; exit}')
[[ $FPR ]] || die "cannot read $HERE/ryoku-mac.gpg"
sudo pacman-key --add "$HERE/ryoku-mac.gpg"
sudo pacman-key --lsign-key "$FPR"
[[ -e /etc/pacman.conf.before-ryoku ]] || sudo cp /etc/pacman.conf /etc/pacman.conf.before-ryoku
# Written even if [ryoku] exists: earlier versions of this installer used an unsigned local folder.
new=$(awk '/^\[/{skip = $0 == "[ryoku]"} !skip && !/^# Ryoku for ARM/' /etc/pacman.conf)
printf '%s\n\n# Ryoku for ARM, built and signed by github.com/%s\n[ryoku]\nSigLevel = Required\nServer = %s\n' "$new" "$REPO" "$BASE" \
    | sudo tee /etc/pacman.conf.ryoku-new >/dev/null
sudo chmod 644 /etc/pacman.conf.ryoku-new
sudo mv /etc/pacman.conf.ryoku-new /etc/pacman.conf
sudo pacman -Sy

mkdir -p "$CACHE/pkgs"; cd "$CACHE/pkgs"
for f in release.json ryoku-shell-install; do
    curl -fsSL --retry 3 --remote-name-all "$BASE/$f" "$BASE/$f.sig" || die "cannot download $f"
    pacman-key --verify "$f.sig" "$f" >/dev/null 2>&1 || die "$f is not signed by this repo's key; re-run to retry"
done
RYOKU_TAG=$(jq -r .release release.json) RYOKU_COMMIT=$(jq -r .commit release.json)

# --- 2. Ryoku source at the pinned release, with the ARM patches ------------------
step "Ryoku $RYOKU_TAG source"
SRC=$CACHE/ryoku
if [[ $(git -C "$SRC" rev-parse HEAD 2>/dev/null) != "$RYOKU_COMMIT" ]]; then
    rm -rf "$SRC"
    git -c advice.detachedHead=false clone -q --depth 1 --branch "$RYOKU_TAG" https://github.com/Ryoku-dev/ryoku.git "$SRC"
fi
[[ $(git -C "$SRC" rev-parse HEAD) == "$RYOKU_COMMIT" ]] || die "unexpected Ryoku source version"
git -C "$SRC" checkout -q -- .
for p in "$HERE"/patches/*.patch; do git -C "$SRC" apply "$p"; done

# --- 3. Ryoku's own installer --------------------------------------------------------
step "Running Ryoku's installer"
chmod +x "$CACHE/pkgs/ryoku-shell-install"
args=(--payload "$SRC" --compositor hyprland)
((DRY || YES)) && args+=(--yes)
((DRY)) && args+=(--dry-run)
# Ryoku looks for .pkg.tar.zst after building an AUR helper; Arch Linux ARM defaults to .xz.
PKGEXT=.pkg.tar.zst "$CACHE/pkgs/ryoku-shell-install" "${args[@]}"
((DRY)) && exit 0
# Ryoku asks for this together with mangohud, which has no ARM build, so neither gets installed.
sudo pacman -S --needed --noconfirm pavucontrol

cat <<'M'

Ryoku is installed. Next:
  1. sudo aurora-speaker-upgrade     (turns the speakers on; start quietly)
  2. reboot, and log in to Ryoku
  3. in the desktop: git clone https://github.com/khamsakamal48/caelestia-ryoku.git && cd caelestia-ryoku && ./install.sh

Do not run `ryoku track`: it would switch to Ryoku's Intel-only package source.
M
