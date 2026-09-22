--[[
	WoodProductService

	The WoodProduct dev product: one purchase fills Wood up to the player's
	PlayerData.WoodCapacity (WoodProductConfig.AmountFor):
	  - Wood already at capacity: the prompt is refused with a toast, so nobody
	    pays for Wood with nowhere to go.
	  - Otherwise: the fill is worked out again at fulfilment, since a tree can
	    finish between the prompt and the payment.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WoodCapacityConfig = require(ReplicatedStorage.Shared.Configs.WoodCapacityConfig)
local WoodProductConfig = require(ReplicatedStorage.Shared.Configs.WoodProductConfig)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)

local WOOD_FULL_MESSAGE = "Wood is full! Upgrade your capacity" -- TreesService's wording

local WoodProductService = {}

-- How much Wood still fits under the player's capacity - what a purchase
-- fills - or nil if their profile isn't loaded (or was already released).
local function roomLeft(player: Player): number?
	local wood = DataManager.Get(player, "Wood")
	if wood == nil then
		return nil
	end
	local capacity = DataManager.Get(player, "WoodCapacity") or WoodCapacityConfig.BaseCapacity
	return WoodProductConfig.AmountFor(wood, capacity)
end

local function onRequestPurchase(player: Player)
	local productId = MonetizationConfig.DevProducts.WoodProduct
	if not productId or productId == 0 then
		warn("WoodProductService: DevProducts.WoodProduct is still a placeholder ProductId - replace it in MonetizationConfig before shipping")
		Notify.Send(player, "error", "Buying wood isn't available yet!")
		return
	end

	local room = roomLeft(player)
	if room == nil then
		return
	end
	if room <= 0 then
		Notify.Send(player, "error", WOOD_FULL_MESSAGE)
		return
	end

	MonetizationService.PromptPurchaseById(player, productId)
end

local function grantWood(player: Player)
	local room = roomLeft(player)
	if room == nil then
		return
	end

	if room <= 0 then
		Notify.Send(player, "error", WOOD_FULL_MESSAGE)
		return
	end

	if not DataManager.Add(player, "Wood", room) then
		return
	end
	Notify.Send(player, "success", `+{room} Wood (Full)`)
end

function WoodProductService.Start()
	local productId = MonetizationConfig.DevProducts.WoodProduct
	if productId and productId ~= 0 then
		MonetizationService.RegisterConsumable(productId, grantWood)
	end

	Net:Connect(RemoteConfig.Wood.RequestPurchase.Name, onRequestPurchase)
end

return WoodProductService
