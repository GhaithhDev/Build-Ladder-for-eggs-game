--!strict
--[[
	AxeController

	The local player's axe: while it's equipped, outline the tree in reach; on click,
	swing (and keep swinging every cooldown while the button is held, with
	TreesConfig.Axe.HoldToSwing), and when the swing lands hand the hit to
	TreeController, play the matching sound, burst the AxeHit VFX at the top of the tree
	(sized by what the hit did and coloured by the axe's rarity), and shake
	the camera a little. Plays the equip, unequip, swing and hit sounds. Port of the
	mining system's Pickaxe module.

	Trees are this client's own clones (TreeController), so a landed swing is resolved
	right here at impact time - no server round trip. The server only hears about the
	swing itself (TreeSwingRelayController, so others see the arm move) and about the
	final break (TreeController, for the wood).

	Aiming: the tree under your mouse if it's in reach, otherwise the closest tree in
	reach (so touch and gamepad players can chop too).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

--//Configs
local AxesConfig = require(ReplicatedStorage.Shared.Configs.AxesConfig)
local TreesConfig = require(ReplicatedStorage.Shared.Configs.TreesConfig)

--//Packages
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local PartUtils = require(ReplicatedStorage.Shared.Packages.PartUtils)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Controllers
local AxeHitVFX = require(script.Parent.AxeHitVFX)
local AxeSwing = require(script.Parent.AxeSwing)
local CameraShakeController = require(script.Parent.Parent.Camera.CameraShakeController)
local TreeBounce = require(script.Parent.TreeBounce)
local TreeController = require(script.Parent.TreeController)
local TreeHighlighter = require(script.Parent.TreeHighlighter)
local TreeSounds = require(script.Parent.TreeSounds)
local TreeSwingRelayController = require(script.Parent.TreeSwingRelayController)
local TreeTargeting = require(script.Parent.TreeTargeting)

local MOUSE_RAY_LENGTH = 250
local SWITCH_MARGIN = 0.75 -- studs closer another tree has to be before the outline jumps to it
local RANGE_SLACK = 0.5 -- the outlined tree stays outlined this far past the range (no flicker at the edge)

--//Cache
local localPlayer: Player
local characterTrove = Trove.new()
local equippedTrove = Trove.new()
local equipped: Tool? = nil
local targetTree: Model? = nil
local targetPart: BasePart? = nil
local lastSwing = -math.huge
local holding = false -- the click / tap / trigger is held down
local autoSwing = false -- mirrors PlayerData.AutoSwing; pushed in by AutoSwingController

local AxeController = {}

local function IsAxe(instance: Instance): boolean
	return instance:IsA("Tool") and instance.Name == TreesConfig.Axe.ToolName
end

-- AxesService tags every axe it hands out with the AxesConfig id it was cloned from.
-- An untagged Tool (an axe dropped straight into StarterPack while testing) has no id
-- and swings with the TreesConfig.Axe fallbacks.
local function AxeIdOf(tool: Tool): string?
	local axeId = tool:GetAttribute("AxeId")
	return if typeof(axeId) == "string" then axeId else nil
end

-- Damage this axe does per landed swing.
local function DamageOf(tool: Tool): number
	local axeId = AxeIdOf(tool)
	return if axeId then AxesConfig.DamageFor(axeId) else TreesConfig.Axe.Damage
end

-- Seconds this axe waits between swings: the swing animation has to play out first, then
-- the axe's own cooldown counts from where it ends.
local function CooldownOf(tool: Tool, character: Model): number
	local axeId = AxeIdOf(tool)
	local base = TreesConfig.Cooldown(if axeId then AxesConfig.CooldownFor(axeId) else nil)
	return AxeSwing.SwingLength(character) + base
end

-- Gradient name (Shared.Assets.Gradients) of this axe's rarity, or nil for an untagged Tool.
local function RarityOf(tool: Tool): string?
	local axeId = AxeIdOf(tool)
	return if axeId then AxesConfig.Items[AxesConfig.Resolve(axeId)].Rarity else nil
end

-- The axe this character is holding right now (an equipped Tool lives inside the character).
local function FindEquipped(character: Model): Tool?
	for _, child in character:GetChildren() do
		if IsAxe(child) then
			return child :: Tool
		end
	end
	return nil
end

-- The part under the mouse (nil on touch screens, and when a gamepad is being used even if a
-- mouse is plugged in: the hidden cursor would aim at whatever it was last left over).
local function PointedPart(character: Model): BasePart?
	if not UserInputService.MouseEnabled then
		return nil
	end
	local lastInput = UserInputService:GetLastInputType()
	if lastInput == Enum.UserInputType.Touch or string.sub(lastInput.Name, 1, 7) == "Gamepad" then
		return nil
	end
	local camera = workspace.CurrentCamera
	local mouse = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local result = workspace:Raycast(ray.Origin, ray.Direction * MOUSE_RAY_LENGTH, params)
	local part = result and result.Instance
	return if part and part:IsA("BasePart") then part else nil
end

local function FindTarget(character: Model, root: BasePart): (Model?, BasePart?)
	local range = TreesConfig.Range()

	-- what the mouse points at wins straight away: that's a clear choice
	local part = PointedPart(character)
	if part and TreeTargeting.DistanceToPart(part, root.Position) <= range then
		local tree = TreeTargeting.FromPart(part)
		if tree and TreeController.IsChoppable(tree) then
			return tree, part
		end
	end

	local nearest, nearestPart = TreeTargeting.FindNearest(root.Position, range, { character }, TreeController.IsChoppable)

	-- otherwise stick with the tree already outlined unless another is clearly closer, so
	-- standing between two trees or at the edge of reach doesn't make the outline flicker
	local current, currentPart = targetTree, targetPart
	if current and currentPart and current ~= nearest and currentPart.Parent and TreeController.IsChoppable(current) then
		local currentDistance = TreeTargeting.DistanceToPart(currentPart, root.Position)
		if currentDistance <= range + RANGE_SLACK then
			if not (nearest and nearestPart) then
				return current, currentPart
			end
			if TreeTargeting.DistanceToPart(nearestPart, root.Position) + SWITCH_MARGIN >= currentDistance then
				return current, currentPart
			end
		end
	end
	return nearest, nearestPart
end

local function Swing(tool: Tool, character: Model)
	local now = os.clock()
	if now - lastSwing < CooldownOf(tool, character) then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not (root and root:IsA("BasePart")) then
		return
	end
	lastSwing = now
	AxeSwing.Play(character, true)
	TreeSounds.Play("Swing")
	TreeSwingRelayController.SendSwing()

	local tree, part = targetTree, targetPart
	if not (tree and part) then
		return
	end

	local point = TreeBounce.RestPosition(part)
	local direction = point - root.Position
	local damage = DamageOf(tool)

	task.delay(TreesConfig.ImpactTime(), function()
		if tool.Parent ~= character or not tree:IsDescendantOf(workspace) then
			return
		end
		-- the burst goes at the top of the tree, spraying upward. Worked out now, not at the
		-- click, since the tree has moved (and shrinks as it loses stages) - and before the
		-- hit, which may swap the model out from under us.
		local trunk = TreeController.TrunkOf(tree)
		local hitPoint = ModelUtils.GetModelTop(tree)
		hitPoint = Vector3.new(trunk.Position.X, hitPoint.Y, trunk.Position.Z) + TreesConfig.HitVFX.ImpactOffset
		--[[local part = PartUtils.createInvisiblePart()
		part.Position = hitPoint
		part.Transparency = 0]]

		local outcome = TreeController.Hit(tree, direction, damage)
		if not outcome then
			return
		end
		local vfxScale = TreesConfig.HitVFX.Scale
		local scale = if outcome == "break"
			then vfxScale.Break
			elseif outcome == "swap" then vfxScale.StageSwap
			else vfxScale.Hit
		AxeHitVFX.Play(hitPoint, Vector3.yAxis, scale, RarityOf(tool))
		-- the hit that breaks it gets its own sound (TreeController plays it) instead of the normal one
		if outcome ~= "break" then
			TreeSounds.Play("Hit")
		end
		if TreesConfig.Shake.Enabled then
			local preset = if outcome == "break"
				then TreesConfig.Shake.Break
				elseif outcome == "swap" then TreesConfig.Shake.StageSwap
				else TreesConfig.Shake.Hit
			CameraShakeController.Shake(preset)
		end
	end)
end

-- playSound: false when it's just cleanup, like respawning, where nothing was really put away
local function Unequip(playSound: boolean)
	if equipped and playSound then
		TreeSounds.Play("Unequip")
	end
	equippedTrove:Clean()
	equipped = nil
	holding = false
	targetTree, targetPart = nil, nil
	TreeHighlighter.SetTarget(nil)
end

local function Equip(tool: Tool, character: Model)
	Unequip(false)
	equipped = tool
	TreeSounds.Play("Equip")
	AxeSwing.Prepare(character) -- load the swing clip now so its length is known on the first swing

	equippedTrove:Connect(tool.Activated, function()
		holding = TreesConfig.Axe.HoldToSwing
		Swing(tool, character)
	end)
	equippedTrove:Connect(tool.Deactivated, function()
		holding = false
	end)

	equippedTrove:Connect(RunService.Heartbeat, function()
		local currentRoot = character:FindFirstChild("HumanoidRootPart")
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if currentRoot and currentRoot:IsA("BasePart") and humanoid and humanoid.Health > 0 then
			targetTree, targetPart = FindTarget(character, currentRoot)
		else
			targetTree, targetPart = nil, nil -- no outline while dead
		end
		TreeHighlighter.SetTarget(targetTree)

		-- Held down, or Auto Swing with a tree actually in reach: swing again as soon as
		-- the cooldown allows, at whatever is in reach now. Auto Swing is the stricter of
		-- the two - holding swings into empty air, which still banks a swing server-side
		-- (Swing sends the relay before it checks the target), so an idle auto-swinger
		-- must not do the same.
		local shouldRepeat = holding or (autoSwing and targetTree ~= nil)
		if shouldRepeat and os.clock() - lastSwing >= CooldownOf(tool, character) then
			Swing(tool, character)
		end
	end)
end

local function OnCharacterAdded(character: Model)
	characterTrove:Clean()
	Unequip(false)

	local function Refresh()
		local tool = FindEquipped(character)
		if tool == equipped then
			return
		end
		if tool then
			Equip(tool, character)
		else
			Unequip(true)
		end
	end

	characterTrove:Connect(character.ChildAdded, Refresh)
	characterTrove:Connect(character.ChildRemoved, Refresh)
	Refresh()
end

-- Driven by AutoSwingController, which owns the HUD toggle and follows
-- PlayerData.AutoSwing. Held here rather than read back out of that controller so the
-- swing loop keeps no dependency on the UI layer.
--
-- Deliberately not cleared in Unequip the way `holding` is: `holding` is transient input
-- state, this is a saved preference that has to outlive unequipping, dying and respawning.
function AxeController.SetAutoSwing(enabled: boolean)
	autoSwing = enabled
end

function AxeController.Start()
	localPlayer = Players.LocalPlayer
	if not localPlayer then
		warn("Player isn't found, can't start AxeController")
		return
	end

	TreeSounds.Start()
	AxeHitVFX.Start()
	CameraShakeController.Start()

	if localPlayer.Character then
		OnCharacterAdded(localPlayer.Character)
	end
	localPlayer.CharacterAdded:Connect(OnCharacterAdded)
	localPlayer.CharacterRemoving:Connect(function()
		characterTrove:Clean()
		Unequip(false)
	end)
end

return AxeController
