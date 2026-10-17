--[[
	TreesConfig

	Everything about trees and the axe that chops them. Trees are spawned and
	tracked purely on each client (TreeController): one tree per TreePosition part
	under Workspace.Functional.TreeSpawnLocations.Level{N}, built from the stage
	models under ReplicatedStorage.Shared.Assets.Trees.Type{T}.Level{N}["1".."4"].
	The level says how tough the tree is and what it pays; the type is the look it
	wears, picked per spawn part from its TreeType attribute - two types of the
	same level stand side by side in one folder and are worth exactly the same. A
	tree exists exactly while its TreePosition part is streamed in on that client -
	it streams out, the tree and its state are dropped; it streams back in, a fresh
	full-health tree spawns.

	The axe half (AxeController + the Tree* effect modules) is a port of the
	"mining system" place, so the Swing / Highlight / Bounce / StageSwap / Break /
	Respawn / Shake / Sounds sections below are that system's Config with rocks
	swapped for trees. Every number is safe to tweak while testing.

	The helper functions at the bottom are the numbers the client and the server
	(TreesService, which validates swings and grants wood) have to agree on.
]]

local TreesConfig = {}

-- Path under Workspace to the folder holding one Level{N} folder per tree level;
-- every BasePart child of a level folder is a spawn point. There can be more than
-- one folder of a given name - they're read as instances, not looked up by name.
TreesConfig.SpawnLocationsPath = { "Functional", "TreeSpawnLocations" }

-- The VIP grove: a flat folder of marker parts (no Level{N} sub-folders), every
-- BasePart child spawning one TreesConfig.Levels.VIP tree. The markers carry an
-- Area attribute copied from EggGuardsSpawnPositions; nothing reads it - a VIP
-- tree is the same tree in every area. They carry no TreeType either: VIP names
-- its type in the Levels entry below (AssetsType) rather than per marker.
TreesConfig.VIPSpawnLocationsPath = { "Functional", "VIPTreeLocations" }

-- Nudge on the sign a level's Billboard hangs (only Levels.VIP has one). Its base
-- position is the axe's impact point before HitVFX.ImpactOffset - the trunk's X
-- and Z, the model's top Y - which puts the bottom edge of the sign level with the
-- highest leaf; the Y here lifts it clear of the canopy. World space, so it stays
-- put however the tree is rotated, and it rides the top down through every stage.
TreesConfig.VIPGuiOffset = Vector3.new(0, 3, 0)

-- Path under ReplicatedStorage.Shared.Assets to the folder holding one Type{T}
-- folder per tree look, each holding one Level{N} folder per tree level, each with
-- stage Models named "1", "2", ... The highest number is the pristine tree; "1" is
-- the last stump before it breaks. Every Type folder is expected to carry the same
-- Level{N} folders, since a level's spawn parts are free to ask for any type.
TreesConfig.AssetsPath = { "Trees" }

-- Attribute on each TreeSpawnLocations marker part naming the look its tree wears:
-- a number T, cloned from the Assets.Trees.Type{T} folder. Purely visual - Health
-- and Wood come from the level, so two types of one level are worth the same.
TreesConfig.TypeAttribute = "TreeType"

-- The type used when a marker part has no TypeAttribute, or names a Type folder
-- that doesn't exist. Both cases are authoring mistakes and warn, but still spawn
-- a tree: a hole in the forest is worse than the wrong-looking tree (the tutorial
-- points a new player at the nearest one it can find).
TreesConfig.DefaultType = 1

-- Name of the client-only Workspace folder the local tree clones live in.
TreesConfig.ClientFolderName = "ClientTrees"

-- Blank the TreePosition marker parts locally once trees exist. They stay
-- visible in Studio's edit view for authoring - this only ever runs on the client.
TreesConfig.HideSpawnParts = true

