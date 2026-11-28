package app

import (
	"testing"

	"golang.org/x/mod/semver"
)

// Every registered upgrade has a semantic version name, and the newest one is
// the version this binary is released as. Rehearse the migrations of a new
// upgrade with blockchain-testing (chaintest.RehearseUpgrade) next to the
// module code it migrates, before the governance proposal.
func TestUpgradesAreValid(t *testing.T) {
	reg := (&App{}).upgrades()
	for _, name := range reg.Names() {
		if !semver.IsValid(name) {
			t.Errorf("upgrade %q is not a semantic version such as v1.2.0", name)
		}
	}
	if latest := reg.Latest(); latest != "" && semver.Compare(latest, "v0.1.0") <= 0 {
		t.Errorf("the first upgrade must come after the launch version v0.1.0, got %s", latest)
	}
}
