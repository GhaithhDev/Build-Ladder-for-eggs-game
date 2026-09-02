return {
	Notifications = {
		Notify = { Name = "Notify", Type = "Event" },
	},

	Monetization = {
		ShowPurchaseLoading = { Name = "ShowPurchaseLoading", Type = "Event" },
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
	},

	UIEffects = {
		FlashWhiteScreen = { Name = "FlashWhiteScreen", Type = "Event" },
	},

	Inventory = {
		SwitchCategory = { Name = "SwitchCategory", Type = "Event" },
	},
	
	Eggs = {
		CarryEgg = { Name = "CarryEgg", Type = "Event"}, -- Client to server
		DropEgg = { Name = "DropEgg", Type = "Event" }, -- Client to server
		PlaceEgg = { Name = "PlaceEgg", Type = "Event" }, -- Client to server
		HatchEgg = { Name = "HatchEgg", Type = "Event" }, -- Client to server (eggId)
		RequestSkipEggGrowth = { Name = "RequestSkipEggGrowth", Type = "Event" }, -- Client to server (eggId) - prompts the GrowOneEgg dev product
		RequestGrowAllEggs = { Name = "RequestGrowAllEggs", Type = "Event" } -- Client to server - prompts the GrowAllEggs dev product
	},

	Animals = {
		PlaceAnimal = { Name = "PlaceAnimal", Type = "Event" }, -- Client to server
		EquipAnimal = { Name = "EquipAnimal", Type = "Event" }, -- Client to server (animalId)
		UnequipAnimal = { Name = "UnequipAnimal", Type = "Event" }, -- Client to server (animalId)
		EquipBestAnimals = { Name = "EquipBestAnimals", Type = "Event" }, -- Client to server
		UnequipAllAnimals = { Name = "UnequipAllAnimals", Type = "Event" } -- Client to server
	},

	Treadmill = {
		RequestUpgrade = { Name = "RequestTreadmillUpgrade", Type = "Event" } -- Client to server
	},

	Base = {
		RequestUpgrade = { Name = "RequestBaseUpgrade", Type = "Event" } -- Client to server
	},
	
	Shop = {
		RequestXpBoost = { Name = "RequestXpBoost", Type = "Event" },
		RequestGamePassPurchase = { Name = "RequestGamePassPurchase", Type = "Event" },
		-- Function (not Event) so the client can await the answer before
		-- marking Treadmill tiles owned - same reasoning as Inventory's
		-- GetInventoryStatus.
		GetShopStatus = { Name = "GetShopStatus", Type = "Function" },
		RequestServerBoost = { Name = "RequestServerBoost", Type = "Event" },
	},

	AnimalIndex = {
		-- Function so the client can await the result before building the
		-- panel - same reasoning as GroupRewards.GetStatus (named
		-- GetIndexStatus here since "GetStatus" is already taken there).
		GetStatus = { Name = "GetIndexStatus", Type = "Function" },
		-- Function (biomeButtonName) -> boolean success, so the client can
		-- await the claim before refreshing the reward button.
		ClaimBiomeReward = { Name = "ClaimBiomeReward", Type = "Function" },
	},
}