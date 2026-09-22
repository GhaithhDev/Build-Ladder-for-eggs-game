--[[
	WoodProductConfig

	The WoodProduct dev product (HUD.Monetization.WoodProduct): one purchase
	fills Wood up to WoodCapacity - one full climb, whatever the player's stage.
	(A fixed amount was a single tree's worth that stopped mattering once
	capacity grew.) AmountFor is the single source of truth for both halves of
	the purchase: WoodProductService grants it and WoodProductController writes
	it into the button's label, so the price tag and the payout can't drift
	apart - same reasoning as PacksConfig.
]]

local WoodProductConfig = {}

-- Wood one purchase grants a player holding `wood` of `capacity`.
function WoodProductConfig.AmountFor(wood: number, capacity: number): number
	return math.max(math.floor(capacity - wood), 0)
end

return WoodProductConfig
