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
-- the table's range. Keyed on WalkSpeedConfig's per-area breakpoints: one
-- abduction is ~1% of the Speed the NEXT area needs, so a whole event is a
-- solid boost at any stage without skipping one.
UFOEventConfig.SpeedStatPerWalkSpeed = {
	[50] = 400,
	[74] = 4_000,
	[108] = 50_000,
	[146] = 400_000,
	[185] = 1_500_000,
	[218] = 10_000_000,
	[252] = 100_000_000,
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
