local TutorialConfig = {}

-- Order the client walks through; TutorialService builds each player's progress table
-- from this list, so adding a section here is all it takes server-side (plus a
-- CompleteSection call wherever it is achieved). The last four are UI steps: the
-- server hands the player the cash they need when each becomes active
-- (TutorialService's activation hooks) and the client spotlights the button.
TutorialConfig.Sections = {
	"ChopTrees", -- TreesService: first tree broken
	"Steal", -- CarryEggsService: an egg picked up (the ladder is the means, not a step)
	"PlaceEgg", -- GrowingEggsService: egg placed in the base
	"WaitEgg", -- GrowingEggsService: that egg is ready to hatch
	"HatchEgg", -- InventoryService: hatched animal granted
	"PlacePet", -- AnimalsService: animal placed in the pen
	"Treadmill", -- TreadmillService: player locked onto their treadmill
	"BuyAxe", -- AxesService: an axe granted (cheapest unowned one's cost is given first)
	"UpgradeCapacity", -- WoodCapacityService: capacity upgraded (next step's cost is given first)
	"BuyTrail", -- TrailsAndAurasService: a trail granted (cheapest unowned one's cost is given first)
	"DailyReward", -- DailyRewardsService: a reward claimed (skipped when none is claimable)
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
	BuyAxe = "Buy a new axe at the Axe Shop!",
	UpgradeCapacity = "Upgrade your wood capacity!",
	BuyTrail = "Buy a new trail at the Trail Shop!",
	DailyReward = "Claim your daily reward!",
}

-- Banner text while a UI section is done but its frame is still open: the X is
-- spotlit and the next section waits for the frame to close.
TutorialConfig.CloseText = {
	BuyAxe = "Close the shop to continue",
	BuyTrail = "Close the shop to continue",
	DailyReward = "Close the rewards to continue",
}

-- Label under the ObjectiveIndicator arrow. Sections without one get no indicator.
TutorialConfig.IndicatorLabel = {
	ChopTrees = "Chop this tree",
	Steal = "Steal this egg",
	PlaceEgg = "Place the egg here",
	HatchEgg = "Hatch this egg",
	PlacePet = "Place your pet here",
	Treadmill = "Run here",
	BuyAxe = "Axe Shop",
	BuyTrail = "Trail Shop",
}


-- BuyAxe starts the moment the player locks onto the treadmill (that completes the
-- Treadmill step). When they jump off it, TutorialService drops them at
-- Workspace.Functional[AxeShopTeleportMarker], so they don't have to walk to the shop.
TutorialConfig.AxeShopTeleportMarker = "AxesShopTp"

TutorialConfig.TargetRefreshInterval = 0.25 -- seconds between nearest-tree / nearest-egg re-picks
TutorialConfig.ReopenDelay = 1.5 -- seconds before a frame the tutorial opened itself (DailyRewards) is reopened after being closed early

return TutorialConfig
