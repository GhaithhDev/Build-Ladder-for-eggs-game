-- Tuning for the unbuilt -> built lifecycle of generated climb tiles: how an
-- unbuilt tile looks (ToggleClimbPartController), how close the player has to
-- get to build one, what it costs them in Wood, and the plank fly-in effect
-- that plays when they do (BuildLadderController).
--
-- Kept separate from ClimbConfig (movement tuning) and
-- ClimbPartsGenerationConfig (grid layout) - neither needs to know that tiles
-- have a build step.
local BuildLadderConfig = {}

-- Transparency of a tile's visible parts while it's still unbuilt. Parts that are
-- authored fully invisible (Transparency 1, e.g. the hitbox) are never touched.
BuildLadderConfig.GhostTransparency = 0.5

-- Wood taken off the player per tile built. The client predicts affordability
-- from its own copy of the stat and builds at once; BuildLadderService settles
-- the real deduction. Read on both sides, so this is the only place it lives.
BuildLadderConfig.WoodCostPerTile = 1

-- Most tiles one BuildClimbTiles request may claim. Purely a sanity clamp on
-- the server - a spoofed request can only ever burn the sender's own Wood.
BuildLadderConfig.MaxTilesPerRequest = 100

-- Seconds between "Not enough Wood" toasts while the player keeps standing next
-- to tiles they can't afford (the scan below fires every CheckInterval).
BuildLadderConfig.NotEnoughWoodCooldown = 3

-- Size (studs) of the box around the HumanoidRootPart (in its own axes) that
-- builds any unbuilt tile it touches. Keep it comfortably taller than one tile
-- so parts above a climber build before they climb into them. X stays narrow:
-- tiles are ~10.5 studs wide, and a wide box straddling a seam builds - and
-- charges Wood for - two columns at once (X = 5 did that ~half the time).
BuildLadderConfig.BuildRadius = Vector3.new(1, 20, 30)

-- Seconds a built tile stays built before reverting to unbuilt on its own,
-- timed per tile from the moment it was built. Escaping with eggs or breaking a
-- non-VIP tree still resets every tile at once regardless (Climb.ResetLadder).
BuildLadderConfig.TileLifetime = 90

-- Seconds between proximity scans.
BuildLadderConfig.CheckInterval = 0.1

-- Plank fly-in: every visible part of a tile is cloned, spawned around the
-- player and flown along a quadratic bezier to the part's real CFrame.
BuildLadderConfig.FlightTime = 0.4 -- one plank's start -> landing, seconds
BuildLadderConfig.ArcHeight = 3 -- lift (studs) of the bezier peak above the start/target midpoint
BuildLadderConfig.ArcJitter = 1.5 -- random horizontal offset (+/- studs) of each plank's peak so they don't share one arc
BuildLadderConfig.SpawnSpread = 1.5 -- random offset (+/- studs) around the player where each plank appears

-- Staggering so a batch of tiles streams out of the player instead of popping
-- in as one block. Tiles are ordered nearest-first within a scan.
BuildLadderConfig.TileStagger = 0.06 -- seconds between tiles triggered by the same scan
BuildLadderConfig.PartStagger = 0.03 -- seconds between planks within one tile

-- SoundService.SFX child names, same convention as FlashScreen's and
-- WoodCollect's Sounds: "" or a missing child is skipped, so these are safe
-- placeholders until real SFX exist. Played locally via SoundController.
BuildLadderConfig.Sounds = {
	Build = "PlaceWood", -- a tile flipping unbuilt -> built (ToggleClimbPartController.SetClimbable)
	BuildMinInterval = 0.05, -- seconds between Build plays; one scan can build a whole column at once
}

return BuildLadderConfig
