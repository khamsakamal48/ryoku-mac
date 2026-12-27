#!/usr/bin/env bash
# ryotunes and ryoport: Ryoku's own recipes, from their checksummed source releases, built for ARM.
W=~/ryoku-arm-test
app() { local n=$1 v=$2 sub=$3; shift 3
  timeout 3600 docker run --rm --platform linux/arm64 --cpus 4 --memory 3000m -u 1000:1000 -e HOME=/home/alarm -e LANG=C.UTF-8 \
    -e PATH=/opt/gccx/bin:/opt/gox/bin:/usr/local/sbin:/usr/local/bin:/usr/bin -e GOFLAGS=-p=4 "$@" \
    -v $W/gox:/opt/gox:ro -v $W/gccx:/opt/gccx:ro -v $W/gccx/lib64:/lib64:ro -e PKGDEST=/pkgs -e PKGEXT=.pkg.tar.zst \
    -v $W/out/pkgs:/pkgs -v $W/src/$n/$n-$v:/b/$n -w /b/$n/$sub ryoku-arm-apps makepkg -A -d -f --noconfirm ${CHECK:-} > $W/out/$n.log 2>&1 \
    && echo "OK   $n" || { echo "FAIL $n"; grep -nE '^(--- FAIL|FAIL|panic)|rror:|not found|undefined' $W/out/$n.log | grep -v ld.so | head -20 | cut -c1-240; tail -5 $W/out/$n.log | cut -c1-240; }; }
[ "${ONLY:-}" = ryoport ] || app ryotunes 2.13.59 release/arch -e RYOTUNES_PRERELEASE=false &
# ryoport: tests run separately. internal/update expects a prerelease build (upstream's release script
# also uses --nocheck); internal/vm TestGiveBackClosesTheViewer reads /proc/PID/cmdline, which shows qemu.
# packages/ryoport/0001-no-intel-self-update.patch is applied to the source first.
[ "${ONLY:-}" = ryotunes ] || CHECK=--nocheck app ryoport 2.2.3 packaging/arch -e RYOPORT_VERSION=2.2.3 &
wait; echo APPS DONE; ls $W/out/pkgs | grep -E 'ryotunes|ryoport'
