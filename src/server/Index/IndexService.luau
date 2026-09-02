--[[
	IndexService

	Backs the AnimalIndex UI: reports which animals a player has ever
	discovered (hatched at least once - see InventoryService.GrantAnimal) and
	which per-biome completion rewards they've claimed, then validates and
	pays out a claim. IndexConfig.GetAnimalsForArea derives "what animals
	live in this biome" from EggsConfig's egg pools, so this service never
	needs its own copy of that list.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local IndexConfig = require(ReplicatedStorage.Shared.Configs.IndexConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Services
local CurrencyService = require(ServerScriptService.Server.Currency.CurrencyService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local TreadmillService = require(ServerScriptService.Server.Plot.TreadmillService)

local OWNED_CATEGORY = "ClaimedIndexRewards"

local IndexService = {}

local function getStatus(player: Player)
	local data = DataManager.GetData(player)
	return {
		Discovered = (data and data.DiscoveredAnimals) or {},
		ClaimedBiomes = (data and data.ClaimedIndexRewards) or {},
	}
end

local function isBiomeComplete(player: Player, area: string): boolean
	local animals = IndexConfig.GetAnimalsForArea(area)
	if #animals == 0 then
		return false
	end
	for _, animalName in animals do
		if not DataManager.Owns(player, "DiscoveredAnimals", animalName) then
			return false
		end
	end
	return true
end

local function claimBiomeReward(player: Player, biomeButtonName: string): boolean
	local area = biomeButtonName and IndexConfig.BiomeButtonToArea[biomeButtonName]
	if not area then
		return false
	end

	if DataManager.Owns(player, OWNED_CATEGORY, area) then
		Net:RemoteEvent(RemoteConfig.Notifications.Notify.Name):FireClient(player, "error", "You've already claimed this reward!")
		return false
	end

	if not isBiomeComplete(player, area) then
		Net:RemoteEvent(RemoteConfig.Notifications.Notify.Name):FireClient(player, "error", "Discover every animal in this biome first!")
		return false
	end

	local reward = IndexConfig.RewardsPerBiome[area]
	if not reward then
		return false
	end

	DataManager.SetOwned(player, OWNED_CATEGORY, area, true)

	CurrencyService.Add(player, reward.Cash)
	DataManager.Add(player, "Speed", reward.Speed)
	TreadmillService.ApplySpeed(player)

	Net:RemoteEvent(RemoteConfig.Notifications.Notify.Name):FireClient(player, "success", `Biome complete! Reward claimed.`)
	return true
end

function IndexService.Start(Services)
	TreadmillService = Services.TreadmillService
	CurrencyService = Services.CurrencyService

	Net:Handle(RemoteConfig.AnimalIndex.GetStatus.Name, getStatus)
	Net:Handle(RemoteConfig.AnimalIndex.ClaimBiomeReward.Name, claimBiomeReward)
end

return IndexService
