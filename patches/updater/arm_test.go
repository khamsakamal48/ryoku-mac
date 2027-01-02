package updater

import (
	"context"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"ryoku-cli/internal/apprelease"
	"testing"
)

// Upstream's own tests assume the x86_64 behaviour.
func init() { independentReleaseArch = true }

func setIndependentReleaseArch(t *testing.T, published bool) {
	t.Helper()
	old := independentReleaseArch
	independentReleaseArch = published
	t.Cleanup(func() { independentReleaseArch = old })
}

func TestIndependentReleasesSkippedWithoutPackagesForArch(t *testing.T) {
	setIndependentReleaseArch(t, false)
	t.Setenv("RYOKU_HOST_PKGMGR", "pacman")
	old := checkRyoportRelease
	t.Cleanup(func() { checkRyoportRelease = old })
	checkRyoportRelease = func(context.Context) (apprelease.Status, error) {
		t.Fatal("looked for an x86_64 release on another architecture")
		return apprelease.Status{}, nil
	}
	var r statusReport
	addIndependentAppUpdates(&r)
	if r.Available || len(r.Updates) != 0 {
		t.Fatalf("report changed: %+v", r)
	}
}

// The package versions decide, not the commit alone: a repo behind the installed
// package offers nothing, and a rebuild of the same commit is an update.
func TestPackagedStatusComparesVersions(t *testing.T) {
	// Ryoku's tests run with a private PATH, so add pacman's real vercmp to it.
	if _, err := os.Stat("/usr/bin/vercmp"); err != nil {
		t.Skip("needs pacman's vercmp")
	}
	bin := t.TempDir()
	if err := os.Symlink("/usr/bin/vercmp", filepath.Join(bin, "vercmp")); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", bin+":"+os.Getenv("PATH"))
	srv := httptest.NewServer(http.NotFoundHandler())
	t.Cleanup(srv.Close)
	t.Setenv("RYOKU_GITHUB_API", srv.URL)
	t.Setenv("RYOKU_REPO_SLUG", "owner/repo")
	t.Setenv("XDG_CACHE_HOME", t.TempDir())
	for _, tt := range []struct {
		installed, latest string
		want              bool
	}{
		{"1:2.1.0-6", "1:2.1.0-5", false},
		{"1:2.1.0-6", "1:2.1.0-6", false},
		{"1:2.1.0-6", "1:2.1.0.r8547.g5c8db9c-5.11", true},
		{"1:2.1.0.r8547.g5c8db9c-5.11", "1:2.1.0.r8547.g5c8db9c-5.12", true},
	} {
		if r := packagedStatus(tt.installed, tt.latest); r.Available != tt.want {
			t.Errorf("%s -> %s: available = %v, want %v", tt.installed, tt.latest, r.Available, tt.want)
		}
	}
}
