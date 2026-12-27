#!/usr/bin/env bash
# collect.sh <pkgs-dir> <any-dir> <installer-binary> <dist-dir>: gather release files, write SHA256SUMS.
# GitHub rewrites ':' in asset names, so epochs are renamed here first.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd); D=$4; mkdir -p "$D"
[ -z "$(ls -A "$D")" ] || { echo "$D is not empty" >&2; exit 1; }
for f in "$1"/*.pkg.tar.* "$2"/*.pkg.tar.*; do
  case $f in *.sig|*-debug-*) continue;; esac
  b=${f##*/}; cp --reflink=auto "$f" "$D/${b//:/.}"
done
install -m755 "$3" "$D/ryoku-shell-install"
bad=0
for f in "$D"/*.pkg.tar.*; do   # every package must be ARM or architecture-independent, inside and out
  a=$(bsdtar -xOf "$f" .PKGINFO | awk -F' = ' '$1=="arch"{print $2}')
  [[ $a == aarch64 || $a == any ]] || { echo "wrong arch $a: ${f##*/}"; bad=1; }
  t=$(mktemp -d); bsdtar -xf "$f" -C "$t"
  x=$(find "$t" -type f -print0 | xargs -0 -r file -N | grep 'ELF' | grep -v 'ARM aarch64' | head -3 || true)
  [ -z "$x" ] || { echo "Intel code in ${f##*/}:"; echo "$x"; bad=1; }
  find "$t" -depth -delete
done
(cd "$D" && sha256sum -- *) > "$HERE/SHA256SUMS"
wc -l < "$HERE/SHA256SUMS"; exit $bad
