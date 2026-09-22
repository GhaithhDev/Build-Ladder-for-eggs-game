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
local PlayerProgress = require(ReplicatedStorage.Shared.Modules.PlayerProgress)

-- Cash / Speed / Egg / Pet are fixed. The rest scale with the player
-- (PlayerProgress), so a reward is worth the same effort at every stage and a
-- fresh server's playtime tiers can't be farmed into a skip:
--   CashMinutes / SpeedMinutes - Minutes of their income / treadmill Speed,
--     never less than Amount (a brand-new player earns nothing yet)
--   AreaEgg / AreaPet - rolled from their best area; RareOdds multiplies the
--     weight of its two rarest eggs (EggsConfig.GetRandomEgg)
-- Resolve turns a scaled reward into the fixed one it pays right now.
export type DailyReward = {
	Type: "Cash" | "Speed" | "Egg" | "Pet" | "CashMinutes" | "SpeedMinutes" | "AreaEgg" | "AreaPet",
	Amount: number?, -- Cash / Speed; the minimum for CashMinutes / SpeedMinutes
	Minutes: number?, -- CashMinutes / SpeedMinutes
	RareOdds: number?, -- AreaEgg / AreaPet; nil = normal odds
	Area: string?, -- AreaEgg / AreaPet, filled in by Resolve
	Name: string?, -- Egg: key of EggsConfig.Eggs, Pet: key of AnimalsConfig.Pets
	Scale: number?, -- Egg / Pet; nil rolls one via EggsConfig.RollGlobalScalePercent
	Image: string?, -- Cash / Speed kinds; the egg and pet kinds use their config Image
}

local DailyRewardsConfig = {}

DailyRewardsConfig.ClaimCooldownSeconds = 24 * 60 * 60
DailyRewardsConfig.StreakResetSeconds = 48 * 60 * 60

-- Opens the frame once per session shortly after joining if a reward is ready
-- (only after the tutorial is done, so it never sits on top of it).
DailyRewardsConfig.AutoOpenOnJoin = true
DailyRewardsConfig.AutoOpenDelaySeconds = 3

DailyRewardsConfig.Rewards = {
	[1] = { Type = "CashMinutes", Minutes = 5, Amount = 3_000, Image = "rbxassetid://108701568917800" },
	[2] = { Type = "SpeedMinutes", Minutes = 10, Amount = 2_000, Image = "rbxassetid://72395019481669" },
	[3] = { Type = "AreaEgg", RareOdds = 2 },
	[4] = { Type = "CashMinutes", Minutes = 10, Amount = 10_000, Image = "rbxassetid://79110240248425" },
	[5] = { Type = "SpeedMinutes", Minutes = 20, Amount = 5_000, Image = "rbxassetid://138769738525923" },
	[6] = { Type = "AreaEgg", RareOdds = 3 },
	[7] = { Type = "AreaPet", RareOdds = 10 },
} :: { DailyReward }

DailyRewardsConfig.DayCount = #DailyRewardsConfig.Rewards

-- What a reward pays this player right now: CashMinutes / SpeedMinutes become
-- a plain Cash / Speed Amount and AreaEgg / AreaPet learn their Area. Fixed
-- rewards come back unchanged. Both the card labels and the claim go through
-- this, so they can't disagree beyond a second-old income figure.
function DailyRewardsConfig.Resolve(reward: DailyReward, progress: PlayerProgress.Progress): DailyReward
	if reward.Type == "CashMinutes" or reward.Type == "SpeedMinutes" then
		local isCash = reward.Type == "CashMinutes"
		local perSecond = if isCash then progress.IncomePerSecond else progress.SpeedPerSecond
		return {
			Type = if isCash then "Cash" else "Speed",
			Amount = math.max(reward.Amount or 0, math.floor(perSecond * 60 * (reward.Minutes or 0))),
			Image = reward.Image,
		}
	elseif reward.Type == "AreaEgg" or reward.Type == "AreaPet" then
		local resolved = table.clone(reward)
		resolved.Area = if EggsConfig.EggsPerArea[progress.BestArea] then progress.BestArea else PlayerProgress.DEFAULT_AREA
		return resolved
	end
	return reward
end

-- Image and label for a reward, shared by the client cards and the server's
-- claim notification so both describe the reward the same way. Pass scaled
-- rewards through Resolve first; unresolved ones still get a sensible label.
function DailyRewardsConfig.GetDisplay(reward: DailyReward): (string, string)
	if reward.Type == "Cash" then
		return reward.Image or "", `+{NumberFormat.Format(reward.Amount or 0)} Cash`
	elseif reward.Type == "Speed" then
		return reward.Image or "", `+{NumberFormat.Format(reward.Amount or 0)} Speed`
	elseif reward.Type == "CashMinutes" then
		return reward.Image or "", `{reward.Minutes} min of Cash`
	elseif reward.Type == "SpeedMinutes" then
		return reward.Image or "", `{reward.Minutes} min of Speed`
	elseif reward.Type == "Egg" then
		local egg = reward.Name and EggsConfig.Eggs[reward.Name]
		return (egg and egg.Image) or reward.Image or "", reward.Name or "Egg"
	elseif reward.Type == "Pet" then
		local pet = reward.Name and AnimalsConfig.Pets[reward.Name]
		return (pet and pet.Image) or reward.Image or "", reward.Name or "Pet"
	elseif reward.Type == "AreaEgg" or reward.Type == "AreaPet" then
		-- The card shows the area's rarest egg / pet - what a lucky roll can land.
		local area = reward.Area or PlayerProgress.DEFAULT_AREA
		local rarestEgg = EggsConfig.GetRarestEggs(area, 1)[1]
		local lucky = if reward.RareOdds and reward.RareOdds > 1 then "Lucky " else ""
		if reward.Type == "AreaEgg" then
			local egg = rarestEgg and EggsConfig.Eggs[rarestEgg]
			return (egg and egg.Image) or "", `{lucky}{area} Egg`
		end
		local pet = rarestEgg and AnimalsConfig.Pets[AnimalsConfig.PetForEgg[rarestEgg]]
		return (pet and pet.Image) or "", `{lucky}{area} Pet`
	end
	return "", "?"
end

return DailyRewardsConfig
