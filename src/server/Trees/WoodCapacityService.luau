--[[
	WoodCapacityService

	Validates + applies RequestWoodCapacityUpgrade: the hard cap, then the Cash
	cost from WoodCapacityConfig.UpgradeCost, then bumps PlayerData.WoodCapacity
	by CapacityPerUpgrade. Same shape as PlotUpgradeService, with the price
	coming from a formula instead of a per-level table. The client's button
	(UpgradeCapacityController) reads the same config for its label, so what it
	shows is what gets charged here.

	The stat itself is only read by TreesService (as the ceiling on each tree's
	Wood grant); it doesn't gate spending in BuildLadderService.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WoodCapacityConfig = require(ReplicatedStorage.Shared.Configs.WoodCapacityConfig)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Services
local CurrencyService = require(ServerScriptService.Server.Currency.CurrencyService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local PainPointOffersService = require(ServerScriptService.Server.Monetization.PainPointOffersService)
local TutorialService = require(ServerScriptService.Server.Tutorial.TutorialService)

local WoodCapacityService = {}

local function OnRequestUpgrade(player: Player)
	local capacity = DataManager.Get(player, "WoodCapacity")
	if not capacity then
		return -- profile not loaded (or already released)
	end

	local cost = WoodCapacityConfig.UpgradeCost(capacity)
	if not cost then
		return -- already at MaxCapacity; the button reads "MAX" so this is a stale click
	end

	if not CurrencyService.TrySpend(player, BigNumber.New(cost)) then
		Notify.Send(player, "error", "Not Enough Money")
		PainPointOffersService.OfferCash(player, cost)
		return
	end

	local newCapacity = math.min(capacity + WoodCapacityConfig.CapacityPerUpgrade, WoodCapacityConfig.MaxCapacity)
	DataManager.Set(player, "WoodCapacity", newCapacity)
	Notify.Send(player, "success", `Wood capacity is now {newCapacity}!`)
	TutorialService.CompleteSection(player, "UpgradeCapacity")
end

function WoodCapacityService.Start()
	Net:Connect(RemoteConfig.Wood.RequestCapacityUpgrade.Name, OnRequestUpgrade)
end

return WoodCapacityService
