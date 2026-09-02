-- GamePasses: permanent one-time unlocks (ownership-tracked, idempotent).
-- Names must be globally unique across all GamePasses categories - they all
-- write into the same flat DataManager "OwnedPasses" store.

-- DevProducts: repeatable/consumable purchases, fulfilled dynamically via
-- MonetizationService.RegisterConsumable by whichever feature owns them.

-- PLACEHOLDER ProductIds (0) - replace with real Developer Product IDs from
-- the Creator Dashboard. MonetizationService.Start() warns loudly for any
-- entry still at 0.
return {
	GamePasses = {
		SpeedPass = {
			Tier2 = 3610006200,
			Tier4 = 3610006259,
			Tier8 = 3610006311,
			Tier16 = 3610006357,
		},
	},

	DevProducts = {
		GrowAllEggs = 3710092607,
		GrowOneEgg = 3710092651
	},
}
