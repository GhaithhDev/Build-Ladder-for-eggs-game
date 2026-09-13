--[[
	PlaytimeRewardsConfig

	Rewards unlocked by time spent in the current server session. Every tier
	is claimable independently once its Minutes have elapsed, and everything
	resets when the player joins a new server. Reward entries use the same
	shape as DailyRewardsConfig so both services grant them the same way.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DailyRewardsConfig = require(ReplicatedStorage.Shared.Configs.DailyRewardsConfig)

export type PlaytimeReward = DailyRewardsConfig.DailyReward
export type PlaytimeTier = { Minutes: number, Reward: PlaytimeReward }

local PlaytimeRewardsConfig = {}

-- Ascending by Minutes; the array index is the tier index sent over Claim.
PlaytimeRewardsConfig.Tiers = {
	{ Minutes = 5, Reward = { Type = "Cash", Amount = 250_000, Image = "rbxassetid://108701568917800" } },
	{ Minutes = 10, Reward = { Type = "Speed", Amount = 50_000, Image = "rbxassetid://72395019481669" } },
	{ Minutes = 15, Reward = { Type = "Cash", Amount = 1_000_000, Image = "rbxassetid://79110240248425" } },
	{ Minutes = 20, Reward = { Type = "Egg", Name = "Frozen Scorpion Egg" } },
	{ Minutes = 30, Reward = { Type = "Speed", Amount = 500_000, Image = "rbxassetid://138769738525923" } },
	{ Minutes = 45, Reward = { Type = "Cash", Amount = 5_000_000, Image = "rbxassetid://81206330782536" } },
	{ Minutes = 60, Reward = { Type = "Pet", Name = "Lava Tiger" } },
	{ Minutes = 90, Reward = { Type = "Pet", Name = "Lava Scorpion" } },
} :: { PlaytimeTier }

PlaytimeRewardsConfig.TierCount = #PlaytimeRewardsConfig.Tiers

PlaytimeRewardsConfig.GetDisplay = DailyRewardsConfig.GetDisplay

return PlaytimeRewardsConfig
