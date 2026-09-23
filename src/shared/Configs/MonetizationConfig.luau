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

		-- One-off passes that aren't part of a tiered set (the grant toast reads
		-- "Purchased VIP (Passes)!"). VIP unlocks the VIP trees - one per area,
		-- TreesConfig.Levels.VIP - and swinging at one without it is what prompts
		-- this product (TreeController -> VIPController -> ShopService).
		Passes = {
			VIP = 3714257512,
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
			3714196018, -- 10 minutes
			3714196045, -- 30 minutes
			3714196082, -- 60 minutes
		},

		MoneyPack = {
			3714243883, -- Small Cash pack
			3714243919, -- Big Cash pack
			3714243968, -- Huge Cash pack
			3714243999, -- Mega Cash pack
			3714244084, -- Ultra Cash pack
		},

		SpeedPack = {
			3714244172, -- Small Speed Pack
			3714244211, -- Big Speed Pack
			3714244257, -- Huge Speed Pack
			3714244310, -- Mega Speed Pack
			3714244353, -- Ultra Speed Pack
		},

		GrowAllEggs = 3710092607,
		GrowOneEgg = 3710092651,

		-- Freezes every egg guard server-wide for EggGuardsConfig.FREEZE_DURATION
		-- (FreezeGuardsService). PLACEHOLDER - replace before shipping.
		FreezeGuards = 3714083846,

		-- Fills Wood up to WoodCapacity (WoodProductConfig.AmountFor,
		-- WoodProductService). PLACEHOLDER - replace before shipping.
		WoodProduct = 3714244447,

		-- The two UpgradesShop Robux buttons (Main.Frames.UpgradesShop). Both
		-- grant cumulative, persisted capacity, so both register with
		-- RegisterConsumable's confirmSave flag - see the note beside the
		-- consumable branch in MonetizationService.processReceipt.
		-- PLACEHOLDER - create them in the Creator Dashboard before shipping.
		WoodCapacity10 = 0, -- +10 WoodCapacity, clamped at WoodCapacityConfig.MaxCapacity
		EggCarry1 = 0, -- +1 EggCarryCapacity, up to EggCarryConfig.MaxCapacity
	},
}
