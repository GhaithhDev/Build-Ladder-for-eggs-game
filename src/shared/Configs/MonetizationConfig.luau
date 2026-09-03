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

		-- Permanent multiplier unlocks sold in the Shop's Gamepasses section.
		-- Keys must stay in sync with BoostPassesConfig.
		Boosts = {
			Money2x = 3711171394,
			HatchSpeed2x = 3711171430,
		},
		
		Trails = {
			Green = 3609493687,
			Blue = 3609494338,
			Purple = 3609494226,
			Red = 3609493720,
			Yellow = 3610057268,
		},
		Auras = {
			Purple = 3609494603,
			Red = 3609494562,
			Yellow = 3609494511,
			Green = 3609494450,
			Blue = 3610059576,
		},
	},

	DevProducts = {

		ServerBoost = {
			3610006541, --2x
			3610006599, --4x
			3610007385, -- 6x
			3610007433, --8x
			3610007469, --10x
		},

		SpeedBoost = {
			3609881067,
			3609881433,
			3609881495,
		},
		
		MoneyPack = {
			3556063206,
			3556065216,
			3556065681,
			3556066181,
			3556066721,
		},

		SpeedPack = { 3711171220, 3711171252, 3711171274, 3711171298, 3711171324 },

		GrowAllEggs = 3710092607,
		GrowOneEgg = 3710092651
	},
}
