local TutorialConfig = {}

-- Order the client walks through; TutorialService builds each player's progress table
-- from this list, so adding a section here is all it takes server-side (plus a
-- CompleteSection call wherever it is achieved).
TutorialConfig.Sections = {
	"ChopTrees", -- TreesService: first tree broken
	"Steal", -- CarryEggsService: an egg picked up (the ladder is the means, not a step)
	"PlaceEgg", -- GrowingEggsService: egg placed in the base
	"WaitEgg", -- GrowingEggsService: that egg is ready to hatch
	"HatchEgg", -- InventoryService: hatched animal granted
	"PlacePet", -- AnimalsService: animal placed in the pen
	"Treadmill", -- TreadmillService: player locked onto their treadmill
}

-- Banner text (Main.Frames.Tutorial). WaitEgg gets the live countdown appended.
TutorialConfig.Text = {
	ChopTrees = "Chop a tree to get wood!",
	Steal = "Build a ladder and steal an egg!",
	PlaceEgg = "Bring the egg home and place it in your base.",
	WaitEgg = "Wait for the egg to hatch",
	HatchEgg = "Hatch the egg!",
	PlacePet = "Place your pet in your pen.",
	Treadmill = "Run on the treadmill to get faster!",
}

-- Label under the ObjectiveIndicator arrow. Sections without one get no indicator.
TutorialConfig.IndicatorLabel = {
	ChopTrees = "Chop this tree",
	Steal = "Steal this egg",
	PlaceEgg = "Place the egg here",
	HatchEgg = "Hatch this egg",
	PlacePet = "Place your pet here",
	Treadmill = "Run here",
}

TutorialConfig.TargetRefreshInterval = 0.25 -- seconds between nearest-tree / nearest-egg re-picks

return TutorialConfig
