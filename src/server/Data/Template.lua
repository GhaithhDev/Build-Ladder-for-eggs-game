local BigNumber = require(game.ReplicatedStorage.Shared.Modules.BigNumber)

local Template = {
	Cash = BigNumber.New( 0),
	Wood = 0, -- plain number: granted by TreesService per chopped tree, spent by BuildLadderService per climb tile, shown in leaderstats
	-- Ceiling on Wood: TreesService clamps each tree's grant so Wood never
	-- exceeds it; raised +1 at a time by WoodCapacityService (Cash purchase).
	-- Plain number so it replicates to Player.PlayerData.WoodCapacity. Must
	-- match WoodCapacityConfig.BaseCapacity.
	WoodCapacity = 10,

	-- How many eggs can be carried at once: CarryEggsService refuses a pickup
	-- past this many, raised +1 at a time by EggCarryCapacityService (Cash or
	-- the EggCarry1 dev product). Plain number so it replicates to
	-- Player.PlayerData.EggCarryCapacity. Must match EggCarryConfig.BaseCapacity.
	EggCarryCapacity = 1,

	InventoryEggs = {},
	GrowingEggs = {},
	InventoryAnimals = {},
	BaseAnimals = {},

	TreadmillLevel = 1,
	BaseLevel = 1,

	Speed = 1,
	Rebirths = 0,

	OwnedPasses = {},

	-- "" means nothing equipped - the sentinel TrailsConfig/AurasConfig's
	-- GetMultiplierForEquipped already treats as a 1x multiplier.
	EquippedTrail = "",
	EquippedAura = "",

	-- Same "" sentinel: BatsConfig.Resolve turns it into BatsConfig.DEFAULT_BAT,
	-- so a player with nothing equipped is holding the Normal Bat.
	EquippedBat = "",

	-- Same again: AxesConfig.Resolve turns "" into AxesConfig.DEFAULT_AXE (the
	-- free Wooden Axe). Ownership of the paid ones lives in OwnedPasses under
	-- the "Axes" category, like Trails/Auras.
	EquippedAxe = "",

	DiscoveredAnimals = {},
	ClaimedIndexRewards = {}, -- keyed by animal name, one Cash/Speed claim each

	TutorialCompleted = false,

	-- The HUD's Auto Swing toggle (LeftIcons.AutoSwing, AutoSwingController):
	-- with it on, AxeController keeps swinging at whatever tree is in reach
	-- instead of waiting for clicks. On by default, so Reconcile backfills true
	-- for everyone who predates it - and because the test there is `== nil` and
	-- not falsiness, a player who turns it off stays off.
	AutoSwing = true,
	-- Most pipes passed in one Flappy Bird run (MiniGamesService).
	FlappyBest = 0,

	-- Days claimed in the current 7-day cycle (0..7) and os.time() of the last
	-- claim (0 = never). Both scalar so they replicate to Player.PlayerData.
	DailyRewardStreak = 0,
	DailyRewardLastClaimAt = 0,

	-- os.time() last stamped while the player was in game (0 = never), and the
	-- offline earnings waiting to be claimed. See OfflineEarningsService.
	LastOnlineAt = 0,
	PendingOfflineCash = 0,
	PendingOfflineSeconds = 0,

	-- { { Id, Reward } } won but not yet paid - paid as the spin strip lands,
	-- or on the next join if the player left first.
	FreeGiftPending = {},
	-- Banked free uses of the FreezeGuards dev product (FreezeGuardsService).
	FreeFreezeGuards = 0,
}

return Template
