local EventsConfig = {}

-- Keyed by event id. The id is also the name used for every asset folder
-- (Assets.EventModels.<id>, Assets.EventSkies.<id>, Assets.EventIcons.<id>,
-- Assets.EventEnvironments.<id>) and for the module names EventsService /
-- EventsController resolve: <id>Event (server) and <id>EventController (client).
EventsConfig.Events = {
	UFO = {
		Name = "UFO Event",
		Description = "UFOs abduct players and give Speed!",
		DefaultDuration = 120, -- seconds
	},
}

EventsConfig.SECONDS_BETWEEN_TICKS = 1

return EventsConfig
