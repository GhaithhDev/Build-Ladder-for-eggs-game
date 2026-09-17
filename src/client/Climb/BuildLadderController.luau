--[[
	BuildLadderController

	Builds unbuilt climb tiles (see ToggleClimbPartController) as the local
	player gets close. A radius scan around the HumanoidRootPart every
	BuildLadderConfig.CheckInterval picks up any tagged hitbox still marked not
	climbable; each such tile gets a plank fly-in and is then flipped to built.

	The fly-in never moves the real tile. Its ghosted parts stay put as a preview
	of where the planks land, while a solid clone of each visible part spawns
	around the player and flies to the part's real CFrame along a quadratic
	bezier (start -> lifted midpoint -> target), tumbling from a random rotation
	into the authored one. Every clone is evaluated locally per Heartbeat frame,
	the same way HatchExplosionController animates the hatch explosion. When the
	last plank of a tile lands, the clones are destroyed and
	ToggleClimbPartController.SetClimbable(tile, true) makes the real parts solid
	in the same frame, so there is never a visible gap.

	Keeping the real hitbox stationary means CheckHitbox's and this scan's
	spatial queries always see the tile where it actually is, and a tile
	destroyed mid-flight (Studio regeneration) just drops its clones.
]]

--//Services
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local BuildLadderConfig = require(ReplicatedStorage.Shared.Configs.BuildLadderConfig)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)

--//Packages
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Controllers
local ToggleClimbPartController = require(script.Parent.ToggleClimbPartController)

local EFFECTS_FOLDER_NAME = "ClientBuildEffects"

--//Cache
type Plank = {
	clone: BasePart,
	startCFrame: CFrame,
	peakPosition: Vector3,
	targetCFrame: CFrame,
	transparency: number, -- authored transparency, applied once the plank launches
	startTime: number,
	launched: boolean,
}

type Build = {
	trove: any, -- owns every clone; destroyed on landing or if the tile goes away
	planks: { Plank },
}

local localPlayer: Player
local effectsFolder: Folder
local activeBuilds: { [Model]: Build } = {}

local BuildLadderController = {}

local function RandomOffset(spread: number, includeY: boolean): Vector3
	return Vector3.new(
		(math.random() * 2 - 1) * spread,
		if includeY then (math.random() * 2 - 1) * spread else 0,
		(math.random() * 2 - 1) * spread
	)
end

-- A solid, inert stand-in for `part` that only exists to be flown around: no
-- tags (a cloned hitbox would otherwise carry Tags.ClimbPart and get picked up
-- by CheckHitbox), nothing physical, and no nested parts - every visible part
-- gets its own plank, so any BaseParts parented under this one would be
-- duplicates. Surface appearances / decals / textures are kept so it looks
-- like the real thing.
local function CreatePlankClone(part: BasePart): BasePart
	local clone = part:Clone()
	for _, tag in clone:GetTags() do
		clone:RemoveTag(tag)
	end
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BasePart") or descendant:IsA("Model") then
			descendant:Destroy()
		end
	end
	clone.Anchored = true
	clone.CanCollide = false
	clone.CanQuery = false
	clone.CanTouch = false
	clone.Transparency = 1 -- hidden until its own start time
	return clone
end

-- Queues the fly-in for `tile`, launching planks from `origin` after `delay`
-- seconds (plus BuildLadderConfig.PartStagger per plank). The tile becomes
-- built when the last plank lands, in StepBuilds.
local function StartBuild(tile: Model, origin: Vector3, delay: number)

    ToggleClimbPartController.SetClimbable(tile, true)
	local visibleParts = ToggleClimbPartController.GetVisibleParts(tile)
	if #visibleParts == 0 then
		--ToggleClimbPartController.SetClimbable(tile, true) -- nothing to fly, just build it
		return
	end

	local trove = Trove.new()
	local planks: { Plank } = {}
	local now = os.clock()

	for index, part in visibleParts do
		local targetCFrame = part.CFrame -- tiles are anchored, so this is the authored slot
		local startPosition = origin + RandomOffset(BuildLadderConfig.SpawnSpread, true)
		local startCFrame = CFrame.new(startPosition)
			* CFrame.Angles(math.random() * math.pi * 2, math.random() * math.pi * 2, math.random() * math.pi * 2)

		-- Peak control point: lifted above the midpoint, with a horizontal jitter
		-- so a batch of planks fans out instead of riding one shared arc.
		local peakPosition = (startPosition + targetCFrame.Position) / 2
			+ Vector3.new(0, BuildLadderConfig.ArcHeight, 0)
			+ RandomOffset(BuildLadderConfig.ArcJitter, false)

		local clone = CreatePlankClone(part)
		clone.CFrame = startCFrame
		clone.Parent = effectsFolder
		trove:Add(clone)

		table.insert(planks, {
			clone = clone,
			startCFrame = startCFrame,
			peakPosition = peakPosition,
			targetCFrame = targetCFrame,
			transparency = ToggleClimbPartController.GetOriginalTransparency(part),
			startTime = now + delay + (index - 1) * BuildLadderConfig.PartStagger,
			launched = false,
		})
	end

	activeBuilds[tile] = { trove = trove, planks = planks }
