export type PackEntry = {
	Amount: number,
}

-- One-shot currency/stat packs sold in the Shop's Money and Speed sections.
-- Each list is positionally matched to its MonetizationConfig.DevProducts
-- array (Money[1] <-> DevProducts.MoneyPack[1], etc.), the same convention
-- SpeedBoostConfig uses for DevProducts.SpeedBoost.
--
-- This is the single source of truth for both halves of a pack: PacksService
-- grants Amount server-side and ShopController writes the same Amount into the
-- tile's label, so the price tag and the payout can't drift apart.
return {
	Money = {
		{ Amount = 50_000 },
		{ Amount = 100_000 },
		{ Amount = 250_000 },
		{ Amount = 500_000 },
		{ Amount = 1_000_000 },
	} :: { PackEntry },

	Speed = {
		{ Amount = 50_000 },
		{ Amount = 100_000 },
		{ Amount = 250_000 },
		{ Amount = 500_000 },
		{ Amount = 1_000_000 },
	} :: { PackEntry },
}
