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
-- Hard cap on WoodCapacity. Climbing every wall to AncientLands takes ~138 Wood
-- (131 tile rows plus the odd seam double-build), so 150 leaves a little slack.
WoodCapacityConfig.MaxCapacity = 150
WoodCapacityConfig.CapacityPerUpgrade = 1 -- Wood capacity gained per purchase

-- Power curve: the +1 bought at capacity c costs
-- UpgradeCostScale * (c / BaseCapacity) ^ UpgradeCostExponent + UpgradeCostFlat.
-- Unlike a fixed-ratio exponential it grows fastest early and flattens late,
-- which tracks the per-area income jumps: the Wood each area needs (15, 26, 39,
-- 56, 78, 105, 138) costs about the same share of the previous area's income.
-- 10 -> 11 is $11k, 56 -> 57 is ~$28M, 149 -> 150 is ~$5B.
WoodCapacityConfig.UpgradeCostScale = 3000
WoodCapacityConfig.UpgradeCostExponent = 5.3
WoodCapacityConfig.UpgradeCostFlat = 8000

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
	local ratio = math.max(capacity, WoodCapacityConfig.BaseCapacity) / WoodCapacityConfig.BaseCapacity
	return math.floor(
		WoodCapacityConfig.UpgradeCostScale * ratio ^ WoodCapacityConfig.UpgradeCostExponent
			+ WoodCapacityConfig.UpgradeCostFlat
	)
end

return WoodCapacityConfig
