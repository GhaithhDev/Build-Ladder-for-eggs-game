local BigNumber = require(game.ReplicatedStorage.Shared.Modules.BigNumber)

local Template = {
	Cash = BigNumber.New( 100_000_000),

	InventoryEggs = {},
	GrowingEggs = {},
	InventoryAnimals = {},
	BaseAnimals = {},

	TreadmillLevel = 1,
	BaseLevel = 1,

	Speed = 1,

	OwnedPasses = {},

	-- "" means nothing equipped - the sentinel TrailsConfig/AurasConfig's
	-- GetMultiplierForEquipped already treats as a 1x multiplier.
	EquippedTrail = "",
	EquippedAura = "",

	DiscoveredAnimals = {},
	ClaimedIndexRewards = {},
}

return Template
