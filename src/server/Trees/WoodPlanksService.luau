--!strict
--[[
	WoodPlanksService

	The visual half of the Wood stat: every point of Wood is one clone of the
	WoodPlank model welded to the player's back, exactly 1:1 with no cap. 5 wood
	is a five-plank bundle, 500 is a five-hundred-plank wall, and dropping back to
	200 strips the outermost 300 off again. Purely cosmetic - it never writes the
	stat.

	It never has to be told about a change. DataManager.SyncToClient mirrors every
	Wood write into the server-created Player.PlayerData.Wood NumberValue, so
	watching that value's Changed signal catches TreesService granting,
	BuildLadderService charging for climb tiles, and any future writer (admin
	commands) for free - same reason TreesService itself leans on
	DataManager.Add's sync rather than touching the leaderstat.

	Planks fill a WoodPlanksConfig.Columns x Depth footprint against the back,
	and rows stack upward for as long as the stat does. They're massless,
	non-colliding and CanQuery = false, so the humanoid, the climb hitbox scans and
	the bat's swing box all behave exactly as if the pile weren't there.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local WoodPlanksConfig = require(ReplicatedStorage.Shared.Configs.WoodPlanksConfig)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)

local STACK_NAME = "WoodStack" -- the Model inside the character that holds every plank

--//Cache
type State = {
	woodValue: NumberValue,
	stack: Model?, -- nil between characters
	torso: BasePart?,
	planks: { Model }, -- planks[i] sits in slot i; shrinking pops from the end
	reconciling: boolean,
}
local states: { [Player]: State } = {}

local template: Model? = nil
local slotSize = Vector3.zero -- one plank's extents inside its slot, after PlankRotation and Scale
local pivotToCentre = Vector3.zero -- scaled offset from the model's pivot to its bounding-box centre

local WoodPlanksService = {}

------------------------------------------------------------------------
-- Geometry
------------------------------------------------------------------------

local function ResolveTemplate(): Model?
	local node: Instance? = ReplicatedStorage.Shared.Assets
	for _, name in WoodPlanksConfig.AssetPath do
		node = node and node:FindFirstChild(name)
	end
	if not (node and node:IsA("Model")) then
		warn(`[WoodPlanks] no Model at Assets.{table.concat(WoodPlanksConfig.AssetPath, ".")} - nobody gets planks`)
		return nil
	elseif not node.PrimaryPart then
		warn(`[WoodPlanks] {node:GetFullName()} has no PrimaryPart to weld by - nobody gets planks`)
		return nil
	end
	return node
end

-- Measured once from the template so the config never has to repeat the model's size.
local function MeasureTemplate(model: Model)
	local bboxCFrame, bboxSize = model:GetBoundingBox()
	local turned = WoodPlanksConfig.PlankRotation:VectorToWorldSpace(bboxSize)
	slotSize = Vector3.new(math.abs(turned.X), math.abs(turned.Y), math.abs(turned.Z)) * WoodPlanksConfig.Scale
	-- PivotTo lands the pivot, but it's the bounding-box centre that should sit in
	-- the slot. ScaleTo scales about the pivot, so the offset scales with it.
	pivotToCentre = model:GetPivot():PointToObjectSpace(bboxCFrame.Position) * WoodPlanksConfig.Scale
end

-- Where the plank in slot `index` (1-based) pivots to, relative to the torso.
-- Slots fill across the back, then outward, then start a new row on top.
local function SlotCFrame(torso: BasePart, index: number): CFrame
	local columns = math.max(WoodPlanksConfig.Columns, 1)
	local depth = math.max(WoodPlanksConfig.Depth, 1)
	local i = index - 1
	local column = i % columns
	local layer = (i // columns) % depth
	local row = i // (columns * depth)

	local pitch = slotSize + Vector3.one * WoodPlanksConfig.Gap
	local x = (column - (columns - 1) / 2) * pitch.X -- centred across the back
	local y = row * pitch.Y + slotSize.Y / 2 -- bottom row's underside sits on BackOffset
	local z = layer * pitch.Z + slotSize.Z / 2 -- innermost layer's face sits on BackOffset

	local rng = Random.new(index) -- seeded by slot, so a respawned pile matches the old one
	local jitter = math.rad(WoodPlanksConfig.JitterDegrees)
	local tilt = CFrame.Angles(
		rng:NextNumber(-jitter, jitter),
		rng:NextNumber(-jitter, jitter),
		rng:NextNumber(-jitter, jitter)
	)

	return torso.CFrame
		* WoodPlanksConfig.BackOffset
		* CFrame.new(x, y, z)
		* WoodPlanksConfig.PlankRotation
		* tilt
		* CFrame.new(-pivotToCentre)
end

------------------------------------------------------------------------
-- Planks
------------------------------------------------------------------------

local function CreatePlank(torso: BasePart, stack: Model, index: number): Model
	local plank = (template :: Model):Clone()
	plank.Name = `Plank{index}`
	plank:ScaleTo(WoodPlanksConfig.Scale)

	local primary = plank.PrimaryPart :: BasePart
	for _, descendant in plank:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = false
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.Massless = true
			-- Hold any extra parts onto the primary, as CarryEggsService does for eggs,
			-- so a multi-part plank doesn't fall apart the moment it's unanchored.
			if descendant ~= primary and not descendant:FindFirstChildWhichIsA("WeldConstraint") then
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = primary
				weld.Part1 = descendant
				weld.Parent = descendant
			end
		end
	end

	plank:PivotTo(SlotCFrame(torso, index))

	local weld = Instance.new("WeldConstraint")
	weld.Name = "BackWeld"
	weld.Part0 = torso
	weld.Part1 = primary
	weld.Parent = primary

	plank.Parent = stack
	return plank
end

local function TargetCount(state: State): number
	local perPlank = math.max(WoodPlanksConfig.WoodPerPlank, 1)
	return math.max(math.floor(state.woodValue.Value / perPlank), 0)
end

-- Brings the pile to the stat: destroys the surplus in one go, or grows it a
-- batch per frame. One loop per player - it re-reads the target every pass, so
-- a Wood change (or a respawn) mid-build just steers the loop that's already
-- running instead of starting another.
local function Reconcile(player: Player)
	local state = states[player]
	if not state or state.reconciling then
		return
	end
	state.reconciling = true

	while true do
		local stack, torso = state.stack, state.torso
		if not (stack and torso and stack.Parent and torso.Parent) then
			break -- between characters; the next OnCharacterAdded restarts us
		end

		local target = TargetCount(state)
		local count = #state.planks
		if count == target then
			break
		elseif count > target then
			for _ = count, target + 1, -1 do
				local plank = table.remove(state.planks)
				if plank then
					plank:Destroy()
				end
			end
		else
			for index = count + 1, math.min(target, count + WoodPlanksConfig.PlanksPerBatch) do
				table.insert(state.planks, CreatePlank(torso, stack, index))
			end
			task.wait()
		end
	end

	state.reconciling = false
end

------------------------------------------------------------------------
-- Binding
------------------------------------------------------------------------

local function OnCharacterAdded(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 5)
	if not (humanoid and humanoid:IsA("Humanoid")) then
		return
	end
	-- R15 animates the UpperTorso independently of the HumanoidRootPart, so the
	-- pile leans with the character instead of staying bolted to the root.
	local torsoName = if humanoid.RigType == Enum.HumanoidRigType.R6 then "Torso" else "UpperTorso"
	local torso = character:WaitForChild(torsoName, 5)

	local state = states[player]
	if not (state and torso and torso:IsA("BasePart") and player.Character == character) then
		return -- left, or already respawned again, while we waited
	end

	local stack = Instance.new("Model")
	stack.Name = STACK_NAME
	stack.Parent = character

	state.stack = stack
	state.torso = torso
	state.planks = {}
	Reconcile(player)
end

local function OnCharacterRemoving(player: Player)
	local state = states[player]
	if not state then
		return
	end
	-- The character takes its WoodStack with it; forgetting it here is what stops
	-- an in-flight Reconcile from welding planks onto a corpse.
	state.stack = nil
	state.torso = nil
	state.planks = {}
end

local function OnPlayerAdded(player: Player)
	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end

	local playerData = player:WaitForChild("PlayerData", 10)
	local woodValue = playerData and playerData:WaitForChild("Wood", 10)
	if not (woodValue and woodValue:IsA("NumberValue")) then
		warn(`[WoodPlanks] {player.Name} has no PlayerData.Wood value to follow`)
		return
	end

	states[player] = {
		woodValue = woodValue,
		stack = nil,
		torso = nil,
		planks = {},
		reconciling = false,
	}

	woodValue:GetPropertyChangedSignal("Value"):Connect(function()
		Reconcile(player)
	end)
	player.CharacterAdded:Connect(function(character)
		OnCharacterAdded(player, character)
	end)
	player.CharacterRemoving:Connect(function()
		OnCharacterRemoving(player)
	end)

	if player.Character then
		OnCharacterAdded(player, player.Character)
	end
end

function WoodPlanksService.Start()
	template = ResolveTemplate()
	if not template then
		return
	end
	MeasureTemplate(template)

	for _, player in Players:GetPlayers() do
		task.spawn(OnPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(OnPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
end

return WoodPlanksService
