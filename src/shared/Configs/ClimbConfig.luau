local ClimbConfig = {}

ClimbConfig.ClimbSpeedModifier = .5
ClimbConfig.MaxClimbSpeed = 100 -- studs/s cap on WalkSpeed * ClimbSpeedModifier, so late-game WalkSpeed doesn't fling climbers up the wall
ClimbConfig.ClimbAnimationSpeed = 1 -- playback speed of the Climb animation while moving on the wall
ClimbConfig.ClimbMaxLeanAngle = 45 -- cap (degrees) on how far the character rolls toward its direction of travel
ClimbConfig.ClimbHitbox = Vector3.new(2,8,4) -- X/Z centred on the character; Y runs from the character's centre upward only
ClimbConfig.ToggleClimbCooldown = 1
ClimbConfig.JumpOffVelocity = Vector3.new(0, 5, 25) -- Y = upward boost, Z = push away from the wall when jumping off

-- How long after a forced exit (a teleport, the night pull-back) ClimbController is
-- barred from re-grabbing the ladder it is still standing next to. Has to outlast the
-- server's grace plus the PivotTo actually landing, or CheckHitbox just re-climbs -
-- ToggleClimbCooldown can't cover this, it timestamps on climb start, not on exit.
ClimbConfig.ForceStopSuppression = 1

-- Studs of drift between the root part and the climb's own targetCFrame that can only
-- mean something outside ClimbMovement moved the character. Normal drift is sub-stud
-- (AlignPosition Responsiveness 200); the largest legitimate per-frame step is
-- MaxClimbSpeed * dt.
ClimbConfig.ExternalMoveThreshold = 12

-- Boolean attribute on each climb hitbox (the part tagged Tags.ClimbPart). Generated
-- tiles start with it false (an unbuilt ghost) and BuildLadderController flips it true;
-- ClimbController only ever climbs a hitbox whose attribute is exactly true.
ClimbConfig.ClimbableAttribute = "Climbable"

return ClimbConfig