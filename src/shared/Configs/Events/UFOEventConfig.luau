local UFOEventConfig = {}

UFOEventConfig.MaxConcurrentUFOs = 7
UFOEventConfig.MinSpawnSeparation = 40
UFOEventConfig.WanderSpeed = 12 -- studs per second

-- Part under Workspace.Functional.EventAreas whose X/Z footprint is where
-- UFOs spawn and wander; its Y is the flight altitude.
UFOEventConfig.AREA_PART_NAME = "UFO"

-- Seconds after landing before the same player can be abducted again.
UFOEventConfig.CooldownSeconds = 2

UFOEventConfig.CharacterMovingUpDuration = 1.5
UFOEventConfig.ApplyingRewardDuration = 1
UFOEventConfig.CharacterMovingDownDuration = 1
UFOEventConfig.TotalSequenceDuration = UFOEventConfig.CharacterMovingUpDuration
	+ UFOEventConfig.ApplyingRewardDuration
	+ UFOEventConfig.CharacterMovingDownDuration

-- Humanoid.WalkSpeed -> Speed stat granted per abduction. GetSpeedReward
-- linearly interpolates between consecutive breakpoints and clamps outside
-- the table's range.
UFOEventConfig.SpeedStatPerWalkSpeed = {
	[10] = 1_000,
	[20] = 30_000,
	[30] = 75_000,
	[40] = 150_000,
	[50] = 275_000,
	[60] = 450_000,
	[70] = 650_000,
	[80] = 800_000,
	[90] = 920_000,
	[100] = 1_000_000,
	[110] = 1_150_000,
	[120] = 1_350_000,
	[130] = 1_600_000,
	[140] = 1_900_000,
	[150] = 2_250_000,
}

local sortedBreakpoints = {}
for walkSpeed, reward in UFOEventConfig.SpeedStatPerWalkSpeed do
	table.insert(sortedBreakpoints, { WalkSpeed = walkSpeed, Reward = reward })
end
table.sort(sortedBreakpoints, function(a, b)
	return a.WalkSpeed < b.WalkSpeed
end)

function UFOEventConfig.GetSpeedReward(walkSpeed: number): number
	local first = sortedBreakpoints[1]
	if walkSpeed <= first.WalkSpeed then
		return first.Reward
	end

	local last = sortedBreakpoints[#sortedBreakpoints]
	if walkSpeed >= last.WalkSpeed then
		return last.Reward
	end

	for i = 1, #sortedBreakpoints - 1 do
		local lower, upper = sortedBreakpoints[i], sortedBreakpoints[i + 1]
		if walkSpeed <= upper.WalkSpeed then
			local progress = (walkSpeed - lower.WalkSpeed) / (upper.WalkSpeed - lower.WalkSpeed)
			return math.floor(lower.Reward + (upper.Reward - lower.Reward) * progress)
		end
	end

	return last.Reward
end

return UFOEventConfig
