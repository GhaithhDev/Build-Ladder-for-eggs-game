local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)

local IndexConfig = {}

-- Cash/Speed granted once, the first time every animal that can hatch from
-- this biome's egg pool has been discovered. Keyed by EggsConfig's canonical
-- area names (EggsConfig.AreaOrder), not the GUI's button names.
IndexConfig.RewardsPerBiome = {
	GreenFields = { Cash = 10_000, Speed = 50 },
	WetLands = { Cash = 50_000, Speed = 150 },
	SandLands = { Cash = 150_000, Speed = 300 },
	WildWoods = { Cash = 500_000, Speed = 600 },
	FrozenLands = { Cash = 2_000_000, Speed = 1_000 },
	LavaLands = { Cash = 10_000_000, Speed = 5_000_000 },
	OceanDepths = { Cash = 200_000_000, Speed = 5_000_000_000 },
}

-- AnimalIndex.Biomes.BiomesList's button names don't all match
-- EggsConfig.AreaOrder's keys casing-for-casing ("Wetlands" button vs
-- "WetLands" key) - this is the one translation point, so nothing else in
-- the codebase has to special-case it.
IndexConfig.BiomeButtonToArea = {
	GreenFields = "GreenFields",
	Wetlands = "WetLands",
	SandLands = "SandLands",
	WildWoods = "WildWoods",
	FrozenLands = "FrozenLands",
	LavaLands = "LavaLands",
	OceanDepths = "OceanDepths",
}

-- Dedup'd animal list for a biome, derived from its egg pool - the single
-- place both server (completion/reward checks) and client (populating
-- Content) resolve "what animals live here".
function IndexConfig.GetAnimalsForArea(area: string): { string }
	local pool = EggsConfig.EggsPerArea[area]
	if not pool then
		return {}
	end

	local animals, seen = {}, {}
	for _, entry in pool do
		local animalName = AnimalsConfig.PetForEgg[entry.Name]
		if animalName and not seen[animalName] then
			seen[animalName] = true
			table.insert(animals, animalName)
		end
	end
	return animals
end

return IndexConfig
