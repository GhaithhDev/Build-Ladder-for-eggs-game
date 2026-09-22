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
	WildWoods = 0.7,
	FrozenLands = 0.65,
	LavaLands = 0.6,
	OceanDepths = 0.6,
	AncientLands = 0.6,
}

CarrySpeedConfig.DEFAULT_MODIFIER = 1

function CarrySpeedConfig.GetModifier(area: string?): number
	if not area then
		return CarrySpeedConfig.DEFAULT_MODIFIER
	end
	return CarrySpeedConfig.MODIFIER_PER_AREA[area] or CarrySpeedConfig.DEFAULT_MODIFIER
end

return CarrySpeedConfig
