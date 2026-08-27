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
	}
}