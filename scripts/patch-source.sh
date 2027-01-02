#!/usr/bin/env bash
# patch-source.sh <ryoku-checkout>: make the ARM changes to a clean Ryoku source tree.
# Used by the GitHub build, its daily check of Ryoku's unreleased code, and install.sh.
set -euo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd); SRC=$1
die() { echo "patch-source: $*" >&2; exit 1; }

for p in "$HERE"/patches/*.patch; do git -C "$SRC" apply "$p" || die "$(basename "$p") no longer fits"; done

# Ryoku edits its updater in nearly every release, and a patch fails when a neighbouring line changes.
# So our code sits in files of its own, and these edits look only at the line they replace.
U=$SRC/ryoku/cli/internal/updater
replace() {   # <file> <times> <old> <new>
  local s n; s=$(<"$1"); n=$(grep -cF -- "$3" "$1" || true)
  [[ $n == "$2" ]] || die "${1##*/}: expected $2 of this line, found $n: $3"
  printf '%s\n' "${s//"$3"/"$4"}" > "$1"
}
cp "$HERE"/patches/updater/*.go "$U/"
replace "$U/apprelease.go" 2 'if updatePackageManager() != host.Pacman {' \
  'if updatePackageManager() != host.Pacman || !independentReleaseArch {'
replace "$U/update.go" 1 'if installedSha != "" && installedSha == latestSha {' \
  'if installedSha != "" && upToDate(installed, latest, installedSha == latestSha) {'
