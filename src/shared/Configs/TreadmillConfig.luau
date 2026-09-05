local TreadmillConfig = {}

TreadmillConfig.MAX_LEVEL = 7

-- SpeedPerSecond = Speed-stat gained per SPEED_TICK_INTERVAL while locked on a
-- treadmill of that level. UpgradeCost = Cash cost to upgrade INTO that level
-- (level 1 has none - it's the starting level). Anchored on two user-given
-- points (level 2 = 5/s, level 7 = 500/s) filled in geometrically between
-- them; costs scale ~x5/level off the Studio GUI's own "$10000" placeholder
-- for level 2. AnimationSpeed scales the player's PLAYER_RUN_ANIMATION_NAME
-- track while locked - kept modest (1.0 -> 3.1) since a run animation looks
-- broken well before a stat multiplier would. Tunable placeholders, not
-- final balance.
TreadmillConfig.Levels = {
	[1] = { SpeedPerSecond = 1, AnimationSpeed = 1.0 },
	[2] = { UpgradeCost = 10000, SpeedPerSecond = 5, AnimationSpeed = 1.35 },
	[3] = { UpgradeCost = 50000, SpeedPerSecond = 13, AnimationSpeed = 1.7 },
	[4] = { UpgradeCost = 250000, SpeedPerSecond = 32, AnimationSpeed = 2.05 },
	[5] = { UpgradeCost = 1250000, SpeedPerSecond = 80, AnimationSpeed = 2.4 },
	[6] = { UpgradeCost = 6250000, SpeedPerSecond = 200, AnimationSpeed = 2.75 },
	[7] = { UpgradeCost = 31250000, SpeedPerSecond = 500, AnimationSpeed = 3.1 },
}

-- Shared between SetupPlayer's spawn-time warm-up and LockPlayer/ReleaseLock,
-- so the animation only needs to change in one place if swapped out later.
TreadmillConfig.PLAYER_RUN_ANIMATION_NAME = "PlayerTreadmillRun"

TreadmillConfig.SPEED_TICK_INTERVAL = 1 -- seconds between Speed-stat gains while locked

-- Set on the Player while locked, holding the current level's AnimationSpeed.
-- Playback speed has to be applied on each client: the run is played by
-- Roblox's own Animate script, and Animate re-creates the track (back at speed
-- 1) whenever it changes locomotion state, so the client re-asserts this.
TreadmillConfig.ANIMATION_SPEED_ATTRIBUTE = "TreadmillAnimationSpeed"

-- Proximity trigger + lock-in-place mechanics. Trigger zone itself isn't a
-- fixed radius - it's the current-level treadmill model's own bounding box
-- at the TreadmillCFrame marker (see TreadmillService.GetTreadmillBoundingSize).
TreadmillConfig.STAND_HEIGHT_OFFSET = 1 -- studs above the marker's position a locked HumanoidRootPart sits at
TreadmillConfig.RELEASE_COOLDOWN = 1 -- seconds after a jump-release before re-triggering is allowed

-- Client-local model swap juice: old model scales up with a white highlight,
-- then gets swapped for the new one, which settles in from slightly below.
TreadmillConfig.MODEL_POP_SCALE_MULTIPLIER = 1.3 -- old model grows 30% before being swapped out
TreadmillConfig.MODEL_POP_HIGHLIGHT_FILL_TRANSPARENCY = 0.7
TreadmillConfig.MODEL_POP_HIGHLIGHT_OUTLINE_TRANSPARENCY = 0.3
TreadmillConfig.MODEL_POP_OUT_HEIGHT = 4
TreadmillConfig.MODEL_POP_OUT_TIME = 0.15
TreadmillConfig.MODEL_POP_IN_TIME = 0.45

return TreadmillConfig
