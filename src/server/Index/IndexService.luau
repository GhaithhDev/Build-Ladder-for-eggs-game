--[[
	IndexService

	Backs the AnimalIndex UI: reports which animals a player has ever
	discovered (hatched at least once - see InventoryService.GrantAnimal) and
	which per-animal Cash/Speed rewards they've claimed, then validates and
	pays out a claim. Biome completion (every animal in the biome discovered)
	is what unlocks that biome's bat - BatsService asks IsBiomeComplete, and
	IndexConfig.GetAnimalsForArea derives "what animals live in this biome"
	from EggsConfig's egg pools, so this service never needs its own copy of
	that list.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local IndexConfig = require(ReplicatedStorage.Shared.Configs.IndexConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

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
		Claimed = (data and data.ClaimedIndexRewards) or {},
	}
end

-- Exported: BatsService derives which bats a player can equip from this rather
-- than storing an unlock set, so the two can never disagree.
function IndexService.IsBiomeComplete(player: Player, area: string): boolean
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

local function claimAnimalReward(player: Player, animalName: string): boolean
	local reward = typeof(animalName) == "string" and IndexConfig.GetAnimalReward(animalName)
	if not reward then
		return false
	end

	if DataManager.Owns(player, OWNED_CATEGORY, animalName) then
		Notify.Send(player, "error", "You've already claimed this reward!")
		return false
	end

	if not DataManager.Owns(player, "DiscoveredAnimals", animalName) then
		Notify.Send(player, "error", "Discover this animal first!")
		return false
	end

	DataManager.SetOwned(player, OWNED_CATEGORY, animalName, true)

	CurrencyService.Add(player, reward.Cash)
	DataManager.Add(player, "Speed", reward.Speed)
	TreadmillService.ApplySpeed(player)

	Notify.Send(player, "success", `{animalName} reward claimed!`)
	return true
end

function IndexService.Start(Services)
	TreadmillService = Services.TreadmillService
	CurrencyService = Services.CurrencyService

	Net:Handle(RemoteConfig.AnimalIndex.GetStatus.Name, getStatus)
	Net:Handle(RemoteConfig.AnimalIndex.ClaimAnimalReward.Name, claimAnimalReward)
end

return IndexService
