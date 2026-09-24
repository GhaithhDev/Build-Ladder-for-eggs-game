-- Tuning for ClimbGenerationController, which tiles the ClimbPart asset across
-- every part tagged Tags.GenerateClimbParts, locally on each client.
--
-- Kept separate from ClimbConfig on purpose: ClimbConfig is movement tuning read
-- by ClimbMovement, which has no business knowing how the walls got built.
local ClimbPartsGenerationConfig = {}

-- Path to the tiled Model, resolved under ReplicatedStorage.Shared.Assets.
-- It must be a Model with a PrimaryPart - the PrimaryPart is both the climb
-- hitbox and the grid cell size, and ClimbMovement.StartClimb needs one.
ClimbPartsGenerationConfig.AssetPath = { "ClimbAssets", "ClimbPart" }

-- Name of the client-only Folder created inside each marker to hold its tiles.
ClimbPartsGenerationConfig.GeneratedPartsFolderName = "ClientClimbParts"

-- Extra gap (studs) between tiles on the marker's local X / Y. Anything above 0
-- leaves bare strips between hitboxes that a climber can drop through.
ClimbPartsGenerationConfig.Padding = Vector2.new(0, 0)

-- Safety cap so a mis-sized marker can't freeze the client with 100k clones.
ClimbPartsGenerationConfig.MaxPartsPerWall = 1000

-- Clones per frame while filling a wall, so a big grid doesn't hitch on spawn.
ClimbPartsGenerationConfig.PartsPerFrame = 40

-- Blank the marker locally once its tiles exist. It stays visible in Studio's
-- edit view for authoring - this only ever runs on the client.
ClimbPartsGenerationConfig.HideGenerationPart = true

-- Refill the grid when the marker's Size or CFrame changes. Mainly a Studio
-- iteration nicety; harmless in live games where markers never move.
ClimbPartsGenerationConfig.RegenerateOnMarkerChange = true

return ClimbPartsGenerationConfig
