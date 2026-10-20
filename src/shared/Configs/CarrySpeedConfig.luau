--[[
	CarrySpeedConfig

	How much an egg slows down whoever is escaping with it, keyed by the area
	the egg came from - its "Area" attribute, set once at spawn
	(SpawnsEggsService) and carried through every drop/re-pickup, so a
	SandLands egg stays heavy the whole way home rather than getting lighter as
	the thief crosses back into GreenFields.

	The number is a multiplier on the WalkSpeed TreadmillService already derives
	from the player's Speed stat (WalkSpeedConfig.ComputeWalkSpeed), not a flat
	subtraction: 1 = normal, 0.5 = half speed. Grinding Speed therefore still
	pays off while carrying - a late-area egg just costs the same fraction of
	whatever they've built up.
]]

local CarrySpeedConfig = {}

-- Keyed by EggsConfig.AreaOrder names. Anything missing here - a new area, or
-- an egg with no Area attribute at all - falls back to DEFAULT_MODIFIER.
CarrySpeedConfig.MODIFIER_PER_AREA = {
	GreenFields = 1,
	WetLands = 0.85,
	SandLands = 0.75,
	WildWoods = 0.65,
	FrozenLands = 0.55,
	LavaLands = 0.45,
	-- These two are solved against WalkSpeedConfig rather than picked by feel:
	-- both guards run at WalkSpeed 75, so the escape target is 78 studs/s
	-- (chase speed + OUTRUN_MARGIN) and the modifier is 78 / the area's
	-- breakpoint WalkSpeed - 78/218 for OceanDepths, 78/252 for AncientLands,
	-- each nudged up to the round number so the requirement lands just under
	-- its breakpoint instead of spilling into the next, far steeper segment.
	OceanDepths = 0.358,
	AncientLands = 0.31,
	CosmicLands = 0.25,
	CherryBlossom = 0.2,
	["Enchanted Mushroom Forest"] = 0.16,
}

CarrySpeedConfig.DEFAULT_MODIFIER = 1

function CarrySpeedConfig.GetModifier(area: string?): number
	if not area then
		return CarrySpeedConfig.DEFAULT_MODIFIER
	end
	return CarrySpeedConfig.MODIFIER_PER_AREA[area] or CarrySpeedConfig.DEFAULT_MODIFIER
end

return CarrySpeedConfig
