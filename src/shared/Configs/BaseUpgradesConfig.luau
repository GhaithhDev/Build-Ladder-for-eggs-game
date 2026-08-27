local BaseUpgradesConfig = {}

BaseUpgradesConfig.MAX_LEVEL = 15 -- matches ServerAssets.Plots.PlotLevel1..15

-- UpgradeCost = Cash cost to upgrade INTO that level (level 1 has none - it's
-- the starting level). AnimalCapacity = max entries PlayerData.BaseAnimals
-- can hold at that level (enforced in AnimalsService.ValidatePlaceAnimal).
-- Tunable placeholders, not final balance.
BaseUpgradesConfig.Levels = {
	[1] = { AnimalCapacity = 5 },
	[2] = { UpgradeCost = 5000, AnimalCapacity = 8 },
	[3] = { UpgradeCost = 12000, AnimalCapacity = 9 },
	[4] = { UpgradeCost = 25000, AnimalCapacity = 10 },
	[5] = { UpgradeCost = 50000, AnimalCapacity = 11 },
	[6] = { UpgradeCost = 100000, AnimalCapacity = 13 },
	[7] = { UpgradeCost = 200000, AnimalCapacity = 14 },
	[8] = { UpgradeCost = 400000, AnimalCapacity = 15 },
	[9] = { UpgradeCost = 800000, AnimalCapacity = 16 },
	[10] = { UpgradeCost = 1600000, AnimalCapacity = 17 },
	[11] = { UpgradeCost = 3200000, AnimalCapacity = 18 },
	[12] = { UpgradeCost = 6400000, AnimalCapacity = 19 },
	[13] = { UpgradeCost = 12800000, AnimalCapacity = 20 },
	[14] = { UpgradeCost = 25600000, AnimalCapacity = 22 },
	[15] = { UpgradeCost = 51200000, AnimalCapacity = 24 },
}

return BaseUpgradesConfig
