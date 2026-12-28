#!/usr/bin/env bash
# Build Ryoku's packages natively, as root inside an Arch Linux ARM container.
#   ci-build.sh prepare <ryoku-tag> <build-number>   fetch, patch and version the sources, install what they need
#   ci-build.sh list                                 the packages to build, one per line
#   ci-build.sh build <out-dir> <package>...         build packages; separate calls may run at the same time
#   ci-build.sh finish <out-dir> <inputs>            test the patched source; add the installer and release.json
set -euo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
W=${BUILD_ROOT:-/build}; SRC=$W/ryoku; RECIPES=$SRC/release/packages
APPS=(ryotunes ryoport ryomanager)
# Hardware Macs do not have, boot tools for PCs, and desktops this repo does not offer.
# Anything new upstream is built by default, so a missing ARM port shows up as a failed build.
SKIP=' asusctl broadcom-bt-firmware dualsensectl limine-mkinitcpio-hook limine-snapper-sync prowl-engine ryofiles
 ryoku-desktop-niri ryoku-desktop-umbriel ryoku-desktop-wayfire ryoku-keysounds-niri ryoku-rashin xwayland-satellite '
SKIP=${SKIP//$'\n'/ }
die() { echo "ci-build: $*" >&2; exit 1; }
as_builder() { runuser -u builder -- env HOME=/home/builder PATH=/usr/local/bin:/usr/bin "$@"; }

list() {
  local d n
  for d in "$RECIPES"/*/PKGBUILD; do
    n=$(basename "$(dirname "$d")"); [[ $SKIP == *" $n "* ]] || echo "$n"
  done
  printf '%s\n' "${APPS[@]}" mise
}

recipe_dir() {
  case $1 in
    ryotunes) echo "$W/apps/ryotunes/release/arch" ;;
    ryoport|ryomanager) echo "$W/apps/$1/packaging/arch" ;;
    mise) echo "$W/mise" ;;
    *) echo "$RECIPES/$1" ;;
  esac
}

fetch_app() {   # <app>: unpack its latest stable source release, checked against its published checksum
  local app=$1 api tag f
  api=$(curl -fsSL --retry 3 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
    "https://api.github.com/repos/Ryoku-dev/$app/releases/latest") || die "cannot read $app's latest release"
  tag=$(jq -r .tag_name <<<"$api"); [[ $tag =~ ^v[0-9.]+$ ]] || die "unexpected $app release: $tag"
  f=$app-${tag#v}.tar.gz
  curl -fsSL --retry 3 --remote-name-all "https://github.com/Ryoku-dev/$app/releases/download/$tag/"{"$f","$f.sha256"}
  sha256sum -c "$f.sha256" || die "$f does not match its checksum"
  mkdir -p "$W/apps/$app"; tar xzf "$f" -C "$W/apps/$app" --strip-components=1
  echo "${tag#v}" > "$W/apps/$app.version"
  [[ $app != ryomanager ]] || cp "$f" "$W/apps/ryomanager/packaging/arch/"
}

prepare() {
  local tag=$1 build=$2 p d v f app hypr
  [[ $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "not a stable release: $tag"
  [[ $build =~ ^[0-9]+$ ]] || die "not a build number: $build"
  [[ ! -e $W ]] || die "$W already exists"
  mkdir -p "$W/apps"; cd "$W"
  pacman -Syu --needed --noconfirm base-devel git curl jq
  id builder >/dev/null 2>&1 || useradd -m builder

  git -c advice.detachedHead=false clone -q --filter=blob:none --branch "$tag" https://github.com/Ryoku-dev/ryoku.git "$SRC"
  v=$(cd "$SRC" && ./bin/ryoku-release-version --pkgver)
  git -C "$SRC" rev-parse HEAD > commit
  for p in "$HERE"/patches/*.patch; do git -C "$SRC" apply "$p" || die "$(basename "$p") no longer fits $tag"; done

  # The wallpaper renderer: upstream repacks an x86 binary, so its ARM recipe replaces theirs, at their version.
  p=$(sed -n 's/^pkgver=//p' "$RECIPES/skwd-paper-bin/PKGBUILD"); d=v${p/_/-}
  f=skwd-suite-${d#v}.tar.xz
  curl -fsSL --retry 3 --remote-name-all "https://github.com/liixini/skwd-wall/releases/download/$d/"{"$f",SHA256SUMS}
  grep -E "[ *]$f\$" SHA256SUMS | sha256sum -c || die "$f does not match its checksum"
  mkdir skwd; tar xJf "$f" -C skwd --strip-components=1
  patch -d skwd -p1 < "$HERE/packages/skwd-paper-bin/0001-c-char-on-arm.patch"
  sed "s/^pkgver=.*/pkgver=$p/" "$HERE/packages/skwd-paper-bin/PKGBUILD" > "$RECIPES/skwd-paper-bin/PKGBUILD"

  for app in "${APPS[@]}"; do fetch_app "$app"; done
  patch -d apps/ryoport -p1 < "$HERE/packages/ryoport/0001-no-intel-self-update.patch"
  cp -r "$HERE/packages/mise" mise

  cat > env <<EOF
export RYOKU_PKGVER=$v RYOKU_RELEASE=$tag RYOKU_CHANNEL=stable RYOKU_NAME=$(tr -d '[:space:]' < "$SRC/CODENAME")
export RYOPORT_VERSION=$(<apps/ryoport.version) RYOPORT_PRERELEASE=0 RYOMANAGER_VERSION=$(<apps/ryomanager.version)
export SKWD_SRC=$W/skwd GOFLAGS=-modcacherw PKGEXT=.pkg.tar.zst PACKAGER='ryoku-mac <https://github.com/khamsakamal48/ryoku-mac>'
EOF
  chown -R builder: "$W"

  # Everything the recipes ask for that this build does not make itself. Hyprland comes first: its plugins pin it.
  pacman -S --needed --noconfirm hyprland
  hypr=$(pacman -Q hyprland | cut -d' ' -f2)
  list > packages; : > deps; : > own
  while read -r p; do
    d=$(recipe_dir "$p"); [[ -f $d/PKGBUILD ]] || die "no recipe for $p"
    # ".N" makes every build newer than the last, even of the same Ryoku release.
    sed -i -E "s/^pkgrel=([0-9]+)\$/pkgrel=\1.$build/" "$d/PKGBUILD"
    grep -q "^pkgrel=[0-9]*\.$build\$" "$d/PKGBUILD" || die "cannot number $p"
    # Plugins only load in the Hyprland they were built for: refuse a mismatched upgrade instead.
    if grep -q '/usr/lib/hyprland/plugins' "$d/PKGBUILD"; then
      sed -i -E "/^depends=/s/'hyprland'/'hyprland=$hypr'/" "$d/PKGBUILD"
      grep -q "^depends=.*'hyprland=$hypr'" "$d/PKGBUILD" || die "cannot pin Hyprland in $p"
    fi
  done < packages
  mkdir srcinfo
  while read -r p; do
    (cd "$(recipe_dir "$p")"; as_builder bash -c ". '$W/env'; makepkg -A --printsrcinfo" < /dev/null) > "srcinfo/$p" &
  done < packages
  wait
  while read -r p; do grep -q '^pkgname = ' "srcinfo/$p" || die "cannot read $p"; done < packages
  sed -nE 's/^\s*(make|check)?depends(_aarch64)? = ([^<>=:]+).*/\3/p' srcinfo/* >> deps
  sed -nE 's/^\s*(pkgname|provides) = ([^<>=]+).*/\2/p' srcinfo/* >> own
  grep -vE '^ *(#|$)' "$SRC/release/repo/build-toolchain.packages" >> deps
  sort -u deps | grep -vxFf own > wanted
  pacman -T $(<wanted) > missing || true
  : > unavailable
  while read -r p; do pacman -Sp "$p" >/dev/null 2>&1 || echo "$p" >> unavailable; done < missing
  [[ ! -s unavailable ]] || echo "not in Arch Linux ARM: $(tr '\n' ' ' < unavailable)"
  { grep -vxFf unavailable missing || true; } | xargs -r pacman -S --needed --noconfirm --asdeps
  echo "$hypr" > hyprland
  echo "Ryoku $tag as $v, build $build, for Hyprland $hypr"
}

build() {
  local out=$1 p d s nocheck; shift
  mkdir -p "$out" "$W/logs"; chown builder: "$out" "$W/logs"
  for p in "$@"; do
    d=$(recipe_dir "$p"); s=$SECONDS
    nocheck=; [[ $p != ryoport ]] || nocheck=--nocheck   # finish() runs its tests
    if (cd "$d"; as_builder PKGDEST="$out" bash -c ". '$W/env'; makepkg -A -d -f --noconfirm $nocheck") > "$W/logs/$p.log" 2>&1; then
      echo "OK   $p $((SECONDS - s))s"
    else
      echo "FAIL $p $((SECONDS - s))s"; tail -30 "$W/logs/$p.log" | cut -c1-240; return 1
    fi
  done
}

finish() {
  local out=$1 inputs=$2 t
  mkdir -p "$out" "$W/logs"; chown builder: "$out" "$W/logs"
  mkdir -p /run/systemd/system   # Ryoku's tests expect a systemd machine
  cd "$SRC"
  for t in monitor-persist screen-recorder sddm-greeter-card; do
    as_builder bash "tests/$t.sh" > "$W/logs/$t.log" 2>&1 || { tail -30 "$W/logs/$t.log"; die "test $t failed"; }
    echo "OK   test $t"
  done
  # Tests Ryoku's curl | bash script, which downloads an x86_64 program. install.sh here replaces it.
  local x86_only='^TestBootstrapDryRunDoesNotInstallMissingTools$'
  for t in ryoku/cli:./internal/updater/ ryoku/cli:./internal/doctor/ ryoku/cli:./internal/apprelease/ ryoku-shell-installer:./...; do
    (cd "${t%%:*}" && as_builder go test -skip "$x86_only" "${t#*:}") > "$W/logs/go.log" 2>&1 \
      || { grep -E -A3 '^ *--- FAIL|_test\.go:[0-9]+:|^panic' "$W/logs/go.log" | head -60 || true; tail -5 "$W/logs/go.log"; die "go test $t failed"; }
    echo "OK   go test $t"
  done
  # ryoport's update tests only pass as a prerelease build, so upstream packages with --nocheck too.
  t=$(mktemp -d); cp -r "$W/apps/ryoport/." "$t"
  sed -i 's/^const Prerelease = false$/const Prerelease = true/' "$t/internal/version/version.go"
  grep -q '^const Prerelease = true$' "$t/internal/version/version.go" || die "ryoport's version file changed"
  chown -R builder: "$t"
  (cd "$t" && as_builder env RYOKU_LANG=en go test ./...) > "$W/logs/ryoport-test.log" 2>&1 \
    || { grep -E '^(FAIL|--- FAIL)|_test\.go:' "$W/logs/ryoport-test.log" | head -40; die "ryoport tests failed"; }
  echo "OK   go test ryoport"
  (cd ryoku-shell-installer && as_builder env CGO_ENABLED=0 go build -trimpath -o "$out/ryoku-shell-install" .)
  . "$W/env"
  jq -cn --arg release "$RYOKU_RELEASE" --arg name "$RYOKU_NAME" --arg version "$RYOKU_PKGVER" --arg commit "$(<"$W/commit")" \
    --arg inputs "$inputs" '{schema: 1, $release, $name, channel: "stable", $version, $commit, date: (now | todate), $inputs}' > "$out/release.json"
}

cmd=${1:-}; shift || true
case $cmd in
  prepare) [[ $# == 2 ]] || die "usage: prepare <tag> <build-number>"; prepare "$@" ;;
  list) list ;;
  build) [[ $# -ge 2 ]] || die "usage: build <out-dir> <package>..."; build "$@" ;;
  finish) [[ $# == 2 ]] || die "usage: finish <out-dir> <inputs>"; finish "$@" ;;
  *) die "usage: ci-build.sh prepare|list|build|finish" ;;
esac
