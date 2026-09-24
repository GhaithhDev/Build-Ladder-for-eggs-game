--!strict
--[[
	TreeController

	Spawns and tracks trees purely on this client. One tree per BasePart under
	Workspace.Functional.TreeSpawnLocations.Level{N}; its model is a clone of one of
	the stage Models under Shared.Assets.Trees.Type{T}.Level{N} ("4" pristine .. "1"
	last stump), bottom-aligned on the spawn part's position. These Instances only
	ever exist in the local player's Instance tree - other players have their own trees.

	Two axes pick that model. The level is the folder the spawn part sits in and
	decides how tough the tree is and what it pays. The type is the look it wears
	and decides nothing else: it's read per part from the TreesConfig.TypeAttribute
	attribute, so one level folder holds a mix of them and two types of a level
	standing next to each other are worth exactly the same. A part with no attribute
	(or one naming a Type folder that isn't there) warns and falls back to
	TreesConfig.DefaultType rather than leaving a hole in the forest.

	"In render" is Roblox streaming: the spawn parts stream in and out on their own
	(StreamingEnabled), and a tree exists exactly while its spawn part does. The
	level folder's ChildAdded/ChildRemoved is the whole lifecycle - a part streaming
	out drops the tree, its health, and any pending respawn; streaming back in
	spawns a fresh pristine tree.

	Health: every landed axe swing (AxeController -> Hit) takes the held axe's damage
	(AxesConfig, falling back to TreesConfig.Axe.Damage) off the level's Health. TreesConfig.StageFor picks the stage model for the health
	left, so the model swaps 4 -> 3 -> 2 -> 1 at 75% / 50% / 25%, and at 0 the stump
	plays the break and is destroyed. The final break tells the server (TreeBroken),
	which grants the level's Wood, and starts the RespawnTime timer. Everything
	visual (wobble, chips, poofs, sounds) is the mining system's effect modules.

	The VIP grove is the same machine with a second spawn folder: every part under
	Workspace.Functional.VIPTreeLocations (flat, one marker per area) is a
	TreesConfig.Levels.VIP tree, which borrows Type2's Level4 stage models (named in
	the config, since those markers carry no type attribute), wears a gold outline
	of its own and is gated behind the VIP pass - a swing by anyone else bounces off
	and asks for the purchase (Hit -> VIPController).

	Crossing into the Animals zone (ZoneController) resets every tree to pristine
	- health, stage and model, any respawn timer dropped - so the base is fully
	regrown for the return trip. Done silently: the trees are on the far side of
	the border, so none of the respawn effects would be seen anyway.
]]

--//Services
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)
local TreesConfig = require(ReplicatedStorage.Shared.Configs.TreesConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Configs.ZoneConfig)

--//Packages
local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Controllers
local TreeBounce = require(script.Parent.TreeBounce)
local TreeChips = require(script.Parent.TreeChips)
local TreeHighlighter = require(script.Parent.TreeHighlighter)
local TreePoof = require(script.Parent.TreePoof)
local TreeSounds = require(script.Parent.TreeSounds)
local VIPController = require(script.Parent.Parent.Monetization.VIPController)
local ZoneController = require(script.Parent.Parent.Zones.ZoneController)

local ASSET_WAIT_TIMEOUT = 10
local REMOVE_SLACK = 0.25 -- extra seconds after the break animation before the model goes, so it always finishes
local LEVEL_ATTRIBUTE = "TreeLevel"
local TYPE_ATTRIBUTE = "TreeType" -- stamped on the clone with the type it was resolved to; nothing reads it, it's for debugging
local LAST_BREAK_MAX_AGE = 3 -- seconds a break stays "recent" for LastBreakPosition (covers the server round trip with slack)
-- The level every part under TreesConfig.VIPSpawnLocationsPath spawns, since that
-- folder is flat and has no Level{N} folder name to take it from.
local VIP_LEVEL = "VIP"
local OUTLINE_NAME = "TreeOutline" -- the permanent Highlight a level's Outline asks for
local BILLBOARD_NAME = "TreeBillboard" -- the clone of the sign a level's Billboard asks for
local BILLBOARDS_PATH = { "Shared", "Assets", "BillBoards" } -- under ReplicatedStorage

export type HitOutcome = "hit" | "swap" | "break" | "locked"

