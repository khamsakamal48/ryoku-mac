#!/usr/bin/env bash
# ci-container.sh <name>: start a fresh, up-to-date Arch Linux ARM container on an ARM machine with Docker.
# This checkout is mounted at /repo and ./ci at /ci. Run commands in it with: docker exec <name> ...
set -euo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd); N=$1
KEY=68B3537F39A313B3E574D06777193F152BDBE6A6
f=ArchLinuxARM-aarch64-latest.tar.gz
t=$(mktemp -d); export GNUPGHOME=$t/gpg; mkdir -m700 "$GNUPGHOME"
curl -fsSL --retry 5 --retry-all-errors -o "$t/$f" "http://os.archlinuxarm.org/os/$f"
curl -fsSL --retry 5 --retry-all-errors -o "$t/$f.sig" "http://os.archlinuxarm.org/os/$f.sig"
gpg -q --import "$HERE/scripts/archlinuxarm.gpg"
gpg --status-fd 1 --verify "$t/$f.sig" "$t/$f" 2>/dev/null | grep -q "^\[GNUPG:\] VALIDSIG .*$KEY" \
  || { echo "the Arch Linux ARM download is not signed by its build key" >&2; exit 1; }
docker import "$t/$f" alarm >/dev/null
rm -rf "$t"
mkdir -p ci
docker run -d --init --name "$N" --tmpfs /run:exec --tmpfs /sys/class/drm -v "$HERE:/repo:ro" -v "$PWD/ci:/ci" alarm sleep infinity >/dev/null
docker exec "$N" bash -c '
  set -e
  sed -i "s/^#\?DisableSandbox.*/DisableSandbox/; s/^CheckSpace/#CheckSpace/; s/^#\?ParallelDownloads.*/ParallelDownloads = 10/" /etc/pacman.conf
  grep -q "^DisableSandbox" /etc/pacman.conf || sed -i "/^\[options\]/a DisableSandbox" /etc/pacman.conf
  pacman-key --init; pacman-key --populate archlinuxarm
  pacman -Rdd --noconfirm linux-aarch64 || true
  pacman -Syu --noconfirm'
