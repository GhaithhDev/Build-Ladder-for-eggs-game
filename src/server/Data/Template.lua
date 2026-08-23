local BigNumber = require(game.ReplicatedStorage.Shared.Modules.BigNumber)

local Template = {
	Cash = BigNumber.Zero(),
	PlotUpgrade = 1,
	
	InventoryEggs = {},
	GrowingEggs = {},
	InventoryAnimals = {},
	BaseAnimals = {}
}

return Template
