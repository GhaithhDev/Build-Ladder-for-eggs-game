--[[
	ClimbGenerationController

	Treats every part tagged Tags.GenerateClimbParts as a volume marker and tiles
	Shared.Assets.ClimbAssets.ClimbPart across its face on a grid, purely
	client-side - these Instances only ever exist in the local player's own
	Instance tree, never replicated or visible to anyone else.

	Convention: the marker's local X/Y face is the tiling plane, and its local Z
	is depth - only the mid-plane is used, so the marker can be as thin or thick
	as is convenient to author. Grid cells are the size of the asset's PrimaryPart
	(the climb hitbox), counts are floored, and the grid is centred so the leftover
	margin splits evenly on both axes - a 53.9 x 102.1 marker with a
	10.47 x 3.45 hitbox gives 5 columns x 29 rows.

	Every tile is a whole ClimbPart clone, so ClimbController.CheckHitbox finds
	its tagged PrimaryPart and hands `.Parent` (the TestClimbHitbox sub-model,
	which carries a PrimaryPart of its own) to ClimbMovement.StartClimb.

	Tiles are placed unbuilt - ToggleClimbPartController.SetClimbable(tile, false)
	ghosts them and marks the hitbox not climbable - and BuildLadderController
	builds them as the player gets close.
]]

--//Services
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local ClimbPartsGenerationConfig = require(ReplicatedStorage.Shared.Configs.ClimbPartsGenerationConfig)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)

--//Packages
local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Controllers
local ToggleClimbPartController = require(script.Parent.ToggleClimbPartController)


--//Cache
type MarkerState = {
	lifetime: any, -- tag-lifetime connections; destroyed when the marker is untagged
	generation: any, -- sub-trove holding the current grid; cleaned on every refill
	token: number, -- bumped per refill so an in-flight fill knows it was superseded
}

local climbPartTemplate: Model? = nil
local hitboxSize = Vector3.zero -- the template PrimaryPart's size, i.e. one grid cell
local markers: { [BasePart]: MarkerState } = {}

local ClimbGenerationController = {}

local function PlaceTile(container: Folder, cellCFrame: CFrame)
	local clone = (climbPartTemplate :: Model):Clone()
	ModelUtils.AnchorModel(clone)

	local hitbox = clone.PrimaryPart :: BasePart

	-- Clones inherit the source's tags, so this is normally a no-op. It's here so
	-- an untagged asset yields a working wall rather than a silently unclimbable one.
	if not CollectionService:HasTag(hitbox, Tags.ClimbPart) then
		CollectionService:AddTag(hitbox, Tags.ClimbPart)
	end

	-- ClimbController.CheckHitbox runs GetPartBoundsInBox every PostSimulation frame
	-- and only ever looks at tagged parts, so keeping the decorative meshes out of the
	-- spatial query is free performance across a whole wall. CanCollide is left exactly
	-- as authored, so the wall still behaves the way it was built.
	for _, part in clone:GetDescendants() do
		if part:IsA("BasePart") and part ~= hitbox then
			part.CanQuery = false
		end
	end

	-- Ghosted before parenting so a tile never renders solid for a frame.
	ToggleClimbPartController.SetClimbable(clone, false)

	clone:PivotTo(cellCFrame)
	clone.Parent = container
end

