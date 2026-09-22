--[[
	PainPointOffersConfig

	Tuning for PainPointOffersService: the Robux prompts fired at the moment a
	player hits a wall (caught by a guard -> a Speed pack, "Not Enough Money" ->
	a Cash pack) instead of waiting for them to find the Shop on their own.
	Which pack is offered is worked out from PacksConfig; this file only paces
	how often the prompts can appear.
]]

local PainPointOffersConfig = {}

-- Seconds before the same kind of offer can prompt the same player again.
PainPointOffersConfig.Cooldowns = {
	Speed = 30,
	Cash = 5,
}

-- Minimum seconds between any two pain-point prompts, whatever the kind - so
-- a catch right after a failed upgrade doesn't stack a second prompt.
PainPointOffersConfig.GLOBAL_COOLDOWN = 45

-- Seconds into a session before any offer can prompt (on top of the tutorial
-- being done) - nobody gets a Robux pop-up in their first ten minutes, or the
-- moment they rejoin.
PainPointOffersConfig.GRACE_SECONDS = 10 * 60

-- Seconds between a guard catch and its Speed prompt, so the knockback and red
-- flash land before the Robux prompt covers the screen.
PainPointOffersConfig.CAUGHT_PROMPT_DELAY = 1

-- WalkSpeed (studs/s) the player has to beat the catching guard's chase speed
-- by. Covers the +1 close-range bonus EggGuardsService.stepChase adds on top of
-- the guard's own WalkSpeed, so the offered pack actually outruns it.
PainPointOffersConfig.OUTRUN_MARGIN = 2

return PainPointOffersConfig
