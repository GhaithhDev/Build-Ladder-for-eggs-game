local BigNumber = require(game.ReplicatedStorage.Shared.Modules.BigNumber)

local Template = {
	Cash = BigNumber.New( 0),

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

	-- Same "" sentinel: BatsConfig.Resolve turns it into BatsConfig.DEFAULT_BAT,
	-- so a player with nothing equipped is holding the Normal Bat.
	EquippedBat = "",

	DiscoveredAnimals = {},
	ClaimedIndexRewards = {},

	TutorialCompleted = false
}

return Template
