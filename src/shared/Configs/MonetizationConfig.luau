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
			Tier2 = 3712827501,
			Tier4 = 3712827520,
			Tier8 = 3712827542,
			Tier16 = 3712827577,
		},

		-- Permanent multiplier unlocks sold in the Shop's Gamepasses section.
		-- Keys must stay in sync with BoostPassesConfig.
		Boosts = {
			Money2x = 3711171394,
			HatchSpeed2x = 3711171430,
		},
		
		Trails = {
			Green = 3712827136,
			Blue = 3712827158,
			Purple = 3712827176,
			Red = 3712827202,
			Yellow = 3712827234,
		},
		Auras = {
			Purple = 3712827272,
			Red = 3712827290,
			Yellow = 3712827336,
			Green = 3712827395,
			Blue = 3712827428,
		},

		-- Robux price for each axe in the Axe Shop (Main.Frames.AxesFrame). Keys must
		-- stay in sync with AxesConfig.Items; the default (free) axe has no entry.
		-- AxesController hides a card's Robux button while its id is still 0.
		Axes = {
			Stone = 0,
			Iron = 0,
			Gold = 0,
			Diamond = 0,
		},
	},

	DevProducts = {

		ServerBoost = {
			3714195730, --2x
			3714195798, --4x
			3714195837, -- 6x
			3714195874, --8x
			3714195904, --10x
		},

		SpeedBoost = {
			3712826652,
			3712826674,
			3712826690,
		},
		
		MoneyPack = {
			3712826366,
			3712826385,
			3712826405,
			3712826422,
			3712826445,
		},

		SpeedPack = { 3711171220, 3711171252, 3711171274, 3711171298, 3711171324 },

		GrowAllEggs = 3710092607,
		GrowOneEgg = 3710092651,

		-- Freezes every egg guard server-wide for EggGuardsConfig.FREEZE_DURATION
		-- (FreezeGuardsService). PLACEHOLDER - replace before shipping.
		FreezeGuards = 3714083846,

		-- Fills Wood up to WoodCapacity (WoodProductConfig.AmountFor,
		-- WoodProductService). PLACEHOLDER - replace before shipping.
		WoodProduct = 3714181955,
	},
}
