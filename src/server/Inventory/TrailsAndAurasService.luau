--[[
	TrailsAndAurasService

	Cosmetic Trails and Auras, bought with Cash or Robux and equipped one of
	each at a time (Main.Frames["Aura/Trail"]). Ownership rides on the generic
	MonetizationService.OwnsPass store under the "Trails"/"Auras" categories, so
	Robux purchases need no fulfilment code of their own - ProcessReceipt's
	generic GamePass path already grants them.

	Each equipped item also multiplies Speed gained on the treadmill; see
	GetSpeedMultiplier, consumed by TreadmillService.TickSpeedGain.

	Also registers the cheapest unowned trail and aura with
	AffordabilityService (keys "Trail"/"Aura"), which fires the "You can now
	buy a new trail/aura!" toasts and drives the "!" over the Hub's Aura &
	Trail Shop sign; every grant (Cash or Robux) refreshes it through
	MonetizationService.RegisterPassGrantedHandler.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TrailsConfig = require(ReplicatedStorage.Shared.Configs.TrailsConfig)
local AurasConfig = require(ReplicatedStorage.Shared.Configs.AurasConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local AffordabilityService = require(ServerScriptService.Server.Currency.AffordabilityService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)

local TRAIL_ASSETS = ReplicatedStorage.Shared.Assets.Trails
local AURA_ASSETS = ReplicatedStorage.Shared.Assets.Auras

-- Every Trail template's Folder contains children with these exact fixed
-- names (only Color/etc differ per trail) - lets cleanup find and remove
-- whichever trail is currently equipped without needing to track which one.
local TRAIL_PART_NAMES = { "Attachment0", "Attachment1", "TrailEffect" }
local AURA_PART_NAME = "AuraEffect"

local TrailsAndAurasService = {}

-- Injected in Start() from the Services table rather than require()d directly,
-- the same way IndexService and PacksService take it.
local CurrencyService

local function getConfig(category: string)
	if category == "Trail" then
		return TrailsConfig
	elseif category == "Aura" then
		return AurasConfig
	end
	return nil
end

local function getEquippedKey(category: string): string
	return category == "Trail" and "EquippedTrail" or "EquippedAura"
end

-- Maps the Net-remote "Trail"/"Aura" category strings to the plural
-- MonetizationConfig.GamePasses key names used for ownership tracking.
local function getGamePassCategory(category: string): string
	return category == "Trail" and "Trails" or "Auras"
end

-- The cheapest item in a category the player doesn't own yet, for the "You
-- can now buy a new trail/aura!" cue - nil once they own them all. Ties break
-- on id so the target is stable.
local function getCheapestUnowned(player: Player, config, gamePassCategory: string): (string?, number?)
	local bestId: string?, bestCost: number?
	for id, item in config.Items do
		if MonetizationService.OwnsPass(player, gamePassCategory, id) then
			continue
		end
		if not bestCost or item.CashCost < bestCost or (item.CashCost == bestCost and id < bestId) then
			bestId, bestCost = id, item.CashCost
		end
	end
	return bestId, bestCost
end

local function getStatus(player: Player)
	local function buildList(config, gamePassCategory)
		local list = {}
		for id, item in config.Items do
			table.insert(list, {
				Id = id,
				Name = item.Name,
				CashCost = item.CashCost,
				Multiplier = item.Multiplier,
				Owned = MonetizationService.OwnsPass(player, gamePassCategory, id),
			})
		end
		return list
	end

	return {
		Trails = buildList(TrailsConfig, "Trails"),
		Auras = buildList(AurasConfig, "Auras"),
		EquippedTrail = DataManager.Get(player, "EquippedTrail") or "",
		EquippedAura = DataManager.Get(player, "EquippedAura") or "",
	}
end

local function onBuyWithCash(player: Player, category: string, itemId: string)
	local config = getConfig(category)
	local item = config and config.Items[itemId]
	if not item then
		Notify.Send(player, "error", "That item doesn't exist.")
		return
	end

	local gamePassCategory = getGamePassCategory(category)
	if MonetizationService.OwnsPass(player, gamePassCategory, itemId) then
		Notify.Send(player, "error", `You already own {item.Name}!`)
		return
	end

	-- Cash is a BigNumber, so the affordability compare and the deduction both
	-- have to go through TrySpend - a plain `<` / Add against the profile value
	-- would be comparing/adding to a table.
	if not CurrencyService.TrySpend(player, BigNumber.New(item.CashCost)) then
		Notify.Send(player, "error", `You need ${NumberFormat.Format(item.CashCost)} to buy {item.Name}!`)
		return
	end

	MonetizationService.GrantPass(player, gamePassCategory, itemId)
	Notify.Send(player, "success", `Purchased {item.Name}!`)
end

local function onRequestRobuxPurchase(player: Player, category: string, itemId: string)
	local config = getConfig(category)
	local item = config and config.Items[itemId]
	if not item then
		Notify.Send(player, "error", "That item doesn't exist.")
		return
	end

	local gamePassCategory = getGamePassCategory(category)
	local productId = MonetizationConfig.GamePasses[gamePassCategory][itemId]
	if not productId or productId == 0 then
		Notify.Send(player, "error", "That item isn't purchasable with Robux yet.")
		return
	end

	if MonetizationService.OwnsPass(player, gamePassCategory, itemId) then
		Notify.Send(player, "error", `You already own {item.Name}!`)
		return
	end

	MonetizationService.PromptPurchaseById(player, productId)
end

local function applyEquippedVisuals(player: Player)
	local character = player.Character
	DataManager.YieldUntilLoadedOrReleased(player)
	if not player or not player.Parent then
		return 
	end
	local humanoidRootPart = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoidRootPart then
		warn(`Didn't apply the trail and aura for {player.Name} because his root part wasn't loaded yet`)
		return
	else 
		warn(`Applying trail and aura for {player.Name}`)
	end

	for _, name in TRAIL_PART_NAMES do
		local existing = humanoidRootPart:FindFirstChild(name)
		if existing then
			existing:Destroy()
		end
	end
	local existingAura = humanoidRootPart:FindFirstChild(AURA_PART_NAME)
	if existingAura then
		existingAura:Destroy()
	end

	local equippedTrail = DataManager.Get(player, "EquippedTrail") or ""
	if equippedTrail ~= "" then
		local template = TRAIL_ASSETS:FindFirstChild(equippedTrail)
		if template then
			local clone = template:Clone()
			for _, part in clone:GetChildren() do
				part.Parent = humanoidRootPart
				if part:IsA("Trail") then
					part.FaceCamera = true
				end
			end
			clone:Destroy()
		end
	end

	local equippedAura = DataManager.Get(player, "EquippedAura") or ""
	if equippedAura ~= "" then
		local template = AURA_ASSETS:FindFirstChild(equippedAura)
		if template then
			local clone = template:Clone()
			clone.Name = AURA_PART_NAME

			-- Size/position the emitter part to the character's full bounding
			-- box so the Box-shaped, LockedToPart particle emission (see
			-- ReplicatedStorage.Shared.Assets.Auras) fills the whole body
			-- instead of a single point at the HumanoidRootPart.
			local boundingCFrame, boundingSize = character:GetBoundingBox()
			clone.CFrame = boundingCFrame
			clone.Size = boundingSize
			clone.Parent = humanoidRootPart

			local weld = Instance.new("WeldConstraint")
			weld.Part0 = humanoidRootPart
			weld.Part1 = clone
			weld.Parent = clone
		end
	end
end

-- Combined Speed-gain multiplier from the equipped trail and aura. The two
-- stack multiplicatively, matching how TreadmillService.TickSpeedGain already
-- composes the speed pass and server boost. Both config helpers return 1 for
-- "" (nothing equipped) or an unknown id, so this is 1 by default.
function TrailsAndAurasService.GetSpeedMultiplier(player: Player): number
	local equippedTrail = DataManager.Get(player, "EquippedTrail") or ""
	local equippedAura = DataManager.Get(player, "EquippedAura") or ""
	return TrailsConfig.GetMultiplierForEquipped(equippedTrail) * AurasConfig.GetMultiplierForEquipped(equippedAura)
end

-- Clicking Equip on an already-equipped item unequips it instead - same
-- remote handles both, toggled off the currently-equipped id.
local function onEquipItem(player: Player, category: string, itemId: string)
	local config = getConfig(category)
	local item = config and config.Items[itemId]
	if not item then
		Notify.Send(player, "error", "That item doesn't exist.")
		return
	end

	if not MonetizationService.OwnsPass(player, getGamePassCategory(category), itemId) then
		Notify.Send(player, "error", `You don't own {item.Name} yet!`)
		return
	end

	local equippedKey = getEquippedKey(category)
	local isCurrentlyEquipped = DataManager.Get(player, equippedKey) == itemId

	if isCurrentlyEquipped then
		DataManager.Set(player, equippedKey, "")
		applyEquippedVisuals(player)
		Notify.Send(player, "success", `Unequipped {item.Name}!`)
	else
		DataManager.Set(player, equippedKey, itemId)
		applyEquippedVisuals(player)
		Notify.Send(player, "success", `Equipped {item.Name}!`)
	end
end

local function onCharacterAdded(player: Player, character: Model)
	character:WaitForChild("HumanoidRootPart", 5)
	applyEquippedVisuals(player)
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)

	if player.Character then
		onCharacterAdded(player, player.Character)
	end
end

function TrailsAndAurasService.Start(Services)
	CurrencyService = Services.CurrencyService

	Net:Handle(RemoteConfig.Inventory.GetInventoryStatus.Name, getStatus)
	Net:Handle(RemoteConfig.Inventory.BuyWithCash.Name, onBuyWithCash)
	Net:Connect(RemoteConfig.Inventory.RequestRobuxPurchase.Name, onRequestRobuxPurchase)
	Net:Handle(RemoteConfig.Inventory.EquipItem.Name, onEquipItem)

	-- One hook per item covers both onBuyWithCash's GrantPass and a Robux
	-- grant out of ProcessReceipt, so the "!" moves on to the next item either way.
	for _, entry in {
		{ Key = "Trail", Message = "You can now buy a new trail!", Config = TrailsConfig, GamePassCategory = "Trails" },
		{ Key = "Aura", Message = "You can now buy a new aura!", Config = AurasConfig, GamePassCategory = "Auras" },
	} do
		AffordabilityService.Register(entry.Key, entry.Message, function(player)
			return getCheapestUnowned(player, entry.Config, entry.GamePassCategory)
		end)
		for id in entry.Config.Items do
			MonetizationService.RegisterPassGrantedHandler(entry.GamePassCategory, id, function(player)
				AffordabilityService.Refresh(player, entry.Key)
			end)
		end
	end

	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
end

return TrailsAndAurasService