--//Cache
type TreeState = {
	spawnPart: BasePart,
	levelName: string, -- "Level1"
	treeType: number, -- the look, resolved once at spawn (see TemplatesFor)
	stats: TreesConfig.Level,
	templates: { Model }, -- one Assets.Trees Type/Level folder's children by stage: [1] = "1" (last stump) .. [#] = pristine
	health: number,
	stage: number, -- index into templates
	model: Model?,
	breaking: boolean, -- the break is playing or the tree is gone and waiting to respawn
	trove: any, -- respawn thread; destroyed when the spawn part streams out
}

local states: { [BasePart]: TreeState } = {}
local modelToState: { [Model]: TreeState } = {}
-- Stage models by the two folder names that address them: [type folder][level folder].
local templatesByType: { [string]: { [string]: { Model } } } = {}
-- Shared.Assets.BillBoards children by name, kept once resolved. The Assets tree
-- isn't in the Rojo project, so it replicates with the place and can still be on
-- its way down when the first trees spawn - hence the lookup below, not a require.
local billboardTemplates: { [string]: Instance } = {}
local treesFolder: Folder? = nil

-- Where the most recent tree broke and when, so the Wood grant that follows can
-- burst out of it on screen (UIEffects/WoodCollect).
local lastBreakPosition: Vector3? = nil
local lastBreakAt = 0

local TreeController = {}

