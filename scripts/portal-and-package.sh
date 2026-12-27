#!/usr/bin/env bash
# After last-two.sh: Ryoku's own portal build, then pacman packages for skwd-paper and ryomanager.
W=~/ryoku-arm-test; R=~/Documents/ryoku-mac; S=$(echo $W/src/skwd-suite-*); export LIMIT=2400
$W/scripts/pkg.sh xdg-desktop-portal-hyprland &
mkdir -p $W/work/pack/{skwd-paper-bin,ryomanager}
cp $R/packages/skwd-paper-bin/PKGBUILD $W/work/pack/skwd-paper-bin/
cp $W/src/ryomanager/ryomanager-0.6.31/packaging/arch/PKGBUILD $W/work/pack/ryomanager/
tar -czf $W/work/pack/ryomanager/ryomanager-0.6.31.tar.gz -C $W/src/ryomanager ryomanager-0.6.31
mk() { local n=$1; shift; timeout 2400 docker run --rm --platform linux/arm64 --cpus 4 --memory 3000m -u 1000:1000 \
  -e HOME=/tmp -e PATH=/opt/gccx/bin:/opt/gox/bin:/usr/local/sbin:/usr/local/bin:/usr/bin -v $W/gox:/opt/gox:ro -v $W/gccx:/opt/gccx:ro -v $W/gccx/lib64:/lib64:ro -e PKGDEST=/pkgs \
  -v $W/out/pkgs:/pkgs -v $W/work/pack/$n:/b -w /b "$@" ryoku-arm-full makepkg -A -d -f --noconfirm > $W/out/pack-$n.log 2>&1 \
  && echo "OK   pack $n" || { echo "FAIL pack $n"; tail -8 $W/out/pack-$n.log | cut -c1-240; }; }
mk skwd-paper-bin -e SKWD_SRC=/s -e SKWD_BIN=/t -v $S:/s:ro -v $W/work/skwd-x/aarch64-unknown-linux-gnu/release:/t:ro
mk ryomanager -e RYOMANAGER_VERSION=0.6.31
wait; echo "PACK DONE"; ls $W/out/pkgs
