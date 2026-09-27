--!strict
--[[
	TreesService

	The server half of the trees. Trees themselves are client-only (TreeController):
	each player spawns, chops and respawns their own, so the server never sees a
	tree. It owns three things:

	  1. Axe setup: the axe Tools (ReplicatedStorage.Shared.Assets.Axes, handed out
	     by AxesService) are authored with Anchored parts and no welds, which would
	     freeze the character on equip. Port of the mining system's ToolSetup: every
	     part gets welded to the Handle, unanchored and made massless. AxesService
	     calls PrepareAxe on each clone it hands out; StarterPack and players'
	     Backpacks and characters are watched too, so an axe dropped straight into
	     StarterPack while testing still works.
	  2. Swing relay: joints moved from code don't replicate, so the client tells us
	     about each swing and we pass the swinger's UserId on to everyone within
	     TreesConfig.Server.RelayDistance. A swing only counts if the player is alive,
	     holding an enabled Axe, and not swinging faster than the cooldown allows
	     (with one swing of slack for lag, as mining's Hits.takeSwing).
	  3. Wood: when a client's tree breaks it sends the level name. There is nothing
	     server-side to check that against, so accepted swings are banked per player
	     and a break costs TreesConfig.HitsToBreak(level, damage) of them, with
	     damage from the axe the player has equipped (PlayerData.EquippedAxe via
	     AxesConfig) - wood is capped by the swing rate the server actually observed,
	     which is the best a client-authoritative tree can get. The grant is then clamped so Wood never
	     goes above PlayerData.WoodCapacity (see WoodCapacityConfig) - a full player
	     gets nothing, a nearly-full one gets the remainder. Granted through
	     DataManager.Add, which syncs PlayerData.Wood and the Wood leaderstat.
	     A level naming a pass (TreesConfig.Levels.VIP) is checked for ownership
	     first: the client won't even let the swing land without it, so reaching
	     that check at all means the report was forged.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPack = game:GetService("StarterPack")

--//Configs
local AxesConfig = require(ReplicatedStorage.Shared.Configs.AxesConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TreesConfig = require(ReplicatedStorage.Shared.Configs.TreesConfig)
local WoodCapacityConfig = require(ReplicatedStorage.Shared.Configs.WoodCapacityConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)
local TutorialService = require(ServerScriptService.Server.Tutorial.TutorialService)

local SAVED_SWINGS = 2 -- a lag spike can bunch two honest swings together; allow one to be saved up

--//Cache
type Allowance = { Swings: number, Time: number }
local allowances: { [Player]: Allowance } = {}
local swingBank: { [Player]: number } = {} -- accepted swings not yet spent on a tree

local TreesService = {}

------------------------------------------------------------------------
-- Axe setup
------------------------------------------------------------------------

local function IsAxe(instance: Instance): boolean
	return instance:IsA("Tool") and instance.Name == TreesConfig.Axe.ToolName
end

-- Every part joined to the Handle, directly or through other joints inside the tool.
local function ConnectedToHandle(tool: Tool, handle: BasePart): { [BasePart]: boolean }
	local links: { [BasePart]: { BasePart } } = {}
	local function link(a: BasePart, b: BasePart)
		links[a] = links[a] or {}
		table.insert(links[a], b)
	end
	for _, descendant in tool:GetDescendants() do
		if descendant:IsA("JointInstance") or descendant:IsA("WeldConstraint") then
			local joint = descendant :: any
			local a, b = joint.Part0, joint.Part1
			if a and b and a:IsA("BasePart") and b:IsA("BasePart") then
				link(a, b)
				link(b, a)
			end
		end
	end

	local reached: { [BasePart]: boolean } = { [handle] = true }
	local queue: { BasePart } = { handle }
	while #queue > 0 do
		local part = table.remove(queue) :: BasePart
		local neighbours = links[part]
		if neighbours then
			for _, other in neighbours do
				if not reached[other] then
					reached[other] = true
					table.insert(queue, other)
				end
			end
		end
	end
	return reached
end

-- Makes an Axe holdable. Tools that are already set up properly are left alone.
-- Public so AxesService can fix each clone before it reaches the Backpack, rather
-- than relying on the container watchers below catching it first.
function TreesService.PrepareAxe(tool: Tool)
	local handle = tool:FindFirstChild("Handle")
	if not (handle and handle:IsA("BasePart")) then
		warn(`[Trees] {tool:GetFullName()} has no Handle part - it can't be held`)
		return
	end

	local parts: { BasePart } = {}
	local anyAnchored = false
	for _, descendant in tool:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
			anyAnchored = anyAnchored or descendant.Anchored
		end
	end
	if not anyAnchored then
		return
	end

	local connected = ConnectedToHandle(tool, handle)
	for _, part in parts do
		if not connected[part] then
			local weld = Instance.new("Weld")
			weld.Name = "AxeWeld"
			weld.Part0 = handle
			weld.Part1 = part
			weld.C0 = handle.CFrame:ToObjectSpace(part.CFrame)
			weld.Parent = part
		end
		part.Anchored = false
		part.Massless = true
		if part ~= handle then
			part.CanCollide = false -- the Handle keeps its collision, so a dropped axe lands on the ground
		end
	end
end

local function WatchContainer(container: Instance)
	local function Check(child: Instance)
		if IsAxe(child) then
			TreesService.PrepareAxe(child :: Tool)
		end
	end
	for _, child in container:GetChildren() do
		Check(child)
	end
	container.ChildAdded:Connect(Check)
end

------------------------------------------------------------------------
-- Swings and wood
------------------------------------------------------------------------

local function MaxBank(): number
	local most = 1
	for levelName in TreesConfig.Levels do
		most = math.max(most, TreesConfig.HitsToBreak(levelName))
	end
	return most * 2
end

-- One swing per cooldown on average, with one swing that can be saved up, so network jitter
-- never drops an honest swing but nobody can swing faster over time. The cooldown is the
-- equipped axe's, read from the profile like the damage in OnTreeBroken - the client's
-- AxeController times itself by the same AxesConfig number, so honest swings always fit.
local function TakeSwing(player: Player): boolean
	local now = os.clock()
	local allowance = allowances[player]
	if not allowance then
		allowance = { Swings = SAVED_SWINGS, Time = now }
		allowances[player] = allowance
	end
	local cooldown = TreesConfig.Cooldown(AxesConfig.CooldownFor(DataManager.Get(player, "EquippedAxe")))
	allowance.Swings = math.min(allowance.Swings + (now - allowance.Time) / cooldown, SAVED_SWINGS)
	allowance.Time = now
	if allowance.Swings < 1 then
		return false
	end
	allowance.Swings -= 1
	return true
end

local function HeldAxe(character: Model): Tool?
	for _, child in character:GetChildren() do
		if IsAxe(child) then
			return child :: Tool
		end
	end
	return nil
end

local function OnSwing(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local tool = character and HeldAxe(character)
	if not (character and root and root:IsA("BasePart") and humanoid and tool) then
		return
	elseif humanoid.Health <= 0 or not tool.Enabled then
		return -- dead, or the game has switched the axe off
	elseif not TakeSwing(player) then
		return
	end

	swingBank[player] = math.min((swingBank[player] or 0) + 1, MaxBank())

	local origin = root.Position
	local relayDistance = TreesConfig.Server.RelayDistance
	local event = Net:RemoteEvent(RemoteConfig.Trees.Swing.Name)
	for _, other in Players:GetPlayers() do
		if other == player then
			continue
		end
		local otherCharacter = other.Character
		local otherRoot = otherCharacter and otherCharacter:FindFirstChild("HumanoidRootPart")
		if otherRoot and otherRoot:IsA("BasePart") and (otherRoot.Position - origin).Magnitude <= relayDistance then
			event:FireClient(other, player.UserId)
		end
	end
end

local function OnTreeBroken(player: Player, levelName: any)
	if typeof(levelName) ~= "string" then
		return
	end
	local level = TreesConfig.Levels[levelName]
	if not level then
		return
	end

	-- A pass-gated level (VIP). The client refuses the swing and prompts the
	-- purchase long before it gets here (TreeController -> VIPController), so this
	-- is the backstop against a client reporting a break it was never allowed to
	-- make. Ahead of the swing spend below: nothing about the report is trusted.
	if level.PassCategory and level.PassId then
		if not MonetizationService.OwnsPass(player, level.PassCategory, level.PassId) then
			Notify.Throttled(player, "error", "That tree is VIP only!")
			return
		end
	end

	-- The equipped axe from the profile, not the held Tool's AxeId: the profile is
	-- what AxesService cloned the Tool from, and it can't be edited by the client.
	local damage = AxesConfig.DamageFor(DataManager.Get(player, "EquippedAxe"))
	local required = TreesConfig.HitsToBreak(levelName, damage)
	local banked = swingBank[player] or 0
	if banked < required then
		if RunService:IsStudio() then
			warn(`[Trees] {player.Name} reported a {levelName} tree broken with only {banked}/{required} swings seen - no wood granted`)
		end
		return
	end
	swingBank[player] = banked - required
	-- The tree really was chopped, whatever happens to the wood below.
	TutorialService.CompleteSection(player, "ChopTrees")
	-- Breaking a regular tree uses up the built ladder, like escaping with eggs
	-- does; the VIP tree (a pass-gated level) leaves it standing. Ahead of the
	-- wood-capacity return below, so a break with full wood still counts.
	if not level.PassCategory then
		Net:RemoteEvent(RemoteConfig.Climb.ResetLadder.Name):FireClient(player)
	end

	local wood = DataManager.Get(player, "Wood")
	if wood == nil then
		return -- profile not loaded (or already released)
	end
	local capacity = DataManager.Get(player, "WoodCapacity") or WoodCapacityConfig.BaseCapacity

	-- Only the part that fits under the capacity is granted. The swings were
	-- still spent above: the tree really was chopped, it just had nowhere to go.
	local granted = math.clamp(level.Wood, 0, math.max(capacity - wood, 0))
	if granted <= 0 then
		Notify.Send(player, "error", "Wood is full! Upgrade your capacity")
		return
	end

	if not DataManager.Add(player, "Wood", granted) then
		return
	end
	Notify.Send(player, "success", if granted < level.Wood then `+{granted} Wood (Full)` else `+{granted} Wood`)
end

-- The HUD's Auto Swing toggle. Nothing on the server acts on this - swings
-- still arrive as ordinary TreeSwing events and go through the same TakeSwing
-- allowance - it's stored only so the choice survives a rejoin, and so the
-- client's icon has one value to follow instead of guessing.
local function OnSetAutoSwing(player: Player, enabled: any)
	if typeof(enabled) ~= "boolean" then
		return
	end
	-- No profile check: DataManager.Set already no-ops on an unloaded profile.
	DataManager.Set(player, "AutoSwing", enabled)
end

------------------------------------------------------------------------

local function WatchPlayer(player: Player)
	local function OnChild(child: Instance)
		if child:IsA("Backpack") then
			WatchContainer(child)
		end
	end
	for _, child in player:GetChildren() do
		OnChild(child)
	end
	player.ChildAdded:Connect(OnChild)

	if player.Character then
		WatchContainer(player.Character)
	end
	player.CharacterAdded:Connect(WatchContainer)
end

function TreesService.Start()
	-- fixing the StarterPack copy means every player's copy starts out right
	WatchContainer(StarterPack)
	for _, player in Players:GetPlayers() do
		WatchPlayer(player)
	end
	Players.PlayerAdded:Connect(WatchPlayer)

	Net:Connect(RemoteConfig.Trees.Swing.Name, OnSwing)
	Net:Connect(RemoteConfig.Trees.TreeBroken.Name, OnTreeBroken)
	Net:Connect(RemoteConfig.Trees.SetAutoSwing.Name, OnSetAutoSwing)

	Players.PlayerRemoving:Connect(function(player)
		allowances[player] = nil
		swingBank[player] = nil
	end)
end

return TreesService
