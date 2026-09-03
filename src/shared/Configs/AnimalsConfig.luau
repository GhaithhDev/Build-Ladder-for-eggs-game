local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)

local AnimalsConfig = {}


-- Image is a placeholder (rbxassetid://0) for every entry until real asset
-- ids are filled in - used by AnimalIndex's per-animal cards.
AnimalsConfig.Pets = {

    --GreenFields
    Chicken = {
        MoneyPerSecond = 10,
        HatchesFrom = "Chicken Egg",
        Image = "rbxassetid://0",
    },
    ["Pipi Avocado"] = {
        MoneyPerSecond = 25,
        HatchesFrom = "Pipi Avocado Egg",
        Image = "rbxassetid://0",
    },
    ["Pipi Kiwi"] = {
        MoneyPerSecond = 50,
        HatchesFrom = "Pipi Kiwi Egg",
        Image = "rbxassetid://0",
    },


    --WetLands
    Goose = {
        MoneyPerSecond = 75,
        HatchesFrom = "Goose Egg",
        Image = "rbxassetid://0",
    },
    ["Bombardino Crocodilo"] = {
        MoneyPerSecond = 100,
        HatchesFrom = "Bombardino Crocodilo Egg",
        Image = "rbxassetid://0",
    },
    ["Bombombini Gusini"] = {
        MoneyPerSecond = 130,
        HatchesFrom = "Bombombini Gusini Egg",
        Image = "rbxassetid://0",
    },
    ["Ruota Rana"] = {
        MoneyPerSecond = 130,
        HatchesFrom = "Ruota Rana Egg",
        Image = "rbxassetid://0",
    },
    ["Turtle"] = {
        MoneyPerSecond = 130,
        HatchesFrom = "Turtle Egg",
        Image = "rbxassetid://0",
    },


    --SandLands
    Scorpion = {
        MoneyPerSecond = 50,
        HatchesFrom = "Scorpion Egg",
        Image = "rbxassetid://0",
    },

    --WildWoods
    Tiger = {
        MoneyPerSecond = 200,
        HatchesFrom = "Tiger Egg",
        Image = "rbxassetid://0",
    },

    --LavaLands
    ["Lava Turtle"] = {
        MoneyPerSecond = 200,
        HatchesFrom = "Lava Turtle Egg",
        Image = "rbxassetid://0",
    },
}

-- Reverse lookup built once: which pet a given egg name hatches into.
AnimalsConfig.PetForEgg = {}
for animalName, data in AnimalsConfig.Pets do
	AnimalsConfig.PetForEgg[data.HatchesFrom] = animalName
end

-- Derived, not stored - the egg a pet HatchesFrom already carries a Rarity
-- (EggsConfig.Eggs), so this is the single source of truth instead of a
-- second, hand-synced Rarity field on the pet itself. Used by AnimalIndex to
-- pick which rarity-specific card/stat template to use for an animal.
function AnimalsConfig.GetRarity(animalName: string): string?
	local petConfig = AnimalsConfig.Pets[animalName]
	local eggConfig = petConfig and EggsConfig.Eggs[petConfig.HatchesFrom]
	return eggConfig and eggConfig.Rarity
end

-- Spawned animal's uniform scale = (egg's footprint radius / animal
-- template's own footprint radius) * SCALE_MULTIPLIER - keeps its bounding
-- box close to the egg's at the moment it hatches. 1 = exact parity.
AnimalsConfig.SCALE_MULTIPLIER = 1

-- Wandering: how often (and how quickly) an idle base animal picks a new
-- spot inside its base and walks there. Wander bounds themselves are derived
-- from the base's own bounding box at pick time (see AnimalsService.PickWanderTarget),
-- not a fixed radius here - a bigger/upgraded base naturally gives more room
-- to roam.
AnimalsConfig.WANDER_MAX_ATTEMPTS = 10 -- ground-snap retries per wander target pick
AnimalsConfig.WANDER_INTERVAL_MIN = 2
AnimalsConfig.WANDER_INTERVAL_MAX = 5
AnimalsConfig.WALK_SPEED = 8
AnimalsConfig.THINK_INTERVAL = 0.5
AnimalsConfig.LOCOMOTION_STEP = 0.2
AnimalsConfig.REPATH_DISTANCE = 4
AnimalsConfig.ARRIVE_EPSILON = 1.5


AnimalsConfig.SHOWCASE_SPIN_STEPS = 4
AnimalsConfig.SHOWCASE_SPIN_TIME = 3
AnimalsConfig.SHOWCASE_SPIN_SPEED = 90
-- World-space offset applied to the egg's own center (ExplodeEgg's `center`)
-- to get where the pet actually appears/spins during the showcase - e.g. a
-- positive Y here lifts it higher above where the egg was.
AnimalsConfig.SHOWCASE_SPIN_POSITION_OFFSET = Vector3.new(0, 0, 0)
AnimalsConfig.SHOWCASE_ARC_PEAK_HEIGHT = 5
AnimalsConfig.SHOWCASE_FLIGHT_TIME = 0.6
AnimalsConfig.SHOWCASE_TARGET_OFFSET = Vector3.new(0, 2,0) -- roughly torso height, in front of the player - same idea as EggsConfig.CARRY_OFFSET
AnimalsConfig.SHOWCASE_TRAIL_LIFETIME = 0.35
AnimalsConfig.SHOWCASE_HIGHLIGHT_FILL_TRANSPARENCY = 0.5
AnimalsConfig.SHOWCASE_HIGHLIGHT_OUTLINE_TRANSPARENCY = 0

AnimalsConfig.MONEY_POPUP_LIFETIME = 1 -- seconds the "+$X" popup stays visible before it's destroyed
AnimalsConfig.MONEY_POPUP_RISE_HEIGHT = 9 -- studs it drifts upward (added to the template's own StudsOffset) while fading

return AnimalsConfig
