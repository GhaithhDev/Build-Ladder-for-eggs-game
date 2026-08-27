local WalkSpeedConfig = {}

-- Speed-stat -> Humanoid.WalkSpeed. Speed grows unbounded (uncapped,
-- persistent - a maxed treadmill grants 500/s), so this asymptotically
-- approaches, but never reaches, MAX_WALK_SPEED via a simple rational curve.
-- HALF_BONUS_SPEED is tuned against TreadmillConfig's SpeedPerSecond scale so
-- low-level grinding is a slow multi-hour climb, while a maxed treadmill
-- closes most of the gap in well under a minute.
WalkSpeedConfig.BASE_WALK_SPEED = 50 -- Start walk speed
WalkSpeedConfig.MAX_WALK_SPEED = 300
WalkSpeedConfig.HALF_BONUS_SPEED = 35000

function WalkSpeedConfig.ComputeWalkSpeed(speed: number): number
	local progress = math.max(speed - 1, 0)
	local bonusRange = WalkSpeedConfig.MAX_WALK_SPEED - WalkSpeedConfig.BASE_WALK_SPEED
	return WalkSpeedConfig.BASE_WALK_SPEED + bonusRange * progress / (progress + WalkSpeedConfig.HALF_BONUS_SPEED)
end

return WalkSpeedConfig