export type Level = {
	Health: number, -- one landed axe hit takes Axe.Damage off it
	Wood: number, -- what the server grants when it's chopped all the way down
	-- Set together to gate the level behind a pass: the
	-- MonetizationConfig.GamePasses category and key to check ownership of.
	PassCategory: string?,
	PassId: string?,
	Assets: string?, -- Shared.Assets.Trees.Type{T} level folder to clone stages from (default: this level's own name)
	-- Type folder to clone stages from, for a level whose spawn parts carry no
	-- TypeAttribute (only VIP, whose grove is flat). nil = read it off each part.
	AssetsType: number?,
	Outline: { Color: Color3, Transparency: number }?, -- permanent outline; nil = only the aiming one
	-- Name of a Shared.Assets.BillBoards child, cloned above every tree of this
	-- level (nil = no sign). See TreeController.AddBillboard for where it hangs.
	Billboard: string?,
}

-- Per level: the numbers a tree of it is worth. Keys are the level folder names,
-- shared by the spawn-location folders and the folders inside every Assets.Trees
-- Type{T} (bar VIP, which has its own flat spawn folder and borrows another
-- level's models). Nothing here is per type - the type is a look. Wood per Health
-- rises with level (0.10 -> 0.14), so bigger trees - and the better axe that
-- makes them quick - are worth it; a Level4 fills most late capacities.
TreesConfig.Levels = {
	Level1 = { Health = 100, Wood = 10 },
	Level2 = { Health = 250, Wood = 30 },
	Level3 = { Health = 600, Wood = 80 },
	Level4 = { Health = 1400, Wood = 200 },

	-- The VIP grove (VIPSpawnLocationsPath): one tree standing in each area,
	-- choppable only by owners of the VIP pass. Small and quick on purpose - its
	-- draw is a 8-Wood top-up where the player already is, no walk back across
	-- the border, rather than a bigger payout than Level4 (2.0 Wood per landed
	-- swing against Level4's 1.4).
	VIP = {
		Health = 150,
		Wood = 8,
		-- Gate: MonetizationConfig.GamePasses[PassCategory][PassId]. The client
		-- refuses the swing and prompts the purchase (VIPController); TreesService
		-- checks it again before paying, since trees are client-authoritative. Any
		-- future level setting these two is gated the same way for free.
		PassCategory = "Passes",
		PassId = "VIP",
		-- Which Shared.Assets.Trees folder the stage models are cloned from, when
		-- it isn't a folder of this level's own name: Type2's Level4 for now.
		-- Named here rather than read off the markers, since the flat VIP grove
		-- carries no TypeAttribute. Author Shared.Assets.Trees.Type{T}.VIP and
		-- change these two.
		Assets = "Level4",
		AssetsType = 2,
		-- Outline worn all the time, so a VIP tree reads as special from across the
		-- area (and the colour the aiming outline takes on it). The Level{N} entries
		-- have none: they only light up while the axe is aimed at them, in
		-- TreesConfig.Highlight's colour.
		Outline = { Color = Color3.fromRGB(255, 196, 54), Transparency = 0.35 },
		-- The sign over it, so the grove reads as VIP from further out than the
		-- gold outline carries - and says why the axe bounces off, for a player
		-- who doesn't own the pass.
		Billboard = "VIP",
	},
} :: { [string]: Level }

-- Seconds a fully broken tree stays gone before it grows back (only while its
-- spawn part is still streamed in - streaming out throws the timer away).
TreesConfig.RespawnTime = 60

TreesConfig.Axe = {
	-- Name every axe Tool is handed out under. The models live in
	-- ReplicatedStorage.Shared.Assets.Axes (one per AxesConfig.Items id) and
	-- AxesService clones the equipped one into the player's Backpack, renamed to
	-- this and tagged with an "AxeId" attribute.
	ToolName = "Axe",
	-- Fallbacks for when the held axe can't be read (no AxeId on the Tool). Normally
	-- AxesConfig.Items[<AxeId>].Damage / .Cooldown win.
	Damage = 10, -- health taken off a tree per landed swing
	Cooldown = 0.5, -- seconds between swings
	Range = 15, -- studs from your character to the tree's surface (at most 60)
	HoldToSwing = true, -- keep swinging while the click / tap / trigger is held down
	-- Keyboard shortcut for the HUD's Auto Swing toggle, alongside clicking the
	-- icon itself. Must match the "[F]" the icon's Shortcut label is authored
	-- with in Studio (HUD.AutoSwing.FreePos.Shortcut). Not R: that rides a pet
	-- (MountConfig.RIDE_KEY).
	AutoSwingKey = Enum.KeyCode.F,
}

TreesConfig.Swing = {
	Enabled = true,
	-- The built-in swing moves only the right arm (never the head or torso) and needs no upload.
	WindUp = 0.15, -- seconds lifting the axe back over the shoulder
	Strike = 0.08, -- seconds chopping down; the tree is hit when this ends
	Recover = 0.25, -- seconds bouncing off the tree and settling back

	-- Or use your own uploaded animation instead. Uploaded animations only play in games
	-- owned by whoever uploaded them.
	AnimationId = "rbxassetid://79542385645488",
	Speed = 1, -- playback speed of AnimationId
	HitDelay = 0.2, -- with AnimationId: seconds from click to the tree being hit
	-- With AnimationId: the clip's length in seconds at Speed 1. Only used for the first
	-- swing or two after joining, before the clip has resolved and the track can report its
	-- own Length; set it to the clip's actual length. A swing has to finish before the axe's
	-- cooldown starts counting (AxeSwing.SwingLength / AxeController.CooldownOf).
	AnimationLength = 0.2333,
}

TreesConfig.Highlight = {
	Enabled = true,
	Color = Color3.fromRGB(255, 255, 255),
	InRange = 0.35, -- outline transparency while you're close enough to hit (1 = only show it on hits)
	FadeTime = 0.18, -- seconds to fade the outline in and out
	HitFill = 0.55, -- white flash on hit (0 = solid white, 1 = no flash)
	HitTime = 0.3, -- seconds the flash takes to fade
}

TreesConfig.Bounce = {
	Enabled = true,
	Squash = 0.14, -- how much it squishes down (0.14 = 14% shorter), then springs back up
	Tilt = 6, -- degrees it leans away from you
	Frequency = 3.4, -- wobbles per second
	Damping = 0.3, -- 0..1, lower = jigglier and longer
}

-- A stage swap: the old model is replaced by the next smaller one (4 -> 3 -> 2 -> 1).
TreesConfig.StageSwap = {
	Enabled = true, -- false = the models still swap, just without the pop-in animation
	Puff = 0.14, -- unused by trees (kept so TreeBounce.Shrink still works if it's ever wanted)
	PuffTime = 0.09,
	SettleTime = 0.5,
	Twist = 18, -- degrees the new model twists as it pops in, then wobbles back
	Flash = 0.2, -- white flash (0 = solid white, 1 = none); brighter than a normal hit
	Chips = 7, -- little wood chips that pop off the old model (0 = none)
	ChipSize = 0.07, -- chip size, as a fraction of the tree's width
}

TreesConfig.Break = {
	Enabled = true, -- false = the last stump just vanishes
	-- squish and shiver, pop up big and white, then spin down into nothing
	Duration = 0.55, -- seconds from the last hit landing until it's gone
	Spin = 160, -- degrees it spins while it poofs away
	Puffs = 10, -- soft little puffs that swirl out around its base, then melt away (0 = none)
	PuffSize = 0.16, -- puff size, as a fraction of the tree's width (growing back uses this too)
	PuffTransparency = 0.4, -- 0 = solid white, 1 = invisible (growing back uses this too)
	Chips = 12, -- wood chips (0 = none)
}

TreesConfig.Respawn = {
	Enabled = true, -- false = it just reappears
	-- Puffs above 0: little puffs spiral in to where the tree was, then it pops up where they meet
	Gather = 0.3, -- seconds the puffs spiral in before the tree pops up (skipped when Puffs is 0)
	Puffs = 0, -- puffs that spiral in (0 = none)
	PopPuffs = 0, -- tiny puffs that pop out as it appears (0 = none)
	GrowTime = 0.6, -- seconds growing back up from nothing, with a springy overshoot
	Twist = 14, -- degrees it twists as it pops up, then wobbles back
	Glow = 0.45, -- soft white glow as it appears, fading away (0 = solid white, 1 = none)
}

TreesConfig.Shake = {
	Enabled = true,
	-- Preset names from Shared.Packages.CameraShakePresets, keyed by what the hit did.
	Hit = "PickaxeHit", -- a normal swing landing
	StageSwap = "HardHit", -- the hit that knocked the tree down a stage
	Break = "RockBreak", -- the hit that chopped it all the way down
}

-- Particle burst where the axe head meets the trunk (ReplicatedStorage.Shared.Assets.VFX.AxeHit,
-- an Attachment of ParticleEmitters; each emits its EmitCount attribute after EmitDelay
-- seconds). Only your own hits play it - other players' swings are animation-only.
TreesConfig.HitVFX = {
	Enabled = true,
	-- EmitCount multipliers keyed by what the hit did (like Shake's presets)
	Scale = {
		Hit = 1, -- a normal swing landing
		StageSwap = 1.6, -- the hit that knocked the tree down a stage
		Break = 2.2, -- the hit that chopped it all the way down
	},
	Jitter = 0.2, -- each hit's counts vary by up to this fraction, so holding the button doesn't loop
	-- Colour by the held axe: the Assets.Gradients[<AxesConfig Rarity>] gradient's first
	-- colour, drifting Fade of the way to its second over each particle's life (0 = flat).
	-- Common's white leaves the artist's colours alone. An emitter with a NoTint attribute
	-- keeps its own colour.
	Tint = { Enabled = true, Fade = 0.35 },
	ImpactOffset = Vector3.new(0,-4,0)
}

-- All played as local, non-positional cues through SoundController.PlayLocalSound (like
-- the UI sounds): full volume wherever the camera is, scaled by the Settings SFX slider.
-- Only your own chopping is heard - other players' swings are silent on your device.
TreesConfig.Sounds = {
	Enabled = true,
	Volume = 1, -- every tree sound at once (the TreeSounds SoundGroup in SoundService)
	PitchVariation = 0.06, -- each hit and swing sounds a little higher or lower than the last

	-- Id can be "rbxassetid://123" or just the number. Ids = { ... } picks one at random.
	-- These are the mining system's ids; audio only plays in games its owner allows it
	-- in (Creator Dashboard > audio > permissions), so swap any that stay silent here.
	Swing = { Id = "138283030240531", Volume = 0.5 }, -- swinging the axe
	Hit = { Ids = {"9113502506", "86043432719999" }, Volume = 0.7 }, -- the axe landing on wood
	StageSwap = { Id = "9120826936", Volume = 0.7 }, -- chips popping off as the tree drops a stage
	LastHit = { Id = "9125407239", Volume = 0.8 }, -- the hit that breaks it (plays instead of Hit)
	Break = { Id = "9125640290", Volume = 0.8 }, -- the tree bursting
	Respawn = { Id = "", Volume = 0.6 }, -- the tree growing back
	-- Speed above 1 plays a sound faster (and a little higher), below 1 slower and deeper
	Equip = { Id = "112761559587899", Volume = 0.35, Speed = 1.2 }, -- taking the axe out
	-- putting it away: the same sound, a touch slower than Equip, softer and a little muffled
	Unequip = { Id = "112761559587899", Volume = 0.28, Speed = 1.05, Muffle = true },
}

TreesConfig.Server = {
	RelayDistance = 400, -- studs; players further from the swinger than this don't see the swing
}

------------------------------------------------------------------------
-- Numbers the client and the server have to agree on (mining's Rules)
------------------------------------------------------------------------

-- The Shared.Assets.Trees folder a TypeAttribute value names. A formatter rather
-- than a list of the types that exist, so authoring a Type3 folder and pointing
-- some spawn parts at it needs no code change here.
function TreesConfig.TypeFolderName(treeType: number): string
	return `Type{treeType}`
end

-- Seconds from the click until the axe lands on the tree.
function TreesConfig.ImpactTime(): number
	local cfg = TreesConfig.Swing
	if cfg.Enabled and cfg.AnimationId == "" then
		return math.max(cfg.WindUp, 0.01) + math.max(cfg.Strike, 0.01)
	end
	return cfg.HitDelay
end

local MAX_RANGE = 60 -- studs; a bigger reach would mean a huge area search every frame

-- How far the axe reaches, from the character to a tree's surface.
function TreesConfig.Range(): number
	return math.clamp(TreesConfig.Axe.Range, 0, MAX_RANGE)
end

-- Seconds between swings for an axe with this cooldown (TreesConfig.Axe.Cooldown
-- when not given), never less than a sliver so rate limits stay sane.
function TreesConfig.Cooldown(cooldown: number?): number
	return math.max(cooldown or TreesConfig.Axe.Cooldown, 0.05)
end

-- When the break animation reaches each beat, in seconds from its start:
-- charge (squish and shiver) ends, pop (stretch up big and white) ends, poof (spin away) ends.
function TreesConfig.BreakTimes(): (number, number, number)
	local duration = math.max(TreesConfig.Break.Duration, 0.2)
	return duration * 0.22, duration * 0.44, duration
end

-- Landed swings it takes to chop a tree of this level all the way down with an
-- axe that does `damage` per swing (TreesConfig.Axe.Damage when not given).
function TreesConfig.HitsToBreak(levelName: string, damage: number?): number
	local level = TreesConfig.Levels[levelName]
	if not level then
		return math.huge
	end
	return math.max(math.ceil(level.Health / math.max(damage or TreesConfig.Axe.Damage, 1)), 1)
end

-- Which stage model (1 = last stump .. stages = pristine) a tree with this much
-- health left shows. With 4 stages: 100%..>75% -> 4, 75%..>50% -> 3, 50%..>25% -> 2,
-- 25%..>0 -> 1. At 0 or below the tree is broken, not staged - callers check that first.
function TreesConfig.StageFor(health: number, maxHealth: number, stages: number): number
	return math.clamp(math.ceil(health / maxHealth * stages), 1, stages)
end

return TreesConfig
