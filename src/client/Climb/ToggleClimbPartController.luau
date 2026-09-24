--[[
	ToggleClimbPartController

	The single place that flips a generated climb tile between "unbuilt" and
	"built". A tile is one whole ClimbPart clone (see ClimbGenerationController);
	its PrimaryPart is the climb hitbox tagged Tags.ClimbPart.

	Unbuilt: the hitbox carries ClimbConfig.ClimbableAttribute = false, so
	ClimbController.CheckHitbox ignores it, and every authored-visible part sits at
	BuildLadderConfig.GhostTransparency.
	Built: attribute = true and every visible part is back at its authored
	transparency, which is remembered in an OriginalTransparency attribute the
	first time the tile is seen (same trick as ClimbMovement's OriginalCollide).

	Pure state - no animation lives here, only the BuildLadderConfig.Sounds.Build
	cue on the unbuilt -> built flip (throttled by BuildMinInterval, since one
	proximity scan can build a whole column). ClimbGenerationController calls
	SetClimbable(tile, false) as it places each tile, BuildLadderController plays
	its fly-in and calls SetClimbable(tile, true), reverts single tiles with
	SetClimbable(tile, false) once their TileLifetime runs out, and calls
	ResetAll when the player escapes into Bases with eggs so the next trip
	starts from a bare wall. The hitbox -> tile registry exists because those callers hold
	different ends of the tile: generation has the Model, the proximity scan
	only ever gets the hitbox back from a spatial query, and the reset needs
	every tile at once.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

--//Configs
local BuildLadderConfig = require(ReplicatedStorage.Shared.Configs.BuildLadderConfig)
local ClimbConfig = require(ReplicatedStorage.Shared.Configs.ClimbConfig)

--//Controllers
local SoundController = require(script.Parent.Parent.Sound.SoundController)

local ORIGINAL_TRANSPARENCY_ATTRIBUTE = "OriginalTransparency"

--//Cache
local tiles: { [BasePart]: Model } = {} -- hitbox -> the tile Model it belongs to
local lastBuildSound = 0

local ToggleClimbPartController = {}

local function PlayBuildSound()
	local name = BuildLadderConfig.Sounds.Build
	if typeof(name) ~= "string" or name == "" then
		return
	end
	local now = os.clock()
	if now - lastBuildSound < BuildLadderConfig.Sounds.BuildMinInterval then
		return
	end
	lastBuildSound = now

	local sfx = SoundService:FindFirstChild("SFX")
	local sound = sfx and sfx:FindFirstChild(name)
	if sound and sound:IsA("Sound") then
		SoundController.PlayLocalSound(sound)
	end
end

-- The transparency `part` was authored with, stamped as an attribute the first
-- time the part is seen (before anything here has changed it), so "built"
-- restores to what was built rather than assuming 0.
function ToggleClimbPartController.GetOriginalTransparency(part: BasePart): number
	local original = part:GetAttribute(ORIGINAL_TRANSPARENCY_ATTRIBUTE)
	if original == nil then
		original = part.Transparency
		part:SetAttribute(ORIGINAL_TRANSPARENCY_ATTRIBUTE, original)
	end
	return original
end

-- Every BasePart of `tile` that was authored visible (Transparency < 1), which is
-- the set both the ghost look and the fly-in effect apply to. Fully invisible
-- parts (the hitbox, any helper volumes) are excluded so they never get ghosted
-- into view.
function ToggleClimbPartController.GetVisibleParts(tile: Model): { BasePart }
	local visibleParts = {}
	for _, part in tile:GetDescendants() do
		if part:IsA("BasePart") and ToggleClimbPartController.GetOriginalTransparency(part) < 1 then
			table.insert(visibleParts, part)
		end
	end
	return visibleParts
end

function ToggleClimbPartController.SetClimbable(tile: Model, climbable: boolean)
	local hitbox = tile.PrimaryPart
	if not hitbox then
		warn(`[ToggleClimbPart] {tile:GetFullName()} has no PrimaryPart to mark climbable - skipped`)
		return
	end

	local wasClimbable = hitbox:GetAttribute(ClimbConfig.ClimbableAttribute) == true
	hitbox:SetAttribute(ClimbConfig.ClimbableAttribute, climbable)
	if climbable and not wasClimbable then
		PlayBuildSound() -- only the actual unbuilt -> built flip, not a re-assert
	end

	for _, part in ToggleClimbPartController.GetVisibleParts(tile) do
		part.Transparency = if climbable
			then ToggleClimbPartController.GetOriginalTransparency(part)
			else BuildLadderConfig.GhostTransparency

		part.CanCollide = climbable
	end

	if not tiles[hitbox] then
		tiles[hitbox] = tile
		-- Generation's trove destroys the whole grid on refill, which fires this
		-- for every tile, so the registry never outlives the Instances.
		tile.Destroying:Once(function()
			tiles[hitbox] = nil
		end)
	end
end

function ToggleClimbPartController.GetTile(hitbox: BasePart): Model?
	return tiles[hitbox]
end

-- Every registered tile back to unbuilt. SetClimbable(false) never plays the
-- build cue, so a whole wall resets silently, and the Climbable attribute
-- flipping is enough for ClimbController.CheckHitbox to end any climb on it.
function ToggleClimbPartController.ResetAll()
	for _, tile in tiles do
		if tile.Parent then
			ToggleClimbPartController.SetClimbable(tile, false)
		end
	end
end

function ToggleClimbPartController.IsClimbable(hitbox: BasePart): boolean
	return hitbox:GetAttribute(ClimbConfig.ClimbableAttribute) == true
end

return ToggleClimbPartController
