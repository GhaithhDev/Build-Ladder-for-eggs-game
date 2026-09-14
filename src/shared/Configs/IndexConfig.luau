local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)

local IndexConfig = {}

-- Cash/Speed granted once per animal, claimable after it's been discovered.
-- Derived from the animal's MoneyPerSecond so a new animal needs no entry
-- here: Chicken (10/s) pays 10,000 cash / 1,000 speed, Kraken (25,000/s)
-- pays 25M / 2.5M.
IndexConfig.CASH_PER_MPS = 1_000
IndexConfig.SPEED_PER_MPS = 100

function IndexConfig.GetAnimalReward(animalName: string): { Cash: number, Speed: number }?
	local moneyPerSecond = AnimalsConfig.GetMoneyPerSecond(animalName)
	if not moneyPerSecond then
		return nil
	end
	return {
		Cash = moneyPerSecond * IndexConfig.CASH_PER_MPS,
		Speed = moneyPerSecond * IndexConfig.SPEED_PER_MPS,
	}
end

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
	AncientLands = "AncientLands"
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
