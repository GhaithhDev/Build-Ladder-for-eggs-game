return {
	Notifications = {
		Notify = { Name = "Notify", Type = "Event" },
		Confetti = { Name = "Conffeti", Type = "Event"},
		SecretEggSpawned = { Name = "SecretEggSpawned", Type = "Event" }, -- Server to all clients (eggName, areaName) - Secret or Eternal egg
		ClaimShowcase = { Name = "ClaimShowcase", Type = "Event" }, -- Server to client (kind: ClaimShowcaseConfig.Kinds, value: amount or egg/animal name)
	},

	Monetization = {
		ShowPurchaseLoading = { Name = "ShowPurchaseLoading", Type = "Event" },
		-- Server to one client (packIndex, amount): a guard caught them, so show
		-- the Speed pack offer as HUD.PurchaseSpeedPopup instead of a Robux
		-- dialog mid-chase. Tapping it fires Shop.RequestPackPurchase like any
		-- Shop tile, so nothing here fulfils a purchase.
		ShowSpeedOffer = { Name = "ShowSpeedOffer", Type = "Event" },
	},

	GroupRewards = {
		GetStatus = { Name = "GetStatus", Type = "Function" },
		-- Function (not Event) so the client can await completion before
		-- refreshing status.
		ClaimReward = { Name = "ClaimReward", Type = "Function" },
	},

	Animations = {
		PlayAnimation = { Name = "PlayAnimation", Type = "Event" },
		StopAnimation = { Name = "StopAnimation", Type = "Event" },
		ResumeAnimation = { Name = "ResumeAnimation", Type = "Event" },
		AdjustAnimationSpeed = { Name = "AdjustAnimationSpeed", Type = "Event" }, -- Server to all clients (character, animationName, speed)
	},

	UIEffects = {
		FlashScreen = { Name = "FlashScreen", Type = "Event" }, -- Server to client (mode: "White" | "Green" | "Red", overrideFadeTime: number?)
	},

	Sounds = {
		PlayLocalSound = { Name = "PlayLocalSound", Type = "Event" }, -- Server to client (sfxName: child of SoundService.SFX)
	},

	Inventory = {
		SwitchCategory = { Name = "SwitchCategory", Type = "Event" },
		GetInventoryStatus = { Name = "GetInventoryStatus", Type = "Function" },
		-- BuyWithCash/EquipItem are Functions (not Events) so the client can
		-- await server completion before refreshing status - an Event fired
		-- right before a status refresh isn't guaranteed to have finished
		-- processing yet.
		BuyWithCash = { Name = "BuyWithCash", Type = "Function" },
		RequestRobuxPurchase = { Name = "RequestRobuxPurchase", Type = "Event" },
		EquipItem = { Name = "EquipItem", Type = "Function" },

		-- A Function so the panel only plays the sell sound for a sale that went through.
		SellSelected = { Name = "SellSelected", Type = "Function" }, -- (itemIds: {string}) -> boolean
	},

	Eggs = {
		CarryEgg = { Name = "CarryEgg", Type = "Event" }, -- Client to server
		DropEgg = { Name = "DropEgg", Type = "Event" }, -- Client to server
		PlaceEgg = { Name = "PlaceEgg", Type = "Event" }, -- Client to server
		HatchEgg = { Name = "HatchEgg", Type = "Event" }, -- Client to server (eggId)
		RequestSkipEggGrowth = { Name = "RequestSkipEggGrowth", Type = "Event" }, -- Client to server (eggId) - prompts the GrowOneEgg dev product
		RequestGrowAllEggs = { Name = "RequestGrowAllEggs", Type = "Event" }, -- Client to server - prompts the GrowAllEggs dev product
		-- Client to server (no args): buy the next +1 EggCarryCapacity for Cash,
		-- from the UpgradesShop's UpgradeCarry panel. Cost comes from
		-- EggCarryConfig.UpgradeCost on both sides.
		RequestCarryUpgrade = { Name = "RequestEggCarryUpgrade", Type = "Event" },
		-- Client to server (no args): prompts the EggCarry1 dev product, unless
		-- EggCarryCapacity is already maxed (then a Notify toast instead).
		RequestCarryRobux = { Name = "RequestEggCarryRobux", Type = "Event" },
	},

	Animals = {
		PlaceAnimal = { Name = "PlaceAnimal", Type = "Event" }, -- Client to server
		EquipAnimal = { Name = "EquipAnimal", Type = "Event" }, -- Client to server (animalId)
		UnequipAnimal = { Name = "UnequipAnimal", Type = "Event" }, -- Client to server (animalId)
		EquipBestAnimals = { Name = "EquipBestAnimals", Type = "Event" }, -- Client to server
		UnequipAllAnimals = { Name = "UnequipAllAnimals", Type = "Event" }, -- Client to server
	},

	Fuse = {
		-- Function ({ animalId }) -> { EggName, WeightKg, Roll }?, nil when the
		-- server refused (and toasted why), so the panel can play the reveal.
		FusePets = { Name = "FusePets", Type = "Function" },
	},

	Mount = {
		Mount = { Name = "MountAnimal", Type = "Event" }, -- Client to server (animalId)
		Dismount = { Name = "DismountAnimal", Type = "Event" }, -- Client to server
	},

	Treadmill = {
		RequestUpgrade = { Name = "RequestTreadmillUpgrade", Type = "Event" }, -- Client to server
		RequestX2Boost = { Name = "RequestTreadmillX2Boost", Type = "Event" }, -- Client to server; answered via PlayerData.TreadmillX2Active
	},

	Base = {
		RequestUpgrade = { Name = "RequestBaseUpgrade", Type = "Event" }, -- Client to server
	},

	MiniGames = {
		StartFlappyRun = { Name = "StartFlappyRun", Type = "Event" }, -- Client to server, on a run's first flap
		-- Function (pipes) -> { Reward, Best }?, nil when there was no run to finish.
		FinishFlappyRun = { Name = "FinishFlappyRun", Type = "Function" },
	},

	FreeGifts = {
		GetStatus = { Name = "FreeGiftsGetStatus", Type = "Function" },
		-- Function (tierIndex) -> { Entry, Reward, Label }?, nil when refused, so
		-- the panel can play the spin strip onto the entry the server picked.
		Spin = { Name = "FreeGiftsSpin", Type = "Function" },
	},

	Rebirth = {
		-- Function () -> boolean, so the panel's button can wait out the answer
		-- instead of letting a double-click send two requests.
		RequestRebirth = { Name = "RequestRebirth", Type = "Function" },
	},

	Teleport = {
		-- Client to server (destination: a TeleportConfig.Destinations key). An
		-- Event, not a Function - the server answers with the teleport itself or
		-- a Notify toast, so there's nothing for the client to await.
		Request = { Name = "RequestTeleport", Type = "Event" },
	},

	Shop = {
		RequestGamePassPurchase = { Name = "RequestGamePassPurchase", Type = "Event" },
		-- Function (not Event) so the client can await the answer before
		-- marking Treadmill tiles owned - same reasoning as Inventory's
		-- GetInventoryStatus.
		GetShopStatus = { Name = "GetShopStatus", Type = "Function" },
		RequestSpeedBoost = { Name = "RequestSpeedBoost", Type = "Event" },
		RequestServerBoost = { Name = "RequestServerBoost", Type = "Event" },
		-- Client to server (packType "Money"|"Speed", index) - one remote for
		-- both pack sections, the way RequestGamePassPurchase is generic over
		-- GamePasses categories.
		RequestPackPurchase = { Name = "RequestPackPurchase", Type = "Event" },
		-- Client to server (no args) - prompts the FreezeGuards dev product. An
		-- Event, not a Function: the server answers with the purchase prompt or
		-- a Notify toast, and the freeze itself is visible to everyone anyway.
		RequestFreezeGuards = { Name = "RequestFreezeGuards", Type = "Event" },
	},

	Admin = {
		-- Functions (not Events) so the panel can await the outcome and show
		-- it - same reasoning as Inventory.BuyWithCash above. A command may
		-- also be queued for an offline target, so "it worked" is the only
		-- signal the admin gets about where it actually landed.
		RunCommand = { Name = "AdminRunCommand", Type = "Function" }, -- (command, args) -> ok, message
		ResolveTarget = { Name = "AdminResolveTarget", Type = "Function" }, -- (name) -> resolution
		GetStatus = { Name = "AdminGetStatus", Type = "Function" }, -- () -> isAdmin
		AdminAnnouncement = { Name = "AdminAnnouncement", Type = "Event" },
	},

	Bats = {
		-- Function (not Event) so the index panel can await the outcome before
		-- relabelling its button - same reasoning as Inventory.EquipItem.
		-- (batId, "" for the default bat) -> boolean
		EquipBat = { Name = "EquipBat", Type = "Function" },
	},

	AnimalIndex = {
		-- Function so the client can await the result before building the
		-- panel - same reasoning as GroupRewards.GetStatus (named
		-- GetIndexStatus here since "GetStatus" is already taken there).
		GetStatus = { Name = "GetIndexStatus", Type = "Function" },
		-- Function (animalName) -> boolean success, so the client can
		-- await the claim before refreshing the reward button.
		ClaimAnimalReward = { Name = "ClaimAnimalReward", Type = "Function" },
		-- Function () -> number claimed, so the client can await the payout
		-- before refreshing - same reasoning as ClaimAnimalReward.
		ClaimAllAnimalRewards = { Name = "ClaimAllAnimalRewards", Type = "Function" },
	},

	Tutorial = {
		GetTutorialData = { Name = "GetTutorialData", Type = "Function" },
		TutorialInfoUpdated = { Name = "TutorialInfoUpdated", Type = "Event"}
	},

	Events = {
		AbductionStarted = { Name = "AbductionStarted", Type = "Event" }, -- Server to client (suckedWorldPosition)
	},

	DailyRewards = {
		-- Function so the client can await the state before rendering the cards.
		GetStatus = { Name = "GetDailyRewardsStatus", Type = "Function" },
		-- Function (day) -> boolean success, so the client can await the claim
		-- before refreshing - same reasoning as AnimalIndex.ClaimAnimalReward.
		Claim = { Name = "ClaimDailyReward", Type = "Function" },
	},

	PlaytimeRewards = {
		GetStatus = { Name = "GetPlaytimeRewardsStatus", Type = "Function" },
		-- Function (tierIndex) -> boolean success
		Claim = { Name = "ClaimPlaytimeReward", Type = "Function" },
	},

	LeaveReward = {
		-- Client to server (no args): "the player just came back from the Roblox
		-- menu". Function, because the reply is the offer itself - nil when the
		-- server refuses (tutorial unfinished, session too short, already offered)
		-- and the client then shows nothing. Eligibility is never the client's to
		-- decide; it only reports the menu event.
		Request = { Name = "RequestLeaveReward", Type = "Function" },
		-- Function (no args) -> boolean success, so the popup can wait for the
		-- grant before closing itself.
		Claim = { Name = "ClaimLeaveReward", Type = "Function" },
	},

	OfflineEarnings = {
		-- Function () -> { Cash, Seconds }?, nil when there's nothing to claim.
		GetStatus = { Name = "GetOfflineEarningsStatus", Type = "Function" },
		-- Function () -> boolean success, so the popup can wait for the payout
		-- before closing.
		Claim = { Name = "ClaimOfflineEarnings", Type = "Function" },
	},

	Trees = {
		-- Client to server (no args): "I swung my axe". Server to nearby clients
		-- (swingerUserId) so they play the arm swing too - joints moved from code
		-- don't replicate.
		Swing = { Name = "TreeSwing", Type = "Event" },
		-- Client to server (levelName): a client-side tree was chopped all the
		-- way down; TreesService checks it against the swings it has seen and
		-- grants that level's Wood.
		TreeBroken = { Name = "TreeBroken", Type = "Event" },
		-- Client to server (enabled: boolean): the HUD's Auto Swing toggle. The
		-- server doesn't act on it, it only persists it so the choice survives a
		-- rejoin; the client's icon follows PlayerData.AutoSwing rather than its
		-- own guess about whether the write took.
		SetAutoSwing = { Name = "SetAutoSwing", Type = "Event" },
	},

	Wood = {
		-- Client to server (count: 1 or 10): buy that many +1 WoodCapacity steps
		-- for Cash, from the UpgradesShop's UpgradeStorage panel. The price is
		-- WoodCapacityConfig.UpgradeCostFor on both sides; the server validates
		-- the count rather than trusting it.
		RequestCapacityUpgrade = { Name = "RequestWoodCapacityUpgrade", Type = "Event" },
		-- Client to server (no args): prompts the WoodCapacity10 dev product,
		-- unless WoodCapacity is already maxed (then a Notify toast instead).
		RequestCapacityRobux = { Name = "RequestWoodCapacityRobux", Type = "Event" },
		-- Client to server (no args): prompts the WoodProduct dev product, unless
		-- Wood is already at capacity (then a Notify toast instead).
		RequestPurchase = { Name = "RequestWoodPurchase", Type = "Event" },
	},

	Axes = {
		-- Its own set rather than the Inventory ones: Net:Handle allows one
		-- handler per name and TrailsAndAurasService already owns those.
		-- Functions so the shop can await the outcome before refreshing -
		-- same reasoning as Inventory.BuyWithCash.
		GetStatus = { Name = "GetAxesStatus", Type = "Function" },
		BuyWithCash = { Name = "BuyAxeWithCash", Type = "Function" }, -- (axeId) -> boolean
		RequestRobuxPurchase = { Name = "RequestAxeRobuxPurchase", Type = "Event" }, -- (axeId)
		Equip = { Name = "EquipAxe", Type = "Function" }, -- (axeId) -> boolean
	},

	Climb = {
		-- Client to server (tileCount): "I built this many tiles, take the Wood."
		-- An Event, not a Function, so the build never waits on the round-trip -
		-- BuildLadderController predicts affordability locally and settles on the
		-- ack below.
		BuildTiles = { Name = "BuildClimbTiles", Type = "Event" },
		-- Server to client (requestedCost, newWood): the authoritative balance
		-- after a BuildTiles request was processed, so the client's prediction
		-- can drop that request from its in-flight total.
		BuildTilesAck = { Name = "BuildClimbTilesAck", Type = "Event" },
		-- Server to client (no args): let go of the ladder, something is about to
		-- move this character. Climbing is client-authoritative, so a live
		-- AlignPosition on the client's own root part would drag it straight back
		-- through a server PivotTo. Fired by TeleportPrep.Prepare.
		ForceStop = { Name = "ForceStopClimb", Type = "Event" },
		-- Server to client (no args): the player just banked eggs in Bases, so
		-- their built ladder goes back to unbuilt. Fired by ZoneTrackerService
		-- only on a real claim - crossing empty-handed keeps the ladder - and by
		-- TreesService when the player breaks a non-VIP tree.
		ResetLadder = { Name = "ResetClimbLadder", Type = "Event" },
	},

	Gifting = {
		SendGiftRequest = { Name = "SendGiftRequest", Type = "Event" }, -- Client to server ({ TargetPlayer })
		AcceptGiftRequest = { Name = "AcceptGiftRequest", Type = "Event" }, -- Client to server
		DeclineGiftRequest = { Name = "DeclineGiftRequest", Type = "Event" }, -- Client to server
		OnGiftReceived = { Name = "OnGiftReceived", Type = "Event" }, -- Server to client (senderPlayer, itemName)
		-- Server to client - the pending offer is gone (timed out, sender left,
		-- sender no longer holds it), so close the accept prompt.
		OnGiftCancelled = { Name = "OnGiftCancelled", Type = "Event" },
	},
}
