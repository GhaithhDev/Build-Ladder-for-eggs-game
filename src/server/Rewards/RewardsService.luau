--[[
	RewardsService

	Pays out the reward shape DailyRewardsService and PlaytimeRewardsService
	share (DailyRewardsConfig.DailyReward), including the progress-scaled kinds
	(CashMinutes, SpeedMinutes, AreaEgg, AreaPet), and owns the numbers those
	kinds - and PacksConfig's Shop packs - are sized from (PlayerProgress).

	GetProgress computes them fresh for every grant. The same numbers are also
	pushed once a second as never-saved PlayerData values (only an actual change
	replicates), so a card or tile label the client draws with
	PlayerProgress.Read matches what the server pays.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local DailyRewardsConfig = require(ReplicatedStorage.Shared.Configs.DailyRewardsConfig)
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)

--//Modules
local PlayerProgress = require(ReplicatedStorage.Shared.Modules.PlayerProgress)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local CurrencyService
local IndexService
local InventoryService
local TreadmillService

local PUSH_INTERVAL = 1 -- seconds between PlayerProgress pushes

local RewardsService = {}

function RewardsService.GetProgress(player: Player): PlayerProgress.Progress
	return {
		IncomePerSecond = CurrencyService.GetIncomePerSecond(player),
		SpeedPerSecond = TreadmillService.GetBaseSpeedPerSecond(player),
		BestArea = IndexService.GetBestArea(player),
	}
end

-- Whether a configured reward can be paid at all - a typo'd name or a missing
-- amount is a config bug the claim should refuse rather than half-grant.
function RewardsService.IsValid(reward: DailyRewardsConfig.DailyReward): boolean
	if reward.Type == "Cash" or reward.Type == "Speed" then
		return type(reward.Amount) == "number" and reward.Amount > 0
	elseif reward.Type == "CashMinutes" or reward.Type == "SpeedMinutes" then
		return type(reward.Minutes) == "number" and reward.Minutes > 0 and type(reward.Amount) == "number"
	elseif reward.Type == "Egg" then
		return reward.Name ~= nil and EggsConfig.Eggs[reward.Name] ~= nil
	elseif reward.Type == "Pet" then
		return reward.Name ~= nil and AnimalsConfig.Pets[reward.Name] ~= nil
	elseif reward.Type == "AreaEgg" or reward.Type == "AreaPet" then
		return reward.RareOdds == nil or (type(reward.RareOdds) == "number" and reward.RareOdds > 0)
	end
	return false
end

-- Pays the reward as it resolves for this player right now and returns the
-- label of what they actually got (the rolled egg or pet by name), for the
-- claim toast.
function RewardsService.Grant(player: Player, reward: DailyRewardsConfig.DailyReward): string
	local resolved = DailyRewardsConfig.Resolve(reward, RewardsService.GetProgress(player))

	if resolved.Type == "Cash" then
		CurrencyService.Add(player, resolved.Amount)
	elseif resolved.Type == "Speed" then
		DataManager.Add(player, "Speed", resolved.Amount)
		TreadmillService.ApplySpeed(player)
	elseif resolved.Type == "Egg" then
		InventoryService.GrantEgg(player, resolved.Name, resolved.Scale or EggsConfig.RollGlobalScalePercent())
	elseif resolved.Type == "Pet" then
		InventoryService.GrantAnimal(player, resolved.Name, resolved.Scale or EggsConfig.RollGlobalScalePercent())
	elseif resolved.Type == "AreaEgg" or resolved.Type == "AreaPet" then
		local eggName, scale = EggsConfig.GetRandomEgg(resolved.Area, nil, resolved.RareOdds)
		if resolved.Type == "AreaEgg" then
			InventoryService.GrantEgg(player, eggName, scale)
			resolved = { Type = "Egg", Name = eggName }
		else
			local animalName = AnimalsConfig.PetForEgg[eggName]
			InventoryService.GrantAnimal(player, animalName, scale)
			resolved = { Type = "Pet", Name = animalName }
		end
	end

	local _, label = DailyRewardsConfig.GetDisplay(resolved)
	return label
end

local function pushProgress(player: Player)
	if not DataManager.GetData(player) then
		return -- profile not loaded yet (or already released)
	end
	local progress = RewardsService.GetProgress(player)
	for _, key in PlayerProgress.KEYS do
		DataManager.SyncToClient(player, key, (progress :: any)[key])
	end
end

function RewardsService.Start(Services)
	CurrencyService = Services.CurrencyService
	IndexService = Services.IndexService
	InventoryService = Services.InventoryService
	TreadmillService = Services.TreadmillService

	task.spawn(function()
		while true do
			task.wait(PUSH_INTERVAL)
			for _, player in Players:GetPlayers() do
				-- One bad player (or a service still starting) mustn't stop the loop for everyone.
				local ok, err = pcall(pushProgress, player)
				if not ok then
					warn(`RewardsService: couldn't push progress for {player.Name}: {err}`)
				end
			end
		end
	end)
end

return RewardsService
