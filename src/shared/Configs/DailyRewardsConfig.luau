--[[
	DailyRewardsConfig

	One reward per day of a 7-day streak. The next day unlocks
	ClaimCooldownSeconds after the last claim; going longer than
	StreakResetSeconds without claiming drops the player back to Day 1, and
	claiming Day 7 wraps the cycle back to Day 1.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

export type DailyReward = {
	Type: "Cash" | "Speed" | "Egg" | "Pet",
	Amount: number?, -- Cash / Speed
	Name: string?, -- Egg: key of EggsConfig.Eggs, Pet: key of AnimalsConfig.Pets
	Scale: number?, -- Egg / Pet; nil rolls one via EggsConfig.RollGlobalScalePercent
	Image: string?, -- Cash / Speed; Egg / Pet fall back to their config Image
}

local DailyRewardsConfig = {}

DailyRewardsConfig.ClaimCooldownSeconds = 24 * 60 * 60
DailyRewardsConfig.StreakResetSeconds = 48 * 60 * 60

-- Opens the frame once per session shortly after joining if a reward is ready
-- (only after the tutorial is done, so it never sits on top of it).
DailyRewardsConfig.AutoOpenOnJoin = true
DailyRewardsConfig.AutoOpenDelaySeconds = 3

DailyRewardsConfig.Rewards = {
	[1] = { Type = "Cash", Amount = 100_000, Image = "rbxassetid://108701568917800" },
	[2] = { Type = "Speed", Amount = 10_000, Image = "rbxassetid://72395019481669" },
	[3] = { Type = "Cash", Amount = 500_000, Image = "rbxassetid://79110240248425" },
	[4] = { Type = "Egg", Name = "Udin Din Din Dun Egg" },
	[5] = { Type = "Speed", Amount = 1_000_000, Image = "rbxassetid://138769738525923" },
	[6] = { Type = "Cash", Amount = 2_000_000, Image = "rbxassetid://81206330782536" },
	[7] = { Type = "Pet", Name = "Lava Mammoth" },
} :: { DailyReward }

DailyRewardsConfig.DayCount = #DailyRewardsConfig.Rewards

-- Image and label for a reward, shared by the client cards and the server's
-- claim notification so both describe the reward the same way.
function DailyRewardsConfig.GetDisplay(reward: DailyReward): (string, string)
	if reward.Type == "Cash" then
		return reward.Image or "", `+{NumberFormat.Format(reward.Amount or 0)} Cash`
	elseif reward.Type == "Speed" then
		return reward.Image or "", `+{NumberFormat.Format(reward.Amount or 0)} Speed`
	elseif reward.Type == "Egg" then
		local egg = reward.Name and EggsConfig.Eggs[reward.Name]
		return (egg and egg.Image) or reward.Image or "", reward.Name or "Egg"
	elseif reward.Type == "Pet" then
		local pet = reward.Name and AnimalsConfig.Pets[reward.Name]
		return (pet and pet.Image) or reward.Image or "", reward.Name or "Pet"
	end
	return "", "?"
end

return DailyRewardsConfig
