--[[
	WoodCapacityConfig

	PlayerData.WoodCapacity is the ceiling on PlayerData.Wood: TreesService clamps
	every chopped tree's grant so Wood never goes above it (a 25-Wood tree into a
	player holding 4/10 grants 6), and WoodCapacityService sells +CapacityPerUpgrade
	at a time for Cash, up to MaxCapacity.

	The cost formula lives here rather than in the service so the client's button
	label (UpgradeCapacityController) and the server's charge (WoodCapacityService)
	can't drift apart - same reasoning as TreesConfig.HitsToBreak.
]]

local WoodCapacityConfig = {}

WoodCapacityConfig.BaseCapacity = 10 -- starting capacity; must match Data/Template.lua's WoodCapacity
WoodCapacityConfig.MaxCapacity = 100 -- hard cap on WoodCapacity; placeholder, not final balance
WoodCapacityConfig.CapacityPerUpgrade = 1 -- Wood capacity gained per purchase

-- Exponential curve: the first +1 costs BaseUpgradeCost, every later one costs
-- UpgradeCostGrowth times the previous. Tunable placeholders, not final balance
-- (10 -> 100 at 1.15x ends around $128M, in line with BaseUpgradesConfig's top end).
WoodCapacityConfig.BaseUpgradeCost = 500
WoodCapacityConfig.UpgradeCostGrowth = 1.15

------------------------------------------------------------------------
-- Numbers the client and the server have to agree on
------------------------------------------------------------------------

function WoodCapacityConfig.IsMaxed(capacity: number): boolean
	return capacity >= WoodCapacityConfig.MaxCapacity
end

-- Cash cost of the next +CapacityPerUpgrade from this capacity, or nil once
-- MaxCapacity is reached. Whole dollars, so the label and the charge match.
function WoodCapacityConfig.UpgradeCost(capacity: number): number?
	if WoodCapacityConfig.IsMaxed(capacity) then
		return nil
	end
	local upgradesBought = math.max((capacity - WoodCapacityConfig.BaseCapacity) / WoodCapacityConfig.CapacityPerUpgrade, 0)
	return math.floor(WoodCapacityConfig.BaseUpgradeCost * WoodCapacityConfig.UpgradeCostGrowth ^ upgradesBought)
end

return WoodCapacityConfig
