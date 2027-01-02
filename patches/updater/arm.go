package updater

import (
	"os/exec"
	"runtime"
	"strconv"
	"strings"
)

// The apps' own releases only carry x86_64 packages; elsewhere the [ryoku]
// repository serves them.
var independentReleaseArch = runtime.GOARCH == "amd64"

// upToDate: a rebuild of the same commit is an update, and a repo that is behind
// the installed package is not. Hosts without vercmp keep the commit comparison.
func upToDate(installed, latest string, sameCommit bool) bool {
	if order, err := vercmp(latest, installed); err == nil && latest != "" {
		return order <= 0
	}
	return sameCommit
}

// vercmp orders two package versions with pacman's own comparison tool.
func vercmp(a, b string) (int, error) {
	out, err := exec.Command("vercmp", a, b).Output()
	if err != nil {
		return 0, err
	}
	return strconv.Atoi(strings.TrimSpace(string(out)))
}
