--[[
	PacksService

	Sells the Shop's one-shot Money and Speed packs (Shop.ScrollingFrame's
	PurchaseMoneyFrame / PurchaseSpeedFrame). Both sections are structurally
	identical, so one service drives both off PacksConfig, whose lists are
	positionally matched to MonetizationConfig.DevProducts.MoneyPack/SpeedPack
	the same way SpeedBoostConfig matches DevProducts.SpeedBoost.

	The client only ever sends a section name and an index - the granted amount
	is looked up server-side from PacksConfig, never taken from the request.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local PacksConfig = require(ReplicatedStorage.Shared.Configs.PacksConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)

local PacksService = {}

-- Injected in Start() from the Services table rather than require()d directly,
-- the same way IndexService takes both of these - avoids a require cycle.
local CurrencyService
local TreadmillService

local function grantMoneyPack(player: Player, amount: number)
	CurrencyService.Add(player, amount)
	Net:RemoteEvent(RemoteConfig.Notifications.Notify.Name):FireClient(player, "success", `+{NumberFormat.Format(amount)} Cash!`)
end

local function grantSpeedPack(player: Player, amount: number)
	DataManager.Add(player, "Speed", amount)
	TreadmillService.ApplySpeed(player)
	Net:RemoteEvent(RemoteConfig.Notifications.Notify.Name):FireClient(player, "success", `+{NumberFormat.Format(amount)} Speed!`)
end

local SECTIONS = {
	Money = { Entries = PacksConfig.Money, ProductsKey = "MoneyPack", Grant = grantMoneyPack },
	Speed = { Entries = PacksConfig.Speed, ProductsKey = "SpeedPack", Grant = grantSpeedPack },
}

local function onRequestPackPurchase(player: Player, packType: string, index: number)
	local section = SECTIONS[packType]
	if not section then
		return
	end

	index = tonumber(index) :: number
	local entry = index and section.Entries[index]
	if not entry then
		return
	end

	local products = MonetizationConfig.DevProducts[section.ProductsKey]
	local productId = products and products[index]
	if not productId or productId == 0 then
		warn(`PacksService: DevProducts.{section.ProductsKey} has no valid ProductId for pack {index} - replace it in MonetizationConfig before shipping`)
		Net:RemoteEvent(RemoteConfig.Notifications.Notify.Name):FireClient(player, "error", "That pack isn't available yet!")
		return
	end

	MonetizationService.PromptPurchaseById(player, productId)
end

function PacksService.Start(Services)
	CurrencyService = Services.CurrencyService
	TreadmillService = Services.TreadmillService

	for _, section in SECTIONS do
		local products = MonetizationConfig.DevProducts[section.ProductsKey]
		if not products then
			continue
		end

		for index, productId in products do
			local entry = section.Entries[index]
			if entry and productId ~= 0 then
				MonetizationService.RegisterConsumable(productId, function(player: Player)
					section.Grant(player, entry.Amount)
				end)
			end
		end
	end

	Net:Connect(RemoteConfig.Shop.RequestPackPurchase.Name, onRequestPackPurchase)
end

return PacksService
