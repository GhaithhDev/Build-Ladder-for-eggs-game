-- Recurring "night" event: players get pulled out of the Animals zone, a
-- barrier seals the border, every wild nest is cleared and respawned, and
-- growing eggs everywhere get a temporary speed boost - see NestResetService.
return {
	RESET_INTERVAL = 15,--5 * 60, -- seconds between the start of each night event

	-- rise + hold + fall == 10s total event (confirmed timing).
	BARRIER_RISE_TIME = 2,
	BARRIER_HOLD_TIME = 6,
	BARRIER_FALL_TIME = 2,

	TELEPORT_BUFFER = 15, -- studs pushed past the border into the Bases zone

	NIGHT_GROWTH_MULTIPLIER = 30,
}