-- Stage models sorted by their numeric name so [1] is the last stump and [#] is pristine.
local function LoadTemplates(levelFolder: Instance): { Model }
	local templates: { Model } = {}
	for _, child in levelFolder:GetChildren() do
		if child:IsA("Model") and tonumber(child.Name) then
			table.insert(templates, child)
		else
			warn(`[Trees] {child:GetFullName()} isn't a Model with a numeric name - skipped as a tree stage`)
		end
	end
	table.sort(templates, function(a, b)
		local numberA = tonumber(a.Name) :: number
		local numberB = tonumber(b.Name) :: number
		return numberA < numberB
	end)
	return templates
end

local function DestroyModel(state: TreeState)
	local model = state.model
	if not model then
		return
	end
	state.model = nil
	modelToState[model] = nil
	model:Destroy()
end

-- Half of a part's world-space height, whatever way it's rotated.
local function WorldHalfHeight(part: BasePart): number
	local cf, size = part.CFrame, part.Size
	return (math.abs(cf.XVector.Y) * size.X + math.abs(cf.YVector.Y) * size.Y + math.abs(cf.ZVector.Y) * size.Z) / 2
end

-- The part that reaches lowest - the trunk in every stage model.
local function TrunkOf(model: Model): BasePart?
	local trunk: BasePart? = nil
	local lowest = math.huge
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local bottom = part.Position.Y - WorldHalfHeight(part)
			if bottom < lowest then
				trunk, lowest = part, bottom
			end
		end
	end
	return trunk
end

function TreeController.TrunkOf(model: Model): BasePart?
	local trunk: BasePart? = nil
	local lowest = math.huge
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local bottom = part.Position.Y - WorldHalfHeight(part)
			if bottom < lowest then
				trunk, lowest = part, bottom
			end
		end
	end
	return trunk
end

-- Moves `model` so the bottom centre of its trunk sits on `spawnPosition`. The stage
-- models share one trunk footprint but their canopies hang off it differently, so
-- aligning the bounding box (whose centre wanders with each canopy) would shift the
-- trunk sideways on every swap; the trunk is the thing that has to stay put.
local function PlaceOnSpawn(model: Model, spawnPosition: Vector3)
	local trunk = TrunkOf(model)
	if not trunk then
		ModelUtils.AlignModelBottom(model, spawnPosition) -- nothing to anchor on; best effort
		return
	end
	local trunkBottom = Vector3.new(trunk.Position.X, trunk.Position.Y - WorldHalfHeight(trunk), trunk.Position.Z)
	model:PivotTo(model:GetPivot() + (spawnPosition - trunkBottom))
end

-- The outline a level wears all the time (TreesConfig.Levels[...].Outline), marking
-- a VIP tree out from a normal one. Parented to the model, so it goes with the
-- stage swap that replaces it; TreeHighlighter switches it off while the axe is
-- aimed here, since two Highlights sharing an adornee is undefined.
local function AddOutline(model: Model, outline: { Color: Color3, Transparency: number })
	local highlight = Instance.new("Highlight")
	highlight.Name = OUTLINE_NAME
	highlight.Adornee = model
	highlight.FillTransparency = 1
	highlight.OutlineColor = outline.Color
	highlight.OutlineTransparency = outline.Transparency
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = model
end

-- Hands `callback` the Shared.Assets.BillBoards child called `name` - now if it has
-- been resolved before, otherwise whenever it replicates. Never yields: its caller
-- runs inside a stage swap, where a yield would leave the state and the model it
-- describes out of step, and on a slow join the folder may not be here yet.
local function WithBillboardTemplate(name: string, callback: (Instance) -> ())
	local cached = billboardTemplates[name]
	if cached then
		callback(cached)
		return
	end

	local path = table.clone(BILLBOARDS_PATH)
	table.insert(path, name)
	InstanceUtils.ObservePath(ReplicatedStorage, path, function(template)
		billboardTemplates[name] = template
		callback(template)
	end, "TreeController")
end

-- The sign a level wears (TreesConfig.Levels[...].Billboard), hung where the axe's
-- impact burst goes before HitVFX.ImpactOffset pulls it down into the canopy - the
-- trunk's X and Z, the model's top Y - plus TreesConfig.VIPGuiOffset to lift it
-- clear of the leaves. Adorned to the trunk with all of that as a single
-- world-space offset rather than to a part of its own: one fewer instance, and it
-- can't drift away from the tree. Parented to the model like the outline, so the
-- stage swap that replaces it takes the sign with it and the next stage, shorter,
-- hangs its own at the new top.
local function AddBillboard(model: Model, templateName: string)
	local trunk = TrunkOf(model)
	if not trunk then
		return -- nothing to hang it on; the tree is still perfectly choppable
	end
	local rise = ModelUtils.GetModelTop(model).Y - trunk.Position.Y
	local offset = Vector3.new(0, rise, 0) + TreesConfig.VIPGuiOffset

	WithBillboardTemplate(templateName, function(template)
		if not model.Parent then
			return -- chopped, swapped or streamed out while the asset was still coming down
		end
		local gui = template:Clone() :: BillboardGui
		gui.Name = BILLBOARD_NAME
		gui.Adornee = trunk -- the template's is whatever it was authored against
		gui.StudsOffsetWorldSpace = offset
		gui.Parent = model
	end)
end

-- Clones the current stage's template onto the spawn part, trunk-aligned so every
-- stage (and the respawn) stands in exactly the same spot.
local function SpawnModel(state: TreeState)
	DestroyModel(state)

	local clone = state.templates[state.stage]:Clone()
	ModelUtils.AnchorModel(clone)
	-- The axe finds trees with GetPartBoundsInRadius (TreeTargeting.FindNearest),
	-- which skips parts that can't be queried - so a tree whose parts have it off
	-- is invisible to it and simply can't be chopped, however solid it looks.
	-- Forced here rather than fixed in the asset because Blender-imported meshes
	-- come in with it off, and that would silently break the next tree authored.
	for _, part in clone:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanQuery = true
		end
	end
	CollectionService:AddTag(clone, Tags.Tree)
	clone:SetAttribute(LEVEL_ATTRIBUTE, state.levelName)
	clone:SetAttribute(TYPE_ATTRIBUTE, state.treeType)
	if state.stats.Outline then
		AddOutline(clone, state.stats.Outline)
	end
	PlaceOnSpawn(clone, state.spawnPart.Position)
	clone.Parent = treesFolder
	-- After the parenting, not before: AddBillboard may resolve its template on
	-- this thread, and its "has this model gone away since?" guard reads Parent.
	if state.stats.Billboard then
		AddBillboard(clone, state.stats.Billboard)
	end

	state.model = clone
	modelToState[clone] = state
end

local function Respawn(state: TreeState)
	if states[state.spawnPart] ~= state then
		return -- streamed out meanwhile; the trove should have cancelled us, but be safe
	end
	state.health = state.stats.Health
	state.stage = #state.templates
	state.breaking = false
	SpawnModel(state)

	local model = state.model :: Model
	if not TreesConfig.Respawn.Enabled then
		return -- it just reappears
	end
	-- no puffs to gather: no reason to keep it hidden, it pops straight up
	local gather = if TreesConfig.Respawn.Puffs > 0 then math.max(TreesConfig.Respawn.Gather, 0) else 0
	TreePoof.Appear(model, gather) -- first, while it's still full size
	TreeBounce.Appear(model, gather)

	task.delay(gather, function()
		if state.model == model and model:IsDescendantOf(Workspace) then
			TreeSounds.Play("Respawn")
		end
	end)
end

-- The last stump was hit: play the break, then remove the model, credit the wood and
-- start the respawn timer.
local function Break(state: TreeState, direction: Vector3)
	local model = state.model :: Model
	state.breaking = true

	local removeAfter = 0.1
	TreeSounds.Play("LastHit") -- instead of the normal hit sound
	TreeSounds.Play("StageSwap") -- the chips too: the model is going away, one-hit break or not

	if TreesConfig.Break.Enabled then
		TreeBounce.Break(model)
		TreePoof.Play(model, direction)
		local chargeEnd, _, duration = TreesConfig.BreakTimes()
		task.delay(chargeEnd, function()
			if state.model == model then
				TreeSounds.Play("Break") -- the pop: it bursts
			end
		end)
		removeAfter = duration + REMOVE_SLACK
	else
		TreeSounds.Play("Break")
	end

	state.trove:Add(task.delay(removeAfter, function()
		if state.model ~= model then
			return
		end
		lastBreakPosition = model:GetBoundingBox().Position
		lastBreakAt = os.clock()
		DestroyModel(state)
		Net:RemoteEvent(RemoteConfig.Trees.TreeBroken.Name):FireServer(state.levelName)

		if TreesConfig.RespawnTime > 0 then
			state.trove:Add(task.delay(TreesConfig.RespawnTime, Respawn, state))
		end
	end))
end

-- Health crossed a stage boundary: chips fly off the old model and the next smaller
-- one pops up in its place.
local function Swap(state: TreeState, newStage: number, direction: Vector3)
	local oldModel = state.model :: Model
	TreeChips.Burst(oldModel, direction)
	TreeSounds.Play("StageSwap")

	state.stage = newStage
	SpawnModel(state)

	local newModel = state.model :: Model
	if TreesConfig.StageSwap.Enabled then
		TreeBounce.Appear(newModel, 0)
	else
		TreeBounce.Hit(newModel, direction)
	end
end

-- A swing landed on `model`. direction points from the swinger to the tree; damage is
-- what the held axe takes off per swing (TreesConfig.Axe.Damage when not given). Returns
-- what happened so the axe can pick its sound and camera shake, or nil if the model
-- isn't a live tree (unknown, already breaking).
function TreeController.Hit(model: Model, direction: Vector3, damage: number?): HitOutcome?
	local state = modelToState[model]
	if not state or state.breaking or state.model ~= model then
		return nil
	end

	-- A pass-gated level (VIP) we don't own: the axe bounces off. RequirePass has
	-- asked the server for the purchase dialog. Checked here rather than in
	-- IsChoppable so the tree still outlines and can still be aimed at and swung
	-- at - that swing is the upsell. TreesService checks the same pass before it
	-- pays out, since a tree is only ever this client's own clone.
	local passCategory, passId = state.stats.PassCategory, state.stats.PassId
	if passCategory and passId and not VIPController.RequirePass(passCategory, passId) then
		TreeBounce.Hit(model, direction)
		TreeHighlighter.Flash(model)
		return "locked"
	end

	state.health -= damage or TreesConfig.Axe.Damage

	if state.health <= 0 then
		Break(state, direction)
		return "break"
	end

	local newStage = TreesConfig.StageFor(state.health, state.stats.Health, #state.templates)
	if newStage ~= state.stage then
		Swap(state, newStage, direction)
		return "swap"
	end

	TreeBounce.Hit(model, direction)
	TreeHighlighter.Flash(model)
	return "hit"
end

-- World position of the tree that broke in the last LAST_BREAK_MAX_AGE seconds, or nil
-- if none did - a Wood grant arriving later than that didn't come from a tree we saw.
function TreeController.LastBreakPosition(): Vector3?
	if lastBreakPosition and os.clock() - lastBreakAt <= LAST_BREAK_MAX_AGE then
		return lastBreakPosition
	end
	return nil
end

-- Whether the axe can aim at this tree right now (it's ours, not breaking, and not
-- still growing in). Pass-gated trees are aimable either way - see Hit.
function TreeController.IsChoppable(model: Model): boolean
	local state = modelToState[model]
	return state ~= nil and not state.breaking and state.model == model and not TreeBounce.IsHidden(model)
end

-- Whether this tree's level is gated behind a pass, whether or not the local
-- player owns it (TutorialController, so a new player is never pointed at a tree
-- they may not be able to chop).
function TreeController.RequiresPass(model: Model): boolean
	local state = modelToState[model]
	return state ~= nil and state.stats.PassCategory ~= nil
end

-- Every tree back to pristine, instantly and without the respawn effects (see the
-- header). Not Respawn(): that would play a pop-in and the Respawn sound for
-- every tree at once. A fresh SpawnModel clone has no TreeBounce state, so it's
-- choppable straight away.
function TreeController.ResetAll()
	for _, state in states do
		if state.model and not state.breaking and state.health >= state.stats.Health then
			continue -- already pristine
		end

		-- Mid-break: the model's still playing its break and the delayed thread
		-- that reports it hasn't run. The tree really was chopped, so report it
		-- now rather than let the trove clean below swallow the Wood.
		if state.breaking and state.model then
			Net:RemoteEvent(RemoteConfig.Trees.TreeBroken.Name):FireServer(state.levelName)
		end

		state.trove:Clean() -- pending respawn / break-removal thread
		state.health = state.stats.Health
		state.stage = #state.templates
		state.breaking = false
		SpawnModel(state)
	end
end

-- Which type this spawn part's tree wears: the one its level names for every part
-- of it (only VIP, whose flat grove carries no attribute), else the part's own
-- TypeAttribute. A part missing it is an authoring slip, so it warns - but still
-- gets a tree, of TreesConfig.DefaultType.
local function TypeOf(part: BasePart, levelName: string): number
	local stats = TreesConfig.Levels[levelName]
	if stats and stats.AssetsType then
		return stats.AssetsType
	end

	local treeType = part:GetAttribute(TreesConfig.TypeAttribute)
	if type(treeType) == "number" then
		return treeType
	end

	warn(
		`[Trees] {part:GetFullName()} has no {TreesConfig.TypeAttribute} number attribute - spawning a {TreesConfig.TypeFolderName(TreesConfig.DefaultType)} tree`
	)
	return TreesConfig.DefaultType
end

-- The stage models for one spawn part, and the type they turned out to be. The
-- level folder is the level's own name unless it borrows another's
-- (TreesConfig.Levels.VIP does, until VIP trees of their own are authored); the
-- type folder is TypeOf's. A type that was never authored falls back to
-- DefaultType the same way a missing attribute does, so one bad number on one part
-- can't leave a gap. nil means even the fallback has no models - the caller skips
-- the part, since there is nothing to clone.
local function TemplatesFor(part: BasePart, levelName: string): ({ Model }?, number)
	local stats = TreesConfig.Levels[levelName]
	local levelFolder = (stats and stats.Assets) or levelName
	local treeType = TypeOf(part, levelName)

	local byLevel = templatesByType[TreesConfig.TypeFolderName(treeType)]
	local templates = byLevel and byLevel[levelFolder]
	if templates then
		return templates, treeType
	end

	if treeType ~= TreesConfig.DefaultType then
		warn(
			`[Trees] {part:GetFullName()} asks for {TreesConfig.TypeFolderName(treeType)}.{levelFolder}, which has no stage models - falling back to {TreesConfig.TypeFolderName(TreesConfig.DefaultType)}`
		)
		treeType = TreesConfig.DefaultType
		byLevel = templatesByType[TreesConfig.TypeFolderName(treeType)]
		templates = byLevel and byLevel[levelFolder]
		if templates then
			return templates, treeType
		end
	end

	return nil, treeType
end

local function OnSpawnPartAdded(part: Instance, levelName: string)
	if not part:IsA("BasePart") then
		warn(`[Trees] {part:GetFullName()} is a {part.ClassName}, not a BasePart - no tree spawned for it`)
		return
	end
	if states[part] then
		return
	end

	-- Per part, not per folder: one level folder holds a mix of types, so whether
	-- there are models to clone can only be answered here. It has to be answered
	-- before the state below, which indexes `templates`.
	local templates, treeType = TemplatesFor(part, levelName)
	if not templates then
		warn(
			`[Trees] {part:GetFullName()} has no stage models under Shared.Assets.Trees - no tree spawned for it`
		)
		return
	end

	local stats = TreesConfig.Levels[levelName]
	local state: TreeState = {
		spawnPart = part,
		levelName = levelName,
		treeType = treeType,
		stats = stats,
		templates = templates,
		health = stats.Health,
		stage = #templates,
		model = nil,
		breaking = false,
		trove = Trove.new(),
	}
	states[part] = state

	if TreesConfig.HideSpawnParts then
		part.Transparency = 1
		part.CanQuery = false
		part.CanCollide = false
	end

	SpawnModel(state)
end

local function OnSpawnPartRemoved(part: Instance)
	local state = states[part :: any]
	if not state then
		return
	end
	states[part :: any] = nil
	state.trove:Destroy() -- cancels a pending respawn / removal thread
	DestroyModel(state)
end

-- Every BasePart child of `folder` (now and as they stream in) spawns one
-- `levelName` tree. The Level{N} folders pass their own name; the flat VIP folder
-- passes VIP_LEVEL, since its name isn't a level. Which models each of those trees
-- is built from is settled per part in OnSpawnPartAdded, not here - the parts in
-- one folder are a mix of types.
local function WatchSpawnFolder(folder: Instance, levelName: string)
	if not TreesConfig.Levels[levelName] then
		warn(`[Trees] {folder:GetFullName()} has no entry in TreesConfig.Levels - no trees spawned for it`)
		return
	end

	for _, part in folder:GetChildren() do
		OnSpawnPartAdded(part, levelName)
	end
	folder.ChildAdded:Connect(function(part)
		OnSpawnPartAdded(part, levelName)
	end)
	folder.ChildRemoved:Connect(OnSpawnPartRemoved)
end

-- For paths that may genuinely not exist - currently only the VIP grove, which an
-- older place file simply doesn't have. Anything guaranteed to arrive eventually
-- uses InstanceUtils.AwaitPath instead, which waits rather than reporting a slow
-- join as a missing folder. `missing` says what won't happen without it.
local function ResolveOptionalPath(root: Instance, segments: { string }, label: string, missing: string): Instance?
	local instance = root
	for _, segment in segments do
		local child = instance:WaitForChild(segment, ASSET_WAIT_TIMEOUT)
		if not child then
			warn(`[Trees] {label}.{table.concat(segments, ".")} not found - {missing}`)
			return nil
		end
		instance = child
	end
	return instance
end

function TreeController.Start()
	-- Both of these always arrive - the assets are in the Rojo project and the spawn
	-- folders are in the place - so they wait rather than time out. Giving up on
	-- them after 10s meant a slow join spawned no trees at all for the session.
	local assets = InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets" }, "TreeController")
	local assetsFolder = InstanceUtils.AwaitPath(assets, TreesConfig.AssetsPath, "TreeController")
	local spawnFolder = InstanceUtils.AwaitPath(Workspace, TreesConfig.SpawnLocationsPath, "TreeController")

	-- Two folders deep: Assets.Trees.Type{T}.Level{N}. The level folders are handed
	-- to LoadTemplates one at a time rather than the Type folders, which would be
	-- reported as stage models that aren't Models.
	for _, typeFolder in assetsFolder:GetChildren() do
		if not typeFolder:IsA("Folder") then
			warn(`[Trees] {typeFolder:GetFullName()} is a {typeFolder.ClassName}, not a folder of tree levels - skipped`)
			continue
		end
		local byLevel: { [string]: { Model } } = {}
		for _, levelFolder in typeFolder:GetChildren() do
			if not levelFolder:IsA("Folder") then
				warn(
					`[Trees] {levelFolder:GetFullName()} is a {levelFolder.ClassName}, not a folder of stage models - skipped`
				)
				continue
			end
			local templates = LoadTemplates(levelFolder)
			if #templates > 0 then
				byLevel[levelFolder.Name] = templates
			end
		end
		templatesByType[typeFolder.Name] = byLevel
	end

	local folder = Instance.new("Folder")
	folder.Name = TreesConfig.ClientFolderName
	folder.Parent = Workspace
	treesFolder = folder

	local function WatchLevelFolder(levelFolder: Instance)
		WatchSpawnFolder(levelFolder, levelFolder.Name)
	end
	for _, levelFolder in spawnFolder:GetChildren() do
		WatchLevelFolder(levelFolder)
	end
	spawnFolder.ChildAdded:Connect(WatchLevelFolder)

	-- The VIP grove is one flat folder of markers instead of a folder per level,
	-- so it's watched separately and every part in it is a VIP_LEVEL tree. Absent
	-- (an older place file) just means no VIP trees.
	local vipFolder =
		ResolveOptionalPath(Workspace, TreesConfig.VIPSpawnLocationsPath, "Workspace", "no VIP trees will spawn")
	if vipFolder then
		WatchSpawnFolder(vipFolder, VIP_LEVEL)
	end

	ZoneController.ZoneChanged:Connect(function(newZone: string)
		if newZone == ZoneConfig.Zones.Animals then
			TreeController.ResetAll()
		end
	end)
end

return TreeController
