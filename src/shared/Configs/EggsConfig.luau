local EggsConfig = {}

EggsConfig.Eggs = {

	--GreenFields
	["Chicken Egg"] = {
		Rarity = "Common",
		GrowTime = 15,
	},
	["Pipi Avocado Egg"] = {
		Rarity = "Common",
		GrowTime = 20,
	},
	["Pipi Kiwi Egg"] = {
		Rarity = "Common",
		GrowTime = 25,
	},

	--WetLands
	["Goose Egg"] = {
		Rarity = "UnCommon",
		GrowTime = 40,
	},
	["Bombardino Crocodilo Egg"] = {
		Rarity = "UnCommon",
		GrowTime = 45,
	},
	["Bombombini Gusini Egg"] = {
		Rarity = "UnCommon",
		GrowTime = 50,
	},
	["Ruota Rana Egg"] = {
		Rarity = "UnCommon",
		GrowTime = 60,
	},
	["Turtle Egg"] = {
		Rarity = "UnCommon",
		GrowTime = 70,
	},

	--SandLands
	["Scorpion Egg"] = {
		Rarity = "Rare",
		GrowTime = 45,
	},

	--WildWoods
	["Tiger Egg"] = {
		Rarity = "Epic",
		GrowTime = 100,
	},

	--FrozenLands
	["Yeti Egg"] = {
		Rarity = "Legendary",
		GrowTime = 150,
	},

	--LavaLands
	["Lava Turtle Egg"] = {
		Rarity = "Mythic",
		GrowTime = 200,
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

	WildWoods = {
		{ Name = "Tiger Egg", Chance = 1 },
	},

	FrozenLands = {
		{ Name = "Yeti Egg", Chance = 1 },
	},

	LavaLands = { 
		{ Name = "Lava Turtle Egg", Chance = 1 },
	},
}

-- Order matters: closest-to-spawn area first. Drives AreaEggsService.GetAreaAtPosition's
-- boundary walk (workspace.Functional.AreaEndAt) - must mirror the real world layout.
EggsConfig.AreaOrder = { "GreenFields", "WetLands", "SandLands", "WildWoods", "FrozenLands", "LavaLands"  }

-- Shared global scale-roll curve every egg's scale is rolled directly on - one
-- difficulty curve and one luck knob for every egg, no per-egg range to tune.
EggsConfig.GLOBAL_SCALE_MIN = 1
EggsConfig.GLOBAL_SCALE_MAX = 100

-- Chance of climbing to the next whole-unit step before finally settling on a
-- value, at 1x luck. Lower = harder to reach high rolls even before luck.
EggsConfig.SCALE_ROLL_BASE_CONTINUE_CHANCE = 0.5

-- Dampens how fast a luck multiplier raises the per-step continue chance
-- (applied to luckMultiplier as an exponent before it scales the odds) - lower
-- means luck needs much bigger multipliers to approach a guaranteed climb.
EggsConfig.SCALE_ROLL_LUCK_EXPONENT = 0.5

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

-- Climbs GLOBAL_SCALE_MIN..GLOBAL_SCALE_MAX one whole-unit step at a time - each
-- step has a chance to keep climbing before finally picking a continuous value
-- inside wherever it stopped, so higher rolls are geometrically rarer than lower
-- ones. luckMultiplier (optional, defaults to no bonus) raises the per-step
-- continue chance via an odds multiplier, so it can never mathematically exceed
-- 100% no matter how large the multiplier is.
function EggsConfig.RollGlobalScalePercent(luckMultiplier: number?): number
	local continueChance = EggsConfig.SCALE_ROLL_BASE_CONTINUE_CHANCE
	if luckMultiplier and luckMultiplier ~= 1 then
		local odds = continueChance / (1 - continueChance)
		local luckedOdds = odds * (luckMultiplier ^ EggsConfig.SCALE_ROLL_LUCK_EXPONENT)
		continueChance = luckedOdds / (1 + luckedOdds)
	end

	local min, max = EggsConfig.GLOBAL_SCALE_MIN, EggsConfig.GLOBAL_SCALE_MAX
	local currentUpper = min + 1
	while currentUpper < max and math.random() < continueChance do
		currentUpper += 1
	end

	return min + math.random() * (currentUpper - min)
end

-- Chance values are relative weights, not independent probabilities - an egg
-- with Chance = 1 isn't picked every time, it's picked proportionally to its
-- share of the pool's total weight (e.g. GreenFields' 1/0.8/0.6 weights give
-- Chicken/Avocado/Kiwi eggs roughly 42%/33%/25% each). The roll has to be
-- scaled by that total, not left in [0, 1), or the first entry alone can
-- exceed the roll's range and get picked every single time.
function EggsConfig.GetRandomEgg(area: string, luckMultiplier: number?): (string, number)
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
			local chosenScale = EggsConfig.RollGlobalScalePercent(luckMultiplier)
			--print(`Chosen scale {chosenScale}`)
			return entry.Name, chosenScale
		end
	end

	local fallback = pool[#pool]
	local chosenScale = EggsConfig.RollGlobalScalePercent(luckMultiplier)
	--print(`Chosen scale {chosenScale}`)
	return fallback.Name, chosenScale
end

return EggsConfig
