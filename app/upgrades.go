package app

import "github.com/IT-Kamianets/blockchain-core/upgrade"

// upgrades lists the software upgrades of this chain, one per release that
// changes state. Rehearse every one with blockchain-testing before you
// propose it (see app/upgrades_test.go), and release the binary it needs.
//
// Example, for a release that adds a module:
//
//	reg.MustAdd(upgrade.Upgrade{
//		Name:    "v1.1.0",
//		Handler: upgrade.Migrate(app.ModuleManager, app.Configurator()),
//		Store:   &storetypes.StoreUpgrades{Added: []string{"newmodule"}},
//	})
func (app *App) upgrades() *upgrade.Registry {
	reg := upgrade.NewRegistry()
	return reg
}

// registerUpgrades installs the upgrade handlers and, at the height of a
// scheduled upgrade that changes stores, the store loader. It runs before the
// app loads its state.
func (app *App) registerUpgrades() {
	reg := app.upgrades()
	reg.Register(app.UpgradeKeeper)
	loader, ok, err := reg.StoreLoader(app.UpgradeKeeper)
	if err != nil {
		panic(err)
	}
	if ok {
		app.SetStoreLoader(loader)
	}
}
