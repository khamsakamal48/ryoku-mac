#!/usr/bin/env bash
# pkg.sh <package>: build one Ryoku PKGBUILD for aarch64 in the ARM container.
# Only change to upstream: makepkg -A (ignore arch=). Work happens on a private copy.
set -u
W=~/ryoku-arm-test; p=$1; t=$W/work/$p; log=$W/out/$p.log
mkdir -p "$W/work" "$W/out/pkgs"
[ -e "$t" ] || cp -a --reflink=auto "$W/src/ryoku" "$t"
[ -e "$W/out/pkgs/.done-$p" ] && { echo "OK   $p (already complete)"; exit 0; }
s=$(date +%s)
timeout 7200 docker run --rm --platform linux/arm64 --cpus "${CPUS:-3}" --memory "${MEM:-2500m}" \
  --name "ryoku-arm-$p" -u 1000:1000 -e HOME=/home/alarm -e PATH=/opt/gccx/bin:/opt/gox/bin:/usr/local/sbin:/usr/local/bin:/usr/bin -v "$W/gox:/opt/gox:ro" -v "$W/gccx:/opt/gccx:ro" -v "$W/gccx/lib64:/lib64:ro" -e RYOKU_PKGVER=2.1.0 -e GOFLAGS=-p=2 \
  -e MAKEFLAGS=-j3 -e CMAKE_BUILD_PARALLEL_LEVEL=3 -e PKGDEST=/pkgs $([ "$p" = ryoku-hyprdrive ] && echo "-e GCCX_FLAGS=-ffp-contract=off") -e PKGEXT=.pkg.tar.zst \
  -v "$t:/build/ryoku" -v "$W/out/pkgs:/pkgs" -w "/build/ryoku/release/packages/$p" \
  "${IMG:-ryoku-arm-full}" makepkg -A -d -f --noconfirm --skippgpcheck >"$log" 2>&1
rc=$?
if [ $rc = 0 ]; then echo "OK   $p $(( $(date +%s)-s ))s"; else echo "FAIL $p rc=$rc $(( $(date +%s)-s ))s"; grep -nE "error|Error|ERROR|not found|No such" "$log" | tail -6 | cut -c1-240; tail -n 3 "$log" | cut -c1-240; fi
exit $rc
