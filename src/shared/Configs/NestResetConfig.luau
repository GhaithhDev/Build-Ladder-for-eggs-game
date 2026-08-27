-- Recurring "night" event: players get pulled out of the Animals zone, a
-- barrier seals the border, every wild nest is cleared and respawned, and
-- growing eggs everywhere get a temporary speed boost - see NestResetService.
return {
	RESET_INTERVAL = 15, -- seconds between the start of each night event

	-- rise + hold + fall == 10s total event (confirmed timing).
	BARRIER_RISE_TIME = 2,
	BARRIER_HOLD_TIME = 6,
	BARRIER_FALL_TIME = 2,

	-- Placeholder mockup size - no barrier asset/model exists yet, so this is
	-- a procedural block sized generously around the live border part's
	-- position. Retune in Studio once real art exists.
	BARRIER_SIZE = Vector3.new(300, 100, 8),

	TELEPORT_BUFFER = 15, -- studs pushed past the border into the Bases zone

	NIGHT_GROWTH_MULTIPLIER = 30,
}
