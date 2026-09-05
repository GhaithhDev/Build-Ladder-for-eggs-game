--[[
	Owns equipping and unequipping Backpack Tools.

	Under Roblox's Server Authority model a client can no longer reparent a Tool
	onto its own character - Humanoid:EquipTool called from a LocalScript applies
	to the client's predicted character and never reaches the server, so the
	engine's RightGrip weld is never authoritatively created and the Tool's
	unanchored Handle is left free-floating. Satchel (the custom Backpack UI)
	used to equip that way; it now fires RemoteConfig.Inventory.EquipTool and
	this service performs the equip, making the server the only thing that ever
	calls EquipTool/UnequipTools.

	The result is published as InventoryConfig.EQUIPPED_TOOL_ATTRIBUTE on the
	Player - the ToolId of whatever is held, or nil. That attribute, not
	tool.Parent == Character, is what both sides read: the client renders slot
	borders from it, and GetEquippedTool answers "what is this player holding?"
	for server code that used to guess with FindFirstChildOfClass("Tool").
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local InventoryConfig = require(ReplicatedStorage.Shared.Configs.InventoryConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

local EquipService = {}

-- One Trove per player holding the watch on whatever they're currently
-- holding, so a Tool destroyed out from under us (InventoryService.RemoveEgg
-- does exactly that once an egg is placed) can't leave a stale ToolId behind.
local equippedTroves: { [Player]: any } = {}

local function GetToolId(tool: Instance): string?
	local toolId = tool:GetAttribute(InventoryConfig.TOOL_ID_ATTRIBUTE)
	return typeof(toolId) == "string" and toolId or nil
end

-- Accepts either the Player or their character rig, since callers on the
-- gameplay side (place-egg / place-animal validation) only ever hold the rig.
local function ResolvePlayer(from: Player | Model): Player?
	if typeof(from) == "Instance" then
		if from:IsA("Player") then
			return from
		end
		if from:IsA("Model") then
			return Players:GetPlayerFromCharacter(from)
		end
	end
	return nil
end

local function ClearWatch(player: Player)
	local trove = equippedTroves[player]
	if trove then
		trove:Destroy()
		equippedTroves[player] = nil
	end
end

local function SetEquippedAttribute(player: Player, toolId: string?)
	player:SetAttribute(InventoryConfig.EQUIPPED_TOOL_ATTRIBUTE, toolId)
end

-- Publishes the equip and starts watching the Tool. A Tool leaving the
-- character - destroyed, or moved back to the Backpack by anything other than
-- this service - drops the attribute, so the hotbar can never render a slot as
-- equipped against something the player isn't holding.
local function TrackEquipped(player: Player, tool: Tool)
	ClearWatch(player)

	local toolId = GetToolId(tool)
	SetEquippedAttribute(player, toolId)
	if not toolId then
		return
	end

	local trove = Trove.new()
	equippedTroves[player] = trove
	trove:Add(tool.AncestryChanged:Connect(function()
		if tool.Parent ~= player.Character then
			if player:GetAttribute(InventoryConfig.EQUIPPED_TOOL_ATTRIBUTE) == toolId then
				SetEquippedAttribute(player, nil)
			end
			ClearWatch(player)
		end
	end))
end

-- The authoritative "what is this player holding?". Answers from the published
-- attribute rather than the first Tool under the character: an equipped bat and
-- an equipped egg are both Tools parented to the rig, and child order decided
-- which one FindFirstChildOfClass returned.
function EquipService.GetEquippedTool(from: Player | Model): Tool?
	local player = ResolvePlayer(from)
	if not player then
		return nil
	end

	local toolId = player:GetAttribute(InventoryConfig.EQUIPPED_TOOL_ATTRIBUTE)
	local character = player.Character
	if typeof(toolId) ~= "string" or not character then
		return nil
	end

	for _, child in character:GetChildren() do
		if child:IsA("Tool") and GetToolId(child) == toolId then
			return child
		end
	end

	-- Attribute outlived its Tool (destroyed between ticks, or a respawn that
	-- rebuilt the Backpack). Self-heal rather than answer with a stale id.
	SetEquippedAttribute(player, nil)
	return nil
end

function EquipService.Unequip(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:UnequipTools()
	end

	ClearWatch(player)
	SetEquippedAttribute(player, nil)
end

-- toolId is the only thing the client gets to name - never an instance
-- reference, so a crafted remote call can't reach a Tool the player doesn't own.
-- The Tool has to be sitting in their own Backpack for the equip to happen.
function EquipService.Equip(player: Player, toolId: string): boolean
	if typeof(toolId) ~= "string" or toolId == "" then
		return false
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end

	if player:GetAttribute(InventoryConfig.EQUIPPED_TOOL_ATTRIBUTE) == toolId then
		return true -- already holding it; nothing to do
	end

	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return false
	end

	local tool: Tool? = nil
	for _, child in backpack:GetChildren() do
		if child:IsA("Tool") and GetToolId(child) == toolId then
			tool = child
			break
		end
	end
	if not tool then
		return false
	end

	-- EquipTool unequips whatever else is held first, so this is the whole
	-- swap - no UnequipTools call in front of it.
	humanoid:EquipTool(tool)
	if tool.Parent ~= character then
		return false
	end

	TrackEquipped(player, tool)
	return true
end

local function SetupPlayer(player: Player)
	SetEquippedAttribute(player, nil)

	player.CharacterAdded:Connect(function()
		-- InventoryService.GiveInventoryTools and BatsService.giveBat destroy
		-- and rebuild every Tool on respawn, so nothing carried over is still
		-- the instance this id named.
		ClearWatch(player)
		SetEquippedAttribute(player, nil)
	end)

	player.CharacterRemoving:Connect(function()
		ClearWatch(player)
		SetEquippedAttribute(player, nil)
	end)
end

function EquipService.Start(Services)
	for _, player in Players:GetPlayers() do
		SetupPlayer(player)
	end
	Players.PlayerAdded:Connect(SetupPlayer)
	Players.PlayerRemoving:Connect(ClearWatch)

	Net:Connect(RemoteConfig.Inventory.EquipTool.Name, function(player: Player, toolId: string)
		EquipService.Equip(player, toolId)
	end)

	Net:Connect(RemoteConfig.Inventory.UnequipTool.Name, function(player: Player)
		EquipService.Unequip(player)
	end)
end

return EquipService
