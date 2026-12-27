#!/usr/bin/env bash
# Package the already-built ryotunes only if nothing failed except two known test-setup failures:
#  - TestMakeDrawsInAProcessOfItsOwn re-executes itself, which starts qemu instead (passes natively)
#  - TestClearOrForgetDuringACoverWriteLeavesNothingOnDisk has a 4 s limit (passes 3/3 when run alone)
W=~/ryoku-arm-test; L=$W/out/ryotunes.log; S=$W/src/ryotunes/ryotunes-2.13.59
grep -q '^==> Starting check' $L || { echo "no test run"; exit 1; }
other=$(grep -E '^--- FAIL|^panic|\[build failed\]' $L | grep -vE '^--- FAIL: (TestMakeDrawsInAProcessOfItsOwn|TestClearOrForgetDuringACoverWriteLeavesNothingOnDisk) ')
[ -z "$other" ] || { echo "other failures:"; echo "$other"; exit 1; }
timeout 1200 docker run --rm --platform linux/arm64 --cpus 4 --memory 2g -u 1000:1000 -e HOME=/home/alarm -e PKGDEST=/pkgs -e PKGEXT=.pkg.tar.zst \
  -v $W/out/pkgs:/pkgs -v $S:/b/ryotunes -w /b/ryotunes/release/arch ryoku-arm-apps makepkg -A -d -f -R --noconfirm > $W/out/ryotunes-pack.log 2>&1
echo "package rc=$?"; ls $W/out/pkgs/ryotunes-*
