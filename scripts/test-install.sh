#!/usr/bin/env bash
# test-install.sh <release-dir>: as root in a fresh Arch Linux ARM container, install that release with ./install.sh
# on top of Aurora's own packages. Cannot cover graphics, sound, sleep, Wi-Fi or booting.
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd); D=$(cd "$1" && pwd)
# Aurora's key and package source, as on a Mac
AURORA=A33623FB30665BEFAA0FFB6DE35EC749219B20F7
pacman-key --add "$HERE/scripts/aurora.gpg" && pacman-key --lsign-key $AURORA || exit 1
grep -q '^\[aurora\]' /etc/pacman.conf || sed -i '0,/^\[core\]/s##[aurora]\nSigLevel = Required DatabaseRequired\nServer = https://aurorasilicon.org/alarm-aurora/testing/aarch64\n\n[core]#' /etc/pacman.conf
pacman -Syu --noconfirm --needed base-devel git file || exit 1
yes | pacman -S --needed mesa-aurora networkmanager-aurora upower-aurora alsa-utils-aurora || exit 1
useradd -m tester; printf '%s\n' 'tester ALL=(ALL) NOPASSWD: ALL' 'Defaults env_keep += "SYSTEMD_OFFLINE"' > /etc/sudoers.d/tester
mkdir -p /run/systemd/system; install -d -m700 -o tester /run/user/1000
x() { runuser -u tester -- env -i HOME=/home/tester USER=tester LANG=C.UTF-8 PATH=/usr/local/bin:/usr/bin SYSTEMD_OFFLINE=1 XDG_RUNTIME_DIR=/run/user/1000 bash -c "cd; $1"; }
s=$SECONDS; fail=0; log=/tmp/install-test.log
x "cp -r '$HERE' ryoku-mac && cd ryoku-mac && RYOKU_MAC_RELEASE_URL='file://$D' ./install.sh --yes" > $log 2>&1
rc=$?; echo "install.sh rc=$rc $((SECONDS - s))s"; [ $rc = 0 ] || { fail=1; tail -40 $log | cut -c1-220; }
c() { local n=$1; shift; if o=$(x "$*" 2>&1); then echo "PASS $n"; else echo "FAIL $n: $(echo "$o" | tail -4 | cut -c1-300)"; fail=1; fi; }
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
c "second run is safe"           'cd ryoku-mac && RYOKU_MAC_RELEASE_URL=file://'"$D"' ./install.sh --yes > /tmp/second.log 2>&1 || { tail -5 /tmp/second.log; false; }'
echo "RESULT: $([ $fail = 0 ] && echo PASS || echo FAIL)"; exit $fail
