#!/usr/bin/env bash
# Cross-build skwd-paper for ARM at native speed, sandboxed: no network, no home directory.
W=~/ryoku-arm-test; X=$W/rustx; S=$(echo $W/src/skwd-suite-*); T=$W/work/skwd-x; A=aarch64-unknown-linux-gnu; mkdir -p $T/ch
nice -n 10 timeout ${LIMIT:-2400} bwrap --unshare-all --die-with-parent --ro-bind /usr /usr --symlink usr/lib /lib --symlink usr/lib /lib64 --symlink usr/bin /bin \
  --ro-bind /etc/ld.so.cache /etc/ld.so.cache --proc /proc --dev /dev --tmpfs /tmp \
  --ro-bind $X $X --ro-bind $W/gccx $W/gccx --ro-bind $S $S --bind $T $T --chdir $S --clearenv \
  --setenv PATH /usr/bin --setenv HOME /tmp --setenv CARGO_HOME $T/ch --setenv CARGO_TARGET_DIR $T --setenv RUSTFLAGS "--remap-path-prefix=$W=/build" --setenv RUSTC $X/bin/rustc \
  --setenv CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER $X/bin/arm-gcc --setenv CC_aarch64_unknown_linux_gnu $X/bin/arm-gcc \
  --setenv CXX_aarch64_unknown_linux_gnu $X/bin/arm-g++ --setenv AR_aarch64_unknown_linux_gnu $W/gccx/root/usr/bin/aarch64-linux-gnu-ar \
  --setenv VULKAN_INCLUDE_DIR $X/vk --setenv PKG_CONFIG_ALLOW_CROSS 1 --setenv PKG_CONFIG_SYSROOT_DIR_aarch64_unknown_linux_gnu $X/arm --setenv PKG_CONFIG_LIBDIR_aarch64_unknown_linux_gnu $X/arm/usr/lib/pkgconfig:$X/arm/usr/share/pkgconfig \
  --setenv BINDGEN_EXTRA_CLANG_ARGS_aarch64_unknown_linux_gnu "--target=aarch64-linux-gnu --sysroot=$X/arm" \
  cargo build --frozen --release --target $A -j ${JOBS:-5} --manifest-path skwd-paper/Cargo.toml -p skwd-paper -p skwd-wall-vk -p skwd-wall-still
