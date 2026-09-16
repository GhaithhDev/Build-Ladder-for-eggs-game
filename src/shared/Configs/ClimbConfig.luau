local ClimbConfig = {}

ClimbConfig.ClimbSpeedModifier = .5
ClimbConfig.ClimbAnimationSpeed = 1 -- playback speed of the Climb animation while moving on the wall
ClimbConfig.ClimbMaxLeanAngle = 45 -- cap (degrees) on how far the character rolls toward its direction of travel
ClimbConfig.ClimbHitbox = Vector3.new(2,4,4)
ClimbConfig.ToggleClimbCooldown = 1
ClimbConfig.JumpOffVelocity = Vector3.new(0, 35, 25) -- Y = upward boost, Z = push away from the wall when jumping off

return ClimbConfig