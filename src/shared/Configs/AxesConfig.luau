--[[
	AxesConfig

	The axes sold in Main.Frames.AxesFrame (AxesController / AxesService). Every
	player holds exactly one axe Tool at a time - which one is PlayerData.EquippedAxe,
	"" meaning DEFAULT_AXE; equipping another one swaps it in (there's no unequip).
	Ownership rides on MonetizationService.OwnsPass under the "Axes" category (the
	same store Trails/Auras use), so a Robux purchase through
	MonetizationConfig.GamePasses.Axes needs no fulfilment code of its own.

	Damage and Cooldown are what an equipped axe changes: they replace
	TreesConfig.Axe.Damage / .Cooldown on both sides. Damage is what TreeController
	takes off a tree per landed swing and what TreesService uses to work out how
	many swings a break should have cost; Cooldown is how long AxeController waits
	between swings and the rate TreesService's swing allowance refills at.
	Everything else about swinging - range, animation - stays in TreesConfig and
	is the same for every axe.
]]

local AxesConfig = {}

export type Item = {
	Name: string,
	Damage: number, -- tree health taken off per landed swing
	-- Seconds between swings (lower = faster). Swings started before the arm
	-- has settled carry on from where it is (AxeSwing), so this can go below
	-- the full WindUp + Strike + Recover of TreesConfig.Swing; anything under
	-- 0.05 is clamped by TreesConfig.Cooldown.
	Cooldown: number,
	CashCost: number, -- 0 = free (only sensible for DEFAULT_AXE)
	Image: string, -- rbxassetid:// shown on the shop card and set as the Tool's TextureId
	-- A ReplicatedStorage.Shared.Assets.Gradients name (Common, UnCommon, Rare, Epic,
	-- Legendary, Mythic, Secret, Cosmic). Colours the card's Rarity label and, through
	-- the Tool's Rarity attribute, the axe's name in the hotbar.
	Rarity: string,
	Order: number, -- position in the shop list, top to bottom
}

-- Everyone holds this one whenever nothing is equipped. It costs nothing and
-- is always owned.
AxesConfig.DEFAULT_AXE = "Wooden"

-- Keyed by id - must match the ReplicatedStorage.Shared.Assets.Axes Tool name
-- exactly (the model handed out on equip) and the MonetizationConfig.GamePasses.Axes
-- key exactly (for the Robux price). The shop card for each entry is cloned at
-- runtime from Main.Frames.AxesFrame's Template by AxesController, so adding an
-- entry here is enough for it to show up.
--
-- Image is one shared placeholder (the shop's axe icon) until each axe gets its own art.
AxesConfig.Items = {
	Wooden = {
		Name = "Wooden Axe",
		Damage = 10,
		Cooldown = 0.65,
		CashCost = 0,
		Image = "rbxassetid://129897889659418",
		Rarity = "Common",
		Order = 1,
	},
	Stone = {
		Name = "Stone Axe",
		Damage = 20,
		Cooldown = 0.6,
		CashCost = 20_000,
		Image = "rbxassetid://94298417127593",
		Rarity = "UnCommon",
		Order = 2,
	},
	Copper = {
		Name = "Copper Axe",
		Damage = 35,
		Cooldown = 0.55,
		CashCost = 250_000,
		Image = "rbxassetid://82084966372779",
		Rarity = "Rare",
		Order = 3,
	},
	["Copper Battle"] = {
		Name = "Copper Battle Axe",
		Damage = 50,
		Cooldown = 0.5,
		CashCost = 2_000_000,
		Image = "rbxassetid://120291394307570",
		Rarity = "Epic",
		Order = 4,
	},
	["Gold Battle"] = {
		Name = "Gold Battle Axe",
		Damage = 75,
		Cooldown = 0.45,
		CashCost = 20_000_000,
		Image = "rbxassetid://100551754497020",
		Rarity = "Legendary",
		Order = 5,
	},
	["Emerald Battle"] = {
		Name = "Emerald Battle Axe",
		Damage = 100,
		Cooldown = 0.4,
		CashCost = 150_000_000,
		Image = "rbxassetid://125140659898356",
		Rarity = "Legendary",
		Order = 6,
	},
	["Diamond Battle"] = {
		Name = "Diamond Battle Axe",
		Damage = 125,
		Cooldown = 0.35,
		CashCost = 1_200_000_000,
		Image = "rbxassetid://80663190463914",
		Rarity = "Mythic",
		Order = 7,
	},
	["Amethyst Battle"] = {
		Name = "Amethyst Battle Axe",
		Damage = 150,
		Cooldown = 0.3,
		CashCost = 8_000_000_000,
		Image = "rbxassetid://79169736382423",
		Rarity = "Cosmic",
		Order = 8,
	},
	["Lava Battle"] = {
		Name = "Lava Battle Axe",
		Damage = 200,
		Cooldown = 0.25,
		CashCost = 50_000_000_000,
		Image = "rbxassetid://134673210036764",
		Rarity = "Secret",
		Order = 9,
	},
} :: { [string]: Item }

-- Returns DEFAULT_AXE for "" (nothing equipped) or an unknown id.
function AxesConfig.Resolve(id: string?): string
	local item = id and id ~= "" and AxesConfig.Items[id]
	return item and id or AxesConfig.DEFAULT_AXE
end

-- Damage of the axe a player with this EquippedAxe is holding.
function AxesConfig.DamageFor(id: string?): number
	return AxesConfig.Items[AxesConfig.Resolve(id)].Damage
end

-- Seconds between swings for the axe a player with this EquippedAxe is holding.
-- Unclamped - pass it through TreesConfig.Cooldown before timing anything by it.
function AxesConfig.CooldownFor(id: string?): number
	return AxesConfig.Items[AxesConfig.Resolve(id)].Cooldown
end

-- Ids in shop order (Order, then name so ties are stable).
function AxesConfig.SortedIds(): { string }
	local ids = {}
	for id in AxesConfig.Items do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		local itemA, itemB = AxesConfig.Items[a], AxesConfig.Items[b]
		if itemA.Order ~= itemB.Order then
			return itemA.Order < itemB.Order
		end
		return a < b
	end)
	return ids
end

return AxesConfig
