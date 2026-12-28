#!/usr/bin/env bash
# ci-release.sh <in-dir> <dist-dir> <key-id>: check, sign and index the built packages as the [ryoku] repository.
# <in-dir> holds the packages, ryoku-shell-install and release.json. Needs pacman's repo-add and the secret key in gpg.
set -euo pipefail
die() { echo "ci-release: $*" >&2; exit 1; }
[[ $# == 3 ]] || die "usage: ci-release.sh <in-dir> <dist-dir> <key-id>"
IN=$1 D=$2 KEY=$3
mkdir -p "$D"; [[ -z $(ls -A "$D") ]] || die "$D is not empty"

for f in "$IN"/*.pkg.tar.zst; do
  b=${f##*/}; [[ $b != *-debug-* ]] || continue
  arch=$(bsdtar -xOf "$f" .PKGINFO | sed -n 's/^arch = //p')
  [[ $arch == aarch64 || $arch == any ]] || die "$b is for $arch"
  t=$(mktemp -d); bsdtar -xf "$f" -C "$t"
  intel=$(find "$t" -type f -exec file -N {} + | grep ELF | grep -v 'ARM aarch64' || true)
  chmod -R u+w "$t"; rm -r "$t"
  [[ -z $intel ]] || die "$b contains programs that are not for ARM: $intel"
  cp "$f" "$D/${b//:/.}"   # GitHub rewrites ':' in file names, so the index must not use it either
done
install -m755 "$IN/ryoku-shell-install" "$D/"
install -m644 "$IN/release.json" "$D/"

cd "$D"
for f in *; do gpg --batch --yes --detach-sign -u "$KEY" "$f"; done
repo-add -q -s -k "$KEY" ryoku.db.tar.gz ./*.pkg.tar.zst
for l in ryoku.db ryoku.files; do   # GitHub has no symlinks
  rm "$l" "$l.sig"; mv "$l.tar.gz" "$l"; mv "$l.tar.gz.sig" "$l.sig"
done
rm -f ./*.old ./*.old.sig
gpg --batch --verify ryoku.db.sig ryoku.db
echo "$(ls ./*.pkg.tar.zst | wc -l) packages ready in $D"
