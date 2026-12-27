FROM alarm-base:20260805
RUN sed -i 's/^#\?DisableSandbox.*/DisableSandbox/; s/^CheckSpace/#CheckSpace/' /etc/pacman.conf && grep -q '^DisableSandbox' /etc/pacman.conf || sed -i '/^\[options\]/a DisableSandbox' /etc/pacman.conf
RUN pacman-key --init && pacman-key --populate archlinuxarm
RUN pacman -Rdd --noconfirm linux-aarch64 linux-firmware 2>/dev/null || true
RUN pacman -Syu --noconfirm --needed base-devel git go cmake ninja pkgconf && rm -rf /var/cache/pacman/pkg/*
RUN useradd -m builder && echo 'builder ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/builder
