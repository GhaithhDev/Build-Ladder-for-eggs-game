--[[
	WoodCapacityService

	Sells PlayerData.WoodCapacity from the UpgradesShop's UpgradeStorage panel,
	three ways:
	  * RequestWoodCapacityUpgrade(count)  Cash, count of 1 or 10
	  * RequestWoodCapacityRobux           prompts the WoodCapacity10 dev product
	  * the WoodCapacity10 receipt itself  grants +10, re-derived at fulfilment

	The hard cap, then the Cash cost from WoodCapacityConfig.UpgradeCostFor, then
	a bump to WoodCapacity. Same shape as PlotUpgradeService, with the price
	coming from a formula instead of a per-level table. The shop's buttons
	(UpgradesShopController) read the same config for their labels, so what they
	show is what gets charged here.

	A bulk buy is priced as the sum of the individual steps and clamps at
	MaxCapacity - buying 10 with 3 left charges for 3 and grants 3, rather than
	refusing or overcharging.

	The stat itself is only read by TreesService (as the ceiling on each tree's
	Wood grant); it doesn't gate spending in BuildLadderService.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WoodCapacityConfig = require(ReplicatedStorage.Shared.Configs.WoodCapacityConfig)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Services
local AffordabilityService = require(ServerScriptService.Server.Currency.AffordabilityService)
local CurrencyService = require(ServerScriptService.Server.Currency.CurrencyService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)
local PainPointOffersService = require(ServerScriptService.Server.Monetization.PainPointOffersService)
local TutorialService = require(ServerScriptService.Server.Tutorial.TutorialService)

-- What the Robux product grants. Named rather than inlined so the product id's
-- "+10" label, the config entry and this can't drift apart.
local ROBUX_PRODUCT_CAPACITY = 10

-- The counts the Cash buttons offer. Anything else is a forged request.
local ALLOWED_COUNTS = { [1] = true, [10] = true }

local WoodCapacityService = {}

-- Raises the stat and reports the new value, clamped at MaxCapacity. Shared by
-- the Cash and Robux paths so both clamp identically.
local function GrantCapacity(player: Player, capacity: number, amount: number): number
	local newCapacity = math.min(capacity + amount, WoodCapacityConfig.MaxCapacity)
	DataManager.Set(player, "WoodCapacity", newCapacity)
	AffordabilityService.Refresh(player, "WoodCapacity")
	return newCapacity
end

local function OnRequestUpgrade(player: Player, count: any)
	-- Default to 1 so an argument-less call (the old HUD button's shape) still
	-- means "buy one" rather than erroring.
	count = if count == nil then 1 else count
	if not ALLOWED_COUNTS[count] then
		return -- not a count either button sends
	end

	local capacity = DataManager.Get(player, "WoodCapacity")
	if not capacity then
		return -- profile not loaded (or already released)
	end

	local cost, granted = WoodCapacityConfig.UpgradeCostFor(capacity, count)
	if granted <= 0 then
		return -- already at MaxCapacity; the button reads "MAX" so this is a stale click
	end

	if not CurrencyService.TrySpend(player, BigNumber.New(cost)) then
		Notify.Send(player, "error", "Not Enough Money")
		PainPointOffersService.OfferCash(player, cost)
		return
	end

	local newCapacity = GrantCapacity(player, capacity, granted)
	Notify.Send(player, "success", `Wood capacity is now {newCapacity}!`)
	TutorialService.CompleteSection(player, "UpgradeCapacity")
end

local function OnRequestRobux(player: Player)
	local productId = MonetizationConfig.DevProducts.WoodCapacity10
	if not productId or productId == 0 then
		warn(
			"WoodCapacityService: DevProducts.WoodCapacity10 is still a placeholder ProductId - replace it in MonetizationConfig before shipping"
		)
		Notify.Send(player, "error", "That upgrade isn't purchasable yet!")
		return
	end

	local capacity = DataManager.Get(player, "WoodCapacity")
	if not capacity then
		return
	end
	if WoodCapacityConfig.IsMaxed(capacity) then
		Notify.Send(player, "error", "Your wood storage is already maxed!")
		return
	end

	MonetizationService.PromptPurchaseById(player, productId)
end

-- Reads the capacity fresh rather than trusting anything from the request, the
-- way WoodProductService does - the receipt can arrive long after the prompt.
local function GrantRobuxUpgrade(player: Player)
	local capacity = DataManager.Get(player, "WoodCapacity")
	if not capacity then
		return
	end

	local newCapacity = GrantCapacity(player, capacity, ROBUX_PRODUCT_CAPACITY)
	Notify.Send(player, "success", `Wood capacity is now {newCapacity}!`)
	TutorialService.CompleteSection(player, "UpgradeCapacity")
end

-- For the "!" over the Hub's UpgradeShop: the next +1's target and price, or
-- nothing at max. The id is the capacity being bought, so the mark re-pops each
-- time the target moves on.
local function GetNextAffordable(player: Player): (string?, number?)
	local capacity = DataManager.Get(player, "WoodCapacity")
	local cost = capacity and WoodCapacityConfig.UpgradeCost(capacity)
	if not cost then
		return nil, nil
	end
	return tostring(capacity + WoodCapacityConfig.CapacityPerUpgrade), cost
end

function WoodCapacityService.Start()
	Net:Connect(RemoteConfig.Wood.RequestCapacityUpgrade.Name, OnRequestUpgrade)
	Net:Connect(RemoteConfig.Wood.RequestCapacityRobux.Name, OnRequestRobux)

	local productId = MonetizationConfig.DevProducts.WoodCapacity10
	if productId and productId ~= 0 then
		-- confirmSave: the grant is cumulative and persisted, so a crash before
		-- the next autosave would silently eat a paid purchase.
		MonetizationService.RegisterConsumable(productId, GrantRobuxUpgrade, true)
	end

	AffordabilityService.Register("WoodCapacity", "You can now upgrade your wood storage!", GetNextAffordable)
end

return WoodCapacityService