end

local function StepBuilds()
	local now = os.clock()

	for tile, build in activeBuilds do
		if not tile.Parent then
			build.trove:Destroy()
			activeBuilds[tile] = nil
			continue
		end

		local allLanded = true
		for _, plank in build.planks do
			local t = math.clamp((now - plank.startTime) / BuildLadderConfig.FlightTime, 0, 1)
			if t <= 0 then
				allLanded = false
				continue -- still waiting on its stagger, still hidden
			end

			if not plank.launched then
				plank.launched = true
				plank.clone.Transparency = plank.transparency
			end

			-- Ease the curve parameter, not the positions, so the plank leaves the
			-- player gently and settles into its slot rather than slamming in.
			local alpha = TweenService:GetValue(t, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
			local oneMinusAlpha = 1 - alpha

			-- Real quadratic bezier: B(t) = (1-t)^2 P0 + 2(1-t)t P1 + t^2 P2.
			local position = plank.startCFrame.Position * (oneMinusAlpha * oneMinusAlpha)
				+ plank.peakPosition * (2 * oneMinusAlpha * alpha)
				+ plank.targetCFrame.Position * (alpha * alpha)

			-- Rotation slerps from the random tumble to the authored orientation.
			plank.clone.CFrame = CFrame.new(position)
				* plank.startCFrame.Rotation:Lerp(plank.targetCFrame.Rotation, alpha)

			if t < 1 then
				allLanded = false
			end
		end

		if allLanded then
			-- Real parts go solid before the clones vanish, all inside this one
			-- frame, so the ladder never shows a gap.
			--ToggleClimbPartController.SetClimbable(tile, true)
			build.trove:Destroy()
			activeBuilds[tile] = nil
		end
	end
end

local function ScanForBuilds()
	local character = localPlayer.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rootPart then
		return
	end

	local origin = rootPart.Position

	-- Decorative tile parts are CanQuery = false (see ClimbGenerationController),
	-- so the only tile parts this returns are the hitboxes themselves.
	local candidates: { { tile: Model, distance: number } } = {}
	for _, part in Workspace:GetPartBoundsInBox(rootPart.CFrame, BuildLadderConfig.BuildRadius) do
		if not CollectionService:HasTag(part, Tags.ClimbPart) then
			continue
		end
		if ToggleClimbPartController.IsClimbable(part) then
			continue
		end
		local tile = ToggleClimbPartController.GetTile(part)
		if not tile or activeBuilds[tile] then
			continue
		end
		table.insert(candidates, { tile = tile, distance = (part.Position - origin).Magnitude })
	end

	-- Nearest first, so the tiles the player is about to reach are the ones that
	-- land first when a whole batch triggers at once.
	table.sort(candidates, function(a, b)
		return a.distance < b.distance
	end)

	for index, candidate in candidates do
		StartBuild(candidate.tile, origin, (index - 1) * BuildLadderConfig.TileStagger)
	end
end

function BuildLadderController.Start()
	localPlayer = Players.LocalPlayer
	if not localPlayer then
		warn("Player isn't found, can't start BuildLadderController")
		return
	end

	effectsFolder = Instance.new("Folder")
	effectsFolder.Name = EFFECTS_FOLDER_NAME
	effectsFolder.Parent = Workspace

	RunService.Heartbeat:Connect(StepBuilds)

	task.spawn(function()
		while true do
			ScanForBuilds()
			task.wait(BuildLadderConfig.CheckInterval)
		end
	end)
end

return BuildLadderController
