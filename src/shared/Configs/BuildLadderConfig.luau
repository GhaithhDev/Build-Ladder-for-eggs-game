-- Tuning for the unbuilt -> built lifecycle of generated climb tiles: how an
-- unbuilt tile looks (ToggleClimbPartController), how close the player has to
-- get to build one, and the plank fly-in effect that plays when they do
-- (BuildLadderController).
--
-- Kept separate from ClimbConfig (movement tuning) and
-- ClimbPartsGenerationConfig (grid layout) - neither needs to know that tiles
-- have a build step.
local BuildLadderConfig = {}

-- Transparency of a tile's visible parts while it's still unbuilt. Parts that are
-- authored fully invisible (Transparency 1, e.g. the hitbox) are never touched.
BuildLadderConfig.GhostTransparency = 0.85

-- Radius (studs) of the sphere around the HumanoidRootPart that builds any
-- unbuilt tile it touches. Keep it comfortably taller than one tile so parts
-- above a climber build before they climb into them.
BuildLadderConfig.BuildRadius = Vector3.new(6,25,30)

-- Seconds between proximity scans.
BuildLadderConfig.CheckInterval = 0.1

-- Plank fly-in: every visible part of a tile is cloned, spawned around the
-- player and flown along a quadratic bezier to the part's real CFrame.
BuildLadderConfig.FlightTime = 0.3 -- one plank's start -> landing, seconds
BuildLadderConfig.ArcHeight = 3 -- lift (studs) of the bezier peak above the start/target midpoint
BuildLadderConfig.ArcJitter = 1.5 -- random horizontal offset (+/- studs) of each plank's peak so they don't share one arc
BuildLadderConfig.SpawnSpread = 1.5 -- random offset (+/- studs) around the player where each plank appears

-- Staggering so a batch of tiles streams out of the player instead of popping
-- in as one block. Tiles are ordered nearest-first within a scan.
BuildLadderConfig.TileStagger = 0.06 -- seconds between tiles triggered by the same scan
BuildLadderConfig.PartStagger = 0.03 -- seconds between planks within one tile

return BuildLadderConfig
