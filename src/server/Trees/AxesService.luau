--[[
	AxesService

	The Axe Shop (Main.Frames.AxesFrame, driven by AxesController): axes bought
	with Cash or Robux and one equipped at a time. Owns two things:

	  1. Buying and equipping. Ownership rides on the generic
	     MonetizationService.OwnsPass store under the "Axes" category, exactly
	     like TrailsAndAurasService, so a Robux purchase through
	     MonetizationConfig.GamePasses.Axes needs no fulfilment code of its own -
	     ProcessReceipt's generic GamePass path already grants it. The default
	     axe (AxesConfig.DEFAULT_AXE) is free and always owned. Equipping a
	     different axe swaps it for the held one; there's no unequip, so there's
	     never a moment with no axe. Buying an axe (Cash or Robux) equips it on
	     the spot, through the same pass-granted hook that refreshes the "!".
	  2. Granting: every player holds exactly one axe Tool, cloned from
	     ReplicatedStorage.Shared.Assets.Axes and re-derived from their profile
	     on join, on every respawn and on every equip - the same shape as
	     BatsService.giveBat. Which one is PlayerData.EquippedAxe ("" = the
	     default). The clone is renamed to TreesConfig.Axe.ToolName so
	     AxeController/TreesService keep recognising it, tagged with an "AxeId"
	     attribute so the client can look up its damage, and a "Rarity" attribute
	     the Satchel hotbar colours its name by.

	What an axe changes is its Damage and Cooldown (AxesConfig): TreeController
	and AxeController apply them per swing, TreesService validates swings and
	breaks against them.

	Also registers the cheapest unowned axe with AffordabilityService, which
	fires the "You can now buy a new axe!" toast and drives the "!" over the
	Hub's AxesShop sign; every grant (Cash or Robux) refreshes it through
	MonetizationService.RegisterPassGrantedHandler.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local AxesConfig = require(ReplicatedStorage.Shared.Configs.AxesConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TreesConfig = require(ReplicatedStorage.Shared.Configs.TreesConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local AffordabilityService = require(ServerScriptService.Server.Currency.AffordabilityService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)
local PainPointOffersService = require(ServerScriptService.Server.Monetization.PainPointOffersService)
local TreesService = require(ServerScriptService.Server.Trees.TreesService)
local TutorialService = require(ServerScriptService.Server.Tutorial.TutorialService)
-- Injected in Start() from the Services table rather than require()d directly,
-- the same way TrailsAndAurasService takes it.
local CurrencyService

-- FindFirstChild rather than a direct index: the folder is authored by
-- tools/GenerateAxeTools.lua, and a place that hasn't run it yet should boot
-- (with a warning per grant) instead of failing every service's require.
local AXE_ASSETS = ReplicatedStorage.Shared.Assets:FindFirstChild("Axes")

-- MonetizationService.OwnsPass category - also the MonetizationConfig.GamePasses
-- key, which is what lets ProcessReceipt map a Robux purchase back here.
local OWNED_CATEGORY = "Axes"
local AXE_ID_ATTRIBUTE = "AxeId"
-- Read by the Satchel hotbar (SatchelInit's assignToolData) to pick the
-- Assets.Gradients gradient for the tool's name.
local RARITY_ATTRIBUTE = "Rarity"
-- How long a forced equip waits for the avatar to finish applying before it
-- equips anyway (see equipWhenReady).
local APPEARANCE_WAIT_SECONDS = 10
-- Set on an axe giveAxe is taking back, so its loss watch knows the Destroy
-- was deliberate and doesn't re-grant.
local REPLACING_ATTRIBUTE = "AxeReplacing"

local AxesService = {}

local function isOwned(player: Player, axeId: string): boolean
	return axeId == AxesConfig.DEFAULT_AXE or MonetizationService.OwnsPass(player, OWNED_CATEGORY, axeId)
end

local function getEquipped(player: Player): string
	return AxesConfig.Resolve(DataManager.Get(player, "EquippedAxe"))
end

local function getStatus(player: Player)
	local owned = {}
	for id in AxesConfig.Items do
		owned[id] = isOwned(player, id)
	end
	return {
		Owned = owned,
		Equipped = getEquipped(player),
	}
end

-- The cheapest axe the player doesn't own yet, for the "You can now buy a new
-- axe!" cue and the tutorial's BuyAxe cash grant - nil once they own them all.
-- The free default is always owned so it can never be the answer. Ties break
-- on id so the target is stable.
function AxesService.GetCheapestUnowned(player: Player): (string?, number?)
	local bestId: string?, bestCost: number?
	for id, item in AxesConfig.Items do
		if isOwned(player, id) then
			continue
		end
		if not bestCost or item.CashCost < bestCost or (item.CashCost == bestCost and id < bestId) then
			bestId, bestCost = id, item.CashCost
		end
	end
	return bestId, bestCost
end

------------------------------------------------------------------------
-- Granting
------------------------------------------------------------------------

local function isAxe(instance: Instance): boolean
	return instance:IsA("Tool") and instance.Name == TreesConfig.Axe.ToolName
end

local function hasAxe(player: Player): boolean
	for _, container in { player:FindFirstChildOfClass("Backpack"), player.Character } do
		for _, child in container:GetChildren() do
			if isAxe(child) then
				return true
			end
		end
	end
	return false
end

-- An equipped axe hangs off nothing but the engine's RightGrip on RightHand. If
-- the avatar's body parts land after the equip, RightHand is replaced, the grip
-- goes with it and is never rebuilt, and the unanchored axe falls out of the
-- world - where the engine deletes the whole Tool. That is how new players lost
-- the axe the tutorial had just put in their hand. So a forced equip waits for
-- the appearance first (capped, so a failed appearance load still equips), and
-- only equips if nothing has moved on meanwhile.
local function equipWhenReady(player: Player, character: Model, tool: Tool)
	local deadline = os.clock() + APPEARANCE_WAIT_SECONDS
	while not player:HasAppearanceLoaded() and os.clock() < deadline do
		task.wait(0.1)
	end

	if player.Character ~= character or tool.Parent ~= player:FindFirstChildOfClass("Backpack") then
		return -- respawned, replaced by a newer giveAxe, or already equipped
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		humanoid:EquipTool(tool)
	end
end

local giveAxe

-- The backstop for anything else that loses the axe (the grip case above on a
-- slow-enough appearance, a fall through the map): once it's gone from both the
-- Backpack and the character, hand a new one over instead of leaving the player
-- without one until they respawn. giveAxe's own take-backs are marked and skipped.
local function watchForLoss(player: Player, tool: Tool)
	tool.AncestryChanged:Connect(function(_, parent)
		if parent or tool:GetAttribute(REPLACING_ATTRIBUTE) then
			return
		end
		task.defer(function()
			if player:IsDescendantOf(Players) and not hasAxe(player) then
				giveAxe(player)
			end
		end)
	end)
end

function giveAxe(player: Player)
	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end

	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return
	end

	-- Take back whatever axe they have, remembering whether it was in hand so a
	-- switch made from the shop mid-chop puts the new one straight into the hand.
	local character = player.Character
	local wasHolding = false
	for _, container in { backpack, character } do
		if not container then
			continue
		end
		for _, tool in container:GetChildren() do
			if isAxe(tool) then
				wasHolding = wasHolding or container == character
				tool:SetAttribute(REPLACING_ATTRIBUTE, true)
				tool:Destroy()
			end
		end
	end

	local axeId = getEquipped(player)
	local item = AxesConfig.Items[axeId]
	local template = AXE_ASSETS and AXE_ASSETS:FindFirstChild(axeId)
	if not (template and template:IsA("Tool")) then
		warn(`AxesService: no Tool named {axeId} under ReplicatedStorage.Shared.Assets.Axes - run tools/GenerateAxeTools.lua`)
		return
	end

	local tool = template:Clone()
	tool.Name = TreesConfig.Axe.ToolName
	tool.TextureId = item.Image
	tool:SetAttribute(AXE_ID_ATTRIBUTE, axeId)
	tool:SetAttribute(RARITY_ATTRIBUTE, item.Rarity)
	-- Like the bat: Backspace would otherwise throw it on the ground, and a loose
	-- axe falls through the map.
	tool.CanBeDropped = false
	TreesService.PrepareAxe(tool)
	tool.Parent = backpack
	watchForLoss(player, tool)

	-- The tutorial's first step is "chop a tree", which reads as broken with the
	-- axe sitting unselected in the hotbar - so that step gets the axe put in
	-- the hand the same way a mid-chop shop switch does. The check lives here
	-- rather than only in TutorialService's hook so a death mid-step doesn't
	-- drop it back to the backpack: this runs again on every CharacterAdded.
	-- Spawned: on a fresh character equipWhenReady waits for the appearance, and
	-- setupPlayer's first grant mustn't hold up its CharacterAdded connect.
	if character and (wasHolding or TutorialService.GetActiveSection(player) == "ChopTrees") then
		task.spawn(equipWhenReady, player, character, tool)
	end
end

-- Puts the axe they already have into their hand, for TutorialService's
-- ChopTrees hook. Separate from giveAxe because the hook can land either side
-- of it: whichever of the two resumes second is the one that equips. Through
-- equipWhenReady for the same appearance reason, since this runs at join.
function AxesService.EquipToHand(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (humanoid and humanoid.Health > 0) then
		return -- no character yet; giveAxe's CharacterAdded pass covers it
	end

	-- Already in hand: re-equipping would only re-fire AxeController.Equip.
	for _, tool in character:GetChildren() do
		if isAxe(tool) then
			return
		end
	end

	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return
	end
	for _, tool in backpack:GetChildren() do
		if isAxe(tool) then
			task.spawn(equipWhenReady, player, character, tool)
			return
		end
	end
end

------------------------------------------------------------------------
-- Buying and equipping
------------------------------------------------------------------------

local function onBuyWithCash(player: Player, axeId: any): boolean
	local item = typeof(axeId) == "string" and AxesConfig.Items[axeId]
	if not item then
		Notify.Send(player, "error", "That axe doesn't exist.")
		return false
	end

	if isOwned(player, axeId) then
		Notify.Send(player, "error", `You already own the {item.Name}!`)
		return false
	end

	-- Cash is a BigNumber, so the affordability compare and the deduction both
	-- go through TrySpend - same as TrailsAndAurasService.
	if not CurrencyService.TrySpend(player, BigNumber.New(item.CashCost)) then
		Notify.Send(player, "error", `You need ${NumberFormat.Format(item.CashCost)} to buy the {item.Name}!`)
		PainPointOffersService.OfferCash(player, item.CashCost)
		return false
	end

	MonetizationService.GrantPass(player, OWNED_CATEGORY, axeId)
	Notify.Send(player, "success", `Purchased the {item.Name}!`)
	return true
end

local function onRequestRobuxPurchase(player: Player, axeId: any)
	local item = typeof(axeId) == "string" and AxesConfig.Items[axeId]
	if not item then
		Notify.Send(player, "error", "That axe doesn't exist.")
		return
	end

	local passes = MonetizationConfig.GamePasses[OWNED_CATEGORY]
	local productId = passes and passes[axeId]
	if not productId or productId == 0 then
		Notify.Send(player, "error", "That axe isn't purchasable with Robux yet.")
		return
	end

	if isOwned(player, axeId) then
		Notify.Send(player, "error", `You already own the {item.Name}!`)
		return
	end

	MonetizationService.PromptPurchaseById(player, productId)
end

-- Equipping replaces whatever axe is held (giveAxe takes the old one back), so
-- there's no separate unequip. Equipping the one already in hand is a no-op.
-- Shared by the shop's Equip button and the auto-equip on purchase; callers
-- check ownership first.
local function equip(player: Player, axeId: string): boolean
	if getEquipped(player) == axeId then
		return false
	end

	if not DataManager.Set(player, "EquippedAxe", axeId) then
		return false
	end
	giveAxe(player)
	return true
end

-- Equipping the one already in hand is a no-op - the shop shows that card's
-- EquippedLabel instead of a button anyway.
local function onEquip(player: Player, axeId: any): boolean
	local item = typeof(axeId) == "string" and AxesConfig.Items[axeId]
	if not item then
		Notify.Send(player, "error", "That axe doesn't exist.")
		return false
	end

	if not isOwned(player, axeId) then
		Notify.Send(player, "error", `You don't own the {item.Name} yet!`)
		return false
	end

	if not equip(player, axeId) then
		return false
	end
	Notify.Send(player, "success", `Equipped the {item.Name}!`)
	return true
end

------------------------------------------------------------------------

local function setupPlayer(player: Player)
	giveAxe(player)
	player.CharacterAdded:Connect(function()
		giveAxe(player)
	end)
end

function AxesService.Start(Services)
	CurrencyService = Services.CurrencyService

	Net:Handle(RemoteConfig.Axes.GetStatus.Name, getStatus)
	Net:Handle(RemoteConfig.Axes.BuyWithCash.Name, onBuyWithCash)
	Net:Connect(RemoteConfig.Axes.RequestRobuxPurchase.Name, onRequestRobuxPurchase)
	Net:Handle(RemoteConfig.Axes.Equip.Name, onEquip)

	AffordabilityService.Register("Axe", "You can now buy a new axe!", AxesService.GetCheapestUnowned)
	-- One hook per axe covers both onBuyWithCash's GrantPass and a Robux grant
	-- out of ProcessReceipt, so a new axe goes straight into the hand either way,
	-- the "!" moves on to the next axe either way - and the tutorial's BuyAxe
	-- step counts either way too. Equip runs first: it doesn't yield once the
	-- profile is loaded, so a Cash purchase's reply already reports the new axe
	-- as equipped and the shop's refresh shows EquippedLabel, not Equip.
	for id in AxesConfig.Items do
		MonetizationService.RegisterPassGrantedHandler(OWNED_CATEGORY, id, function(player)
			equip(player, id)
			AffordabilityService.Refresh(player, "Axe")
			TutorialService.CompleteSection(player, "BuyAxe")
		end)
	end

	for _, player in Players:GetPlayers() do
		task.spawn(setupPlayer, player)
	end
	Players.PlayerAdded:Connect(setupPlayer)
end

return AxesService
