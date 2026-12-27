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
. "$HERE/versions.env"
BASE=${RYOKU_MAC_RELEASE_URL:-https://github.com/$REPO/releases/download/$RELEASE}
POOL=/var/lib/ryoku-mac/repo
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
step "Downloading the ARM packages ($RELEASE)"
sudo pacman -Syu --needed --noconfirm git curl
# Ryoku asks for the stock xorg-xwayland and iwd. Aurora ships its own builds, and its
# minimal image has neither, so install Aurora's first; the stock ones are then skipped.
for p in xorg-xwayland-aurora iwd-aurora; do
    if pacman -Si "aurora/$p" >/dev/null 2>&1; then sudo pacman -S --needed --noconfirm "aurora/$p"; fi
done
mkdir -p "$CACHE/pkgs"; cd "$CACHE/pkgs"
# Fetch only what is missing or changed.
while read -r sum file; do
    echo "$sum  $file" | sha256sum --status -c 2>/dev/null || echo "$file"
done < "$HERE/SHA256SUMS" | xargs -r -P 4 -I{} curl -fsSL --retry 3 -o {} "$BASE/{}"
# The checksums come from this git checkout, so a changed download is refused.
sha256sum --quiet -c "$HERE/SHA256SUMS" || die "a download does not match its checksum; re-run to retry"

step "Local package source"
sudo install -d -m755 "$POOL"
sudo find "$POOL" -maxdepth 1 -type f -name '*.pkg.tar.*' -delete   # drop packages from an older release
awk '{print $2}' "$HERE/SHA256SUMS" | grep '\.pkg\.tar\.' | xargs -I{} sudo install -m644 {} "$POOL/"
(cd "$POOL" && sudo rm -f ryoku.db* ryoku.files* && sudo repo-add -q ryoku.db.tar.gz ./*.pkg.tar.*[!g])
if ! grep -q '^\[ryoku\]' /etc/pacman.conf; then
    sudo cp /etc/pacman.conf /etc/pacman.conf.before-ryoku
    printf '\n# Ryoku for ARM, checked against the checksums in the ryoku-mac repo\n[ryoku]\nSigLevel = Optional TrustAll\nServer = file://%s\n' "$POOL" \
        | sudo tee -a /etc/pacman.conf >/dev/null
fi
sudo pacman -Sy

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
