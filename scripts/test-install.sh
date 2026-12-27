#!/usr/bin/env bash
# test-install.sh <dist-dir> <log-dir>: run ./install.sh for real in the Aurora Minimal stand-in,
# then check the result. No systemd runs here (SYSTEMD_OFFLINE: units are enabled, not started) and
# the build machine's graphics hardware is hidden. Cannot cover graphics, sound, sleep, Wi-Fi or booting.
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd); D=$1; L=$2; N=ryoku-mac-test-run
docker rm -f $N >/dev/null 2>&1
docker run -d --name $N --platform linux/arm64 --cpus 6 --memory 4g --tmpfs /run:exec \
  --tmpfs /sys/class/drm --tmpfs /sys/bus/pci -e SYSTEMD_OFFLINE=1 \
  -v ryoku-mac-pkgcache:/var/cache/pacman/pkg -v "$HERE:/repo:ro" -v "$D:/release:ro" ryoku-mac-test sleep infinity >/dev/null || exit 1
# sudo cannot raise privileges under qemu-user; use a native stand-in, in this container only
T=$(mktemp -d); gcc -O1 -static -o "$T/sudo" "$HERE/scripts/test-sudo.c" && docker cp -q "$T/sudo" $N:/usr/local/bin/sudo || exit 1
rm -r "$T"; docker exec $N sh -c 'chown 0:0 /usr/local/bin/sudo && chmod 4755 /usr/local/bin/sudo'
docker exec $N mkdir -p /run/systemd/system /run/user/1000
docker exec $N chown tester: /run/user/1000
x() { docker exec -u tester -e HOME=/home/tester -e USER=tester -e LANG=en_US.UTF-8 -e XDG_RUNTIME_DIR=/run/user/1000 -w /home/tester $N "$@"; }
s=$(date +%s); fail=0
x bash -c 'cp -r /repo ryoku-mac && cd ryoku-mac && RYOKU_MAC_RELEASE_URL=file:///release ./install.sh --yes' > "$L/install-test.log" 2>&1
rc=$?; echo "install.sh rc=$rc $(( $(date +%s)-s ))s"; [ $rc = 0 ] || { fail=1; tail -25 "$L/install-test.log" | cut -c1-220; }
c() { local n=$1; shift; if o=$(x bash -c "$*" 2>&1); then echo "PASS $n"; else echo "FAIL $n: $(echo "$o" | tail -4 | cut -c1-300)"; fail=1; fi; }
c "desktop packages installed"   'pacman -Q ryoku ryoku-desktop ryoku-desktop-hyprland ryoku-shell ryoku-hub hyprland quickshell ryomanager skwd-paper-bin'
c "no broken dependencies"       'pacman -Dk'
c "no Intel packages installed"  '! LC_ALL=C pacman -Qi | grep -E "^Architecture *: x86_64"'
c "Aurora drivers kept"          'pacman -Q mesa-aurora networkmanager-aurora upower-aurora alsa-utils-aurora'
c "no missing shared libraries"  'pacman -Q hyprland ryoku-desktop skwd-paper-bin >/dev/null || exit 1; for p in $(pacman -Qq | grep -E "^(ryo|hypr|skwd|quickshell|gpk|imgborders)"); do pacman -Qlq $p | grep -E "^/usr/(bin|lib)/.*[^/]$"; done | sort -u | while read -r f; do file -b "$f" 2>/dev/null | grep -q "^ELF.*dynamic" && ldd "$f" 2>/dev/null | grep "not found" | sed "s#^#$f #"; done > /tmp/miss; ! grep . /tmp/miss'
c "ryoku command runs"           'ryoku version || ryoku --version'
c "Hyprland starts and prints its version" 'Hyprland --version | head -3 | grep -i hyprland'
c "Hyprland config parses"       'set -o pipefail; test -d ~/.config/hypr && timeout 90 Hyprland --verify-config --config ~/ryoku-mac/scripts/verify-hyprland.lua 2>&1 | tee /tmp/hc && grep -q "config ok" /tmp/hc && ! grep -E "failed to load" /tmp/hc'
c "Ryoku's own final check passed" 'grep -q "all checks passed" ~/.local/state/ryoku/shell-install.log'
c "login session file present"   'ls /usr/share/wayland-sessions/ | grep -i -E "ryoku|hypr"'
c "Developer toolchain option installs" 'sudo pacman -S --needed --noconfirm go nodejs npm python python-pip python-pipx mise && mise --version && pacman -Dk'
c "second run is safe"           'cd ryoku-mac && RYOKU_MAC_RELEASE_URL=file:///release ./install.sh --yes > /tmp/second.log 2>&1 || { tail -5 /tmp/second.log; false; }'
echo "RESULT: $([ $fail = 0 ] && echo PASS || echo FAIL)   (container $N left for inspection)"; exit $fail