-- Rebuilds `marker`'s grid from scratch. Safe to call repeatedly - the previous
-- grid is cleaned first, and the token makes any fill still in flight bail out.
local function GenerateForMarker(marker: BasePart)
	local state = markers[marker]
	if not (state and climbPartTemplate) then
		return
	end

	state.generation:Clean()
	state.token += 1
	local token = state.token

	local padding = ClimbPartsGenerationConfig.Padding
	local stepX = hitboxSize.X + padding.X
	local stepY = hitboxSize.Y + padding.Y

	local markerSize = marker.Size
	local columns = math.floor(markerSize.X / stepX)
	local rows = math.floor(markerSize.Y / stepY)

	if columns < 1 or rows < 1 then
		warn(
			`[ClimbGeneration] {marker:GetFullName()} is {markerSize.X} x {markerSize.Y}, smaller than one {stepX} x {stepY} climb part - nothing generated`
		)
		return
	end

	local total = columns * rows
	if total > ClimbPartsGenerationConfig.MaxPartsPerWall then
		warn(
			`[ClimbGeneration] {marker:GetFullName()} needs {total} climb parts ({columns} x {rows}), over the MaxPartsPerWall cap of {ClimbPartsGenerationConfig.MaxPartsPerWall} - nothing generated`
		)
		return
	end

	local container = Instance.new("Folder")
	container.Name = ClimbPartsGenerationConfig.GeneratedPartsFolderName
	container.Parent = marker
	state.generation:Add(container)

	-- Centre the grid on the marker's face so the floored-away remainder becomes an
	-- even margin on each side rather than a gap along two edges.
	local originX = -(columns - 1) * stepX / 2
	local originY = -(rows - 1) * stepY / 2
	local markerCFrame = marker.CFrame -- built on the marker's own axes, so rotated markers work

	state.generation:Add(task.spawn(function()
		local placed = 0
		for column = 0, columns - 1 do
			for row = 0, rows - 1 do
				if state.token ~= token then
					return -- superseded by a newer fill
				end

				PlaceTile(container, markerCFrame * CFrame.new(originX + column * stepX, originY + row * stepY, 0))

				placed += 1
				if placed % ClimbPartsGenerationConfig.PartsPerFrame == 0 then
					task.wait()
				end
			end
		end

		if ClimbPartsGenerationConfig.HideGenerationPart then
			marker.Transparency = 1
			marker.CanQuery = false
			marker.CanCollide = false
		end
	end))
end

local function OnMarkerAdded(marker: Instance)
	if not marker:IsA("BasePart") then
		warn(
			`[ClimbGeneration] {marker:GetFullName()} is tagged {Tags.GenerateClimbParts} but is a {marker.ClassName}, not a BasePart - skipped`
		)
		return
	end
	if markers[marker] then
		return
	end

	local lifetime = Trove.new()
	markers[marker] = {
		lifetime = lifetime,
		generation = lifetime:Extend(),
		token = 0,
	}

	if ClimbPartsGenerationConfig.RegenerateOnMarkerChange then
		-- Deferred so dragging a marker in Studio (which fires CFrame every frame)
		-- collapses into one refill per step instead of one per property write.
		local function QueueRegenerate()
			task.defer(function()
				if markers[marker] then
					GenerateForMarker(marker)
				end
			end)
		end
		lifetime:Connect(marker:GetPropertyChangedSignal("Size"), QueueRegenerate)
		lifetime:Connect(marker:GetPropertyChangedSignal("CFrame"), QueueRegenerate)
	end

	GenerateForMarker(marker)
end

local function OnMarkerRemoved(marker: Instance)
	if not marker:IsA("BasePart") then
		return
	end
	local state = markers[marker]
	if not state then
		return
	end
	markers[marker] = nil
	state.lifetime:Destroy()
end

function ClimbGenerationController.Start()
	-- Waits as long as it takes: Shared.Assets is in the Rojo project, so a segment
	-- that isn't here yet is replicating, not absent. The 10s bound this used to
	-- carry meant a slow join generated no climb walls at all for the session.
	local assets = InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets" }, "ClimbGeneration")
	local instance = InstanceUtils.AwaitPath(assets, ClimbPartsGenerationConfig.AssetPath, "ClimbGeneration")

	if not (instance:IsA("Model") and instance.PrimaryPart) then
		warn(
			`[ClimbGeneration] {instance:GetFullName()} must be a Model with a PrimaryPart (ClimbMovement.StartClimb needs one) - no climb walls will generate`
		)
		return
	end

	climbPartTemplate = instance
	hitboxSize = instance.PrimaryPart.Size

	for _, marker in CollectionService:GetTagged(Tags.GenerateClimbParts) do
		OnMarkerAdded(marker)
	end
	CollectionService:GetInstanceAddedSignal(Tags.GenerateClimbParts):Connect(OnMarkerAdded)
	CollectionService:GetInstanceRemovedSignal(Tags.GenerateClimbParts):Connect(OnMarkerRemoved)
end

return ClimbGenerationController
