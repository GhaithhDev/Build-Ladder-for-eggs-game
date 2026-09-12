--[[
	PlaytimeRewardsService

	Backs the PlaytimeRewards UI. Session time and claimed tiers live only in
	memory (reset on every join). The session start is pushed to the client
	once as a replicated scalar so it can count locally; claims are validated
	against the server's own record, never the client's clock.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local PlaytimeRewardsConfig = require(ReplicatedStorage.Shared.Configs.PlaytimeRewardsConfig)
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local CurrencyService
local TreadmillService
local InventoryService

local STARTED_AT_KEY = "PlaytimeSessionStartedAt"
-- Studio only: subtracts seconds from the session start so tiers can be
-- tested without waiting. Set on the Player instance from the command bar.
local DEBUG_OFFSET_ATTRIBUTE = "PlaytimeDebugOffsetSeconds"
local CLAIM_GRACE_SECONDS = 1
local IS_STUDIO = RunService:IsStudio()

local PlaytimeRewardsService = {}

local sessionStartedAt: { [Player]: number } = {}
local claimed: { [Player]: { [number]: boolean } } = {}

local function getStartedAt(player: Player): number?
	local startedAt = sessionStartedAt[player]
	if not startedAt then
		return nil
	end
	if IS_STUDIO then
		startedAt -= tonumber(player:GetAttribute(DEBUG_OFFSET_ATTRIBUTE)) or 0
	end
	return startedAt
end

local function getElapsed(player: Player): number
	local startedAt = getStartedAt(player)
	return startedAt and Workspace:GetServerTimeNow() - startedAt or 0
end

local function getStatus(player: Player)
	local startedAt = getStartedAt(player)
	if not startedAt or not DataManager.GetData(player) then
		return nil
	end
	-- Sent as a plain array; sparse numeric keys don't survive the remote.
	local claimedTiers = {}
	for tierIndex in claimed[player] or {} do
		table.insert(claimedTiers, tierIndex)
	end
	return {
		StartedAt = startedAt,
		ElapsedSeconds = Workspace:GetServerTimeNow() - startedAt,
		ClaimedTiers = claimedTiers,
	}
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

local function claim(player: Player, tierIndex: any): boolean
	tierIndex = tonumber(tierIndex)
	if not tierIndex or tierIndex % 1 ~= 0 then
		return false
	end
	local playerClaims = claimed[player]
	if not playerClaims or not sessionStartedAt[player] or not DataManager.GetData(player) then
		return false
	end

	local tier = PlaytimeRewardsConfig.Tiers[tierIndex]
	if not tier then
		return false
	end
	if playerClaims[tierIndex] then
		Notify.Send(player, "error", "You already claimed that reward!")
		return false
	end
	if getElapsed(player) + CLAIM_GRACE_SECONDS < tier.Minutes * 60 then
		Notify.Send(player, "error", "That reward isn't ready yet!")
		return false
	end
	if not isRewardValid(tier.Reward) then
		warn(`PlaytimeRewardsService: Tiers[{tierIndex}] has an invalid reward - fix PlaytimeRewardsConfig`)
		Notify.Send(player, "error", "That reward isn't available yet!")
		return false
	end

	-- Marked before granting so a yielding grant can't be claimed twice.
	playerClaims[tierIndex] = true
	grantReward(player, tier.Reward)

	local _, label = PlaytimeRewardsConfig.GetDisplay(tier.Reward)
	Notify.Send(player, "success", `{tier.Minutes} min reward claimed: {label}!`)
	Net:RemoteEvent(RemoteConfig.Notifications.Confetti.Name):FireClient(player)
	return true
end

local function pushStartedAt(player: Player)
	local startedAt = getStartedAt(player)
	if startedAt then
		DataManager.SyncToClient(player, STARTED_AT_KEY, startedAt)
	end
end

local function setupPlayer(player: Player)
	-- Recorded before the profile loads so a slow load doesn't cost playtime.
	sessionStartedAt[player] = Workspace:GetServerTimeNow()
	claimed[player] = {}

	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end

	pushStartedAt(player)
	if IS_STUDIO then
		player:GetAttributeChangedSignal(DEBUG_OFFSET_ATTRIBUTE):Connect(function()
			pushStartedAt(player)
		end)
	end
end

function PlaytimeRewardsService.Start(Services)
	CurrencyService = Services.CurrencyService
	TreadmillService = Services.TreadmillService
	InventoryService = Services.InventoryService

	for _, player in Players:GetPlayers() do
		task.spawn(setupPlayer, player)
	end
	Players.PlayerAdded:Connect(function(player)
		task.spawn(setupPlayer, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		sessionStartedAt[player] = nil
		claimed[player] = nil
	end)

	Net:Handle(RemoteConfig.PlaytimeRewards.GetStatus.Name, getStatus)
	Net:Handle(RemoteConfig.PlaytimeRewards.Claim.Name, claim)
end

return PlaytimeRewardsService
