#!/usr/bin/env bash
# skwd-paper (wallpaper engine) and ryomanager, built directly for aarch64.
W=~/ryoku-arm-test; S=$(echo $W/src/skwd-suite-*); S=${S%% *}; mkdir -p $W/work/skwd-target $W/work/ryomanager
[ -e $W/work/ryomanager/src ] || cp -a --reflink=auto $W/src/ryomanager/ryomanager-0.6.31 $W/work/ryomanager/src
D="docker run --rm --platform linux/arm64 --cpus 6 -u 1000:1000 -e HOME=/tmp"
s=$(date +%s)
timeout 1200 $D --memory 2500m -v $W/work/ryomanager/src:/s -w /s -e GOFLAGS='-mod=vendor -modcacherw -p=4' ryoku-arm-full make build > $W/out/ryomanager.log 2>&1 && echo "OK   ryomanager $(( $(date +%s)-s ))s" || { echo "FAIL ryomanager"; tail -8 $W/out/ryomanager.log; }
s=$(date +%s)
timeout 5400 $D --memory 3500m -v $S:/s:ro -v $W/work/skwd-target:/t -w /s -e CARGO_TARGET_DIR=/t -e CARGO_BUILD_JOBS=4 -e CARGO_HOME=/tmp/cargo ryoku-arm-full \
  cargo build --frozen --release --manifest-path skwd-paper/Cargo.toml -p skwd-paper -p skwd-wall-vk -p skwd-wall-still > $W/out/skwd-paper.log 2>&1 && echo "OK   skwd-paper $(( $(date +%s)-s ))s" || { echo "FAIL skwd-paper"; grep -nE '^error' -A6 $W/out/skwd-paper.log | head -40; tail -5 $W/out/skwd-paper.log; }
file $W/work/skwd-target/release/skwd-* 2>/dev/null | grep ELF | cut -c1-160
