--[[
	ShopService

	Generic Shop-side Game Pass purchasing glue - kept separate from
	MonetizationService (which stays a reusable core, not Shop-specific).
	Currently only Treadmills are sold through the Shop this way, but
	RequestGamePassPurchase/GetShopStatus are written generically over
	MonetizationConfig.GamePasses categories, not hardcoded to Treadmills.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local ShopService = {}

local function getShopStatus(player: Player)
	
	local speedPass = {}
	for passId in MonetizationConfig.GamePasses.SpeedPass do
		speedPass[passId] = MonetizationService.OwnsPass(player, "SpeedPass", passId)
	end

	return {
		SpeedPass = speedPass,
	}
end

local function onRequestGamePassPurchase(player: Player, category: string, passId: string)
	local categoryPasses = MonetizationConfig.GamePasses[category]
	local productId = categoryPasses and categoryPasses[passId]
	if not productId or productId == 0 then
		Net:RemoteEvent("Notify"):FireClient(player, "error", "That item isn't purchasable yet.")
		return
	end

	if MonetizationService.OwnsPass(player, category, passId) then
		Net:RemoteEvent("Notify"):FireClient(player, "error", `You already own {passId}!`)
		return
	end

	MonetizationService.PromptPurchaseById(player, productId)
end

function ShopService.Start()
	Net:Connect(RemoteConfig.Shop.RequestGamePassPurchase.Name, onRequestGamePassPurchase)
	Net:Handle(RemoteConfig.Shop.GetShopStatus.Name, getShopStatus)
end

return ShopService
