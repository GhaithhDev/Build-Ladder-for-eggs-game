local EggsConfig = {}

EggsConfig.Eggs = {

	--GreenFields
	["Chicken Egg"] = {
		ScaleRange = { Min = 1, Max = 3 },
		Rarity = "Common",
		GrowTime = 15,
	},
	["Pipi Avocado Egg"] = {
		ScaleRange = { Min = 1, Max = 2 },
		Rarity = "Common",
		GrowTime = 20,
	},
	["Pipi Kiwi Egg"] = {
		ScaleRange = { Min = 1, Max = 4 },
		Rarity = "Common",
		GrowTime = 25,
	},
	
	--WetLands
	["Goose Egg"] = {
		ScaleRange = { Min = 1, Max = 3 },
		Rarity = "UnCommon",
		GrowTime = 40,
	},
	["Bombardino Crocodilo Egg"] = {
		ScaleRange = { Min = 1, Max = 4 },
		Rarity = "UnCommon",
		GrowTime = 45,
	},
	["Bombombini Gusini Egg"] = {
		ScaleRange = { Min = 1, Max = 5 },
		Rarity = "UnCommon",
		GrowTime = 50,
	},
	["Ruota Rana Egg"] = {
		ScaleRange = { Min = 1, Max = 5.5 },
		Rarity = "UnCommon",
		GrowTime = 60,
	},
	["Turtle Egg"] = {
		ScaleRange = { Min = 1, Max = 6 },
		Rarity = "UnCommon",
		GrowTime = 70,
	},

	--SandLands
	["Scorpion Egg"] = {
		ScaleRange = { Min = 3, Max = 5 },
		Rarity = "Rare",
		GrowTime = 45,
	},
}

EggsConfig.EggsInEachArea = 5
EggsConfig.EggsPerArea = {
	GreenFields = {
		{ Name = "Chicken Egg", Chance = 1 },
		{ Name = "Pipi Avocado Egg", Chance = 0.8 },
		{ Name = "Pipi Kiwi Egg", Chance = .6 },
	},

	WetLands = {
		{ Name = "Goose Egg", Chance = 1 },
		{ Name = "Bombardino Crocodilo Egg", Chance = 1 },
		{ Name = "Bombombini Gusini Egg", Chance = 1 },
		{ Name = "Ruota Rana Egg", Chance = 1 },
		{ Name = "Turtle Egg", Chance = 1 },
	},

	SandLands = {
		{ Name = "Scorpion Egg", Chance = 0.3 },
	},

	WildWoods = {},

	FrozenLands = {},

	LavaLands = {},
}

-- Order matters: closest-to-spawn area first. Drives AreaEggsService.GetAreaAtPosition's
-- boundary walk (workspace.Functional.AreaEndAt) - must mirror the real world layout.
EggsConfig.AreaOrder = { "GreenFields", "WetLands", "SandLands" }

-- How much bigger a nest's visible horizontal size is than the egg it holds
EggsConfig.NEST_SCALE_MULTIPLIER = 1.25

-- Fraction of picked EggScale a "not yet grown" egg visually renders at -
-- nest, dropped, carried, backpack Tool, and freshly-placed-in-base all start
-- here; only a placed egg growing in a base climbs from this up to 1.0 (see
-- GrowingEggsConfig).
EggsConfig.BABY_SCALE_FRACTION = 0.4

-- Gap (studs) left between two touching nests' footprints - every egg is placed
-- touching another egg by this much, so the group always reads as one cluster
EggsConfig.EGG_PLACEMENT_PADDING = 0.5

-- How many times we retry a random anchor/angle before giving up and skipping the egg
EggsConfig.EGG_PLACEMENT_MAX_ATTEMPTS = 20

-- Carrying
EggsConfig.CARRY_PROMPT_ACTION_TEXT = "Carry"
EggsConfig.CARRY_PROMPT_HOLD_DURATION = 0.5
EggsConfig.CARRY_PROMPT_MAX_DISTANCE = 8
EggsConfig.CARRY_OFFSET = Vector3.new(0, 3, -3) -- carried egg's position relative to the rig's HumanoidRootPart
EggsConfig.DropOffset = 3 -- how much studs away the egg will be from player

-- Chance values are relative weights, not independent probabilities - an egg
-- with Chance = 1 isn't picked every time, it's picked proportionally to its
-- share of the pool's total weight (e.g. GreenFields' 1/0.8/0.6 weights give
-- Chicken/Avocado/Kiwi eggs roughly 42%/33%/25% each). The roll has to be
-- scaled by that total, not left in [0, 1), or the first entry alone can
-- exceed the roll's range and get picked every single time.
function EggsConfig.GetRandomEgg(area: string): (string, number)
	local pool = EggsConfig.EggsPerArea[area]
	assert(pool, `No egg pool configured for area "{area}"`)

	local totalWeight = 0
	for _, entry in pool do
		totalWeight += entry.Chance
	end

	local roll = math.random() * totalWeight
	local cumulative = 0
	for _, entry in pool do
		cumulative += entry.Chance
		if roll <= cumulative then
			local scaleRange = EggsConfig.Eggs[entry.Name].ScaleRange
			return entry.Name, scaleRange.Min + math.random() * (scaleRange.Max - scaleRange.Min)
		end
	end

	local fallback = pool[#pool]
	local scaleRange = EggsConfig.Eggs[fallback.Name].ScaleRange
	return fallback.Name, scaleRange.Min + math.random() * (scaleRange.Max - scaleRange.Min)
end

return EggsConfig
