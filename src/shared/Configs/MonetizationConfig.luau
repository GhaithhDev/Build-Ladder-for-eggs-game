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
			Tier2 = 3714445869,
			Tier4 = 3714446057,
			Tier8 = 3714446149,
			Tier16 = 3714446239,
		},

		-- Permanent multiplier unlocks sold in the Shop's Gamepasses section.
		-- Keys must stay in sync with BoostPassesConfig.
		Boosts = {
			Money2x = 3714357186,
			HatchSpeed2x = 3714357075,
		},

		Trails = {
			Green = 3714344992,
			Blue = 3714345209,
			Purple = 3714345319,
			Red = 3714345427,
			Yellow = 3714345687,
		},
		Auras = {
			Purple = 3714345042,
			Red = 3714345246,
			Yellow = 3714345379,
			Green = 3714345477,
			Blue = 3714345630,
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
			Stone = 3714358077,
			Copper = 3714442338,
			["Copper Battle"] = 3714442399,
			["Gold Battle"] = 3714442442,
			["Emerald Battle"] = 3714442497,
			["Diamond Battle"] = 3714442573,
			["Amethyst Battle"] = 3714442617,
			["Lava Battle"] = 3714442642,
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

		GrowAllEggs = 3714458160,
		GrowOneEgg = 3714458061,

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
		WoodCapacity10 = 3714443182, -- +10 WoodCapacity, clamped at WoodCapacityConfig.MaxCapacity
		EggCarry1 = 3714443367, -- +1 EggCarryCapacity, up to EggCarryConfig.MaxCapacity
	},
}
