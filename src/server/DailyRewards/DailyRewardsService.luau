--[[
	DailyRewardsService

	Backs the DailyRewards UI: derives the player's streak state from two
	profile fields (DailyRewardStreak, DailyRewardLastClaimAt), reports it to
	the client, and validates + pays out a claim. Rewards, cooldown and reset
	windows all come from DailyRewardsConfig; the client only sends a day
	number.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local DailyRewardsConfig = require(ReplicatedStorage.Shared.Configs.DailyRewardsConfig)
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local TutorialService = require(ServerScriptService.Server.Tutorial.TutorialService)
local CurrencyService
local TreadmillService
local InventoryService

local DailyRewardsService = {}

-- Single source of truth for "where is this player in the cycle", used by
-- both remotes so the UI and the claim check can never disagree.
local function getState(player: Player)
	local lastClaimAt = DataManager.Get(player, "DailyRewardLastClaimAt") or 0
	local streak = DataManager.Get(player, "DailyRewardStreak") or 0
	local now = os.time()
	local elapsed = now - lastClaimAt

	if lastClaimAt > 0 and elapsed >= DailyRewardsConfig.StreakResetSeconds and streak > 0 then
		streak = 0
		DataManager.Set(player, "DailyRewardStreak", 0)
	end

	local canClaim = lastClaimAt == 0 or elapsed >= DailyRewardsConfig.ClaimCooldownSeconds
	if canClaim and streak >= DailyRewardsConfig.DayCount then
		streak = 0
	end

	return {
		ClaimedCount = streak,
		Day = canClaim and streak + 1 or 0,
		CanClaim = canClaim,
		SecondsUntilClaim = canClaim and 0 or (lastClaimAt + DailyRewardsConfig.ClaimCooldownSeconds - now),
	}
end

local function getStatus(player: Player)
	if not DataManager.GetData(player) then
		return nil
	end
	return getState(player)
end

-- Whether a claim would succeed right now - the tutorial's DailyReward step skips
-- itself when it wouldn't (a returning player still on cooldown).
function DailyRewardsService.CanClaim(player: Player): boolean
	local state = getStatus(player)
	return state ~= nil and state.CanClaim
end

local function isRewardValid(reward): boolean
	if reward.Type == "Cash" or reward.Type == "Speed" then
		return type(reward.Amount) == "number" and reward.Amount > 0
	elseif reward.Type == "Egg" then
		return reward.Name ~= nil and EggsConfig.Eggs[reward.Name] ~= nil
	elseif reward.Type == "Pet" then
		return reward.Name ~= nil and AnimalsConfig.Pets[reward.Name] ~= nil
	end
	return false
end

local function grantReward(player: Player, reward)
	if reward.Type == "Cash" then
		CurrencyService.Add(player, reward.Amount)
	elseif reward.Type == "Speed" then
		DataManager.Add(player, "Speed", reward.Amount)
		TreadmillService.ApplySpeed(player)
	elseif reward.Type == "Egg" then
		InventoryService.GrantEgg(player, reward.Name, reward.Scale or EggsConfig.RollGlobalScalePercent())
	elseif reward.Type == "Pet" then
		InventoryService.GrantAnimal(player, reward.Name, reward.Scale or EggsConfig.RollGlobalScalePercent())
	end
end

local function claim(player: Player, day: any): boolean
	day = tonumber(day)
	if not day or not DataManager.GetData(player) then
		return false
	end

	local state = getState(player)
	if not state.CanClaim then
		Notify.Send(player, "error", "Your next reward isn't ready yet!")
		return false
	end
	if day ~= state.Day then
		Notify.Send(player, "error", "That day isn't available yet!")
		return false
	end

	local reward = DailyRewardsConfig.Rewards[day]
	if not reward or not isRewardValid(reward) then
		warn(`DailyRewardsService: Rewards[{day}] is missing or invalid - fix DailyRewardsConfig`)
		Notify.Send(player, "error", "That reward isn't available yet!")
		return false
	end

	DataManager.Set(player, "DailyRewardStreak", state.ClaimedCount + 1)
	DataManager.Set(player, "DailyRewardLastClaimAt", os.time())
	grantReward(player, reward)

	local _, label = DailyRewardsConfig.GetDisplay(reward)
	Notify.Send(player, "success", `Day {day} reward claimed: {label}!`)
	Net:RemoteEvent(RemoteConfig.Notifications.Confetti.Name):FireClient(player)
	TutorialService.CompleteSection(player, "DailyReward")
	return true
end

function DailyRewardsService.Start(Services)
	CurrencyService = Services.CurrencyService
	TreadmillService = Services.TreadmillService
	InventoryService = Services.InventoryService

	Net:Handle(RemoteConfig.DailyRewards.GetStatus.Name, getStatus)
	Net:Handle(RemoteConfig.DailyRewards.Claim.Name, claim)
end

return DailyRewardsService
