--[[
	PainPointOffersService

	Contextual Robux offers: prompts the right Shop pack at the moment a player
	hits a wall, instead of waiting for them to open the Shop and find it.
	  - OfferSpeed: a guard caught them -> the smallest SpeedPack that would
	    have outrun that guard (its chase speed, scaled up by the carried egg's
	    CarrySpeedConfig slowdown, turned into a Speed stat through
	    WalkSpeedConfig), or the largest pack if none gets there.
	  - OfferCash: a purchase failed with "Not Enough Money" -> the smallest
	    MoneyPack that covers the shortfall, or the largest if none does.

	Both only prompt ids PacksService already registered as consumables, so the
	grant runs through its handlers - nothing to fulfil here. Pack sizes come
	from PacksConfig.GetAmount against the player's current progress, the same
	number PacksService will grant. Offers stay off until the tutorial is done
	and the session is PainPointOffersConfig.GRACE_SECONDS old, and are paced
	per kind plus globally so a player on a losing streak isn't buried in
	prompts.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local PacksConfig = require(ReplicatedStorage.Shared.Configs.PacksConfig)
local PainPointOffersConfig = require(ReplicatedStorage.Shared.Configs.PainPointOffersConfig)
local WalkSpeedConfig = require(ReplicatedStorage.Shared.Configs.WalkSpeedConfig)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)
-- Injected in Start(): RewardsService reaches TreadmillService, which requires this module.
local RewardsService

type OfferKind = "Speed" | "Cash"

local PainPointOffersService = {}

-- os.clock() of each player's join, and of their last prompt per kind and
-- across every kind.
local joinedAt: { [Player]: number } = {}
local lastOfferAt: { [Player]: { [string]: number } } = {}
local lastAnyOfferAt: { [Player]: number } = {}

-- Index of the smallest pack in `section` ("Money" / "Speed") whose amount for
-- this player passes covers(), or the largest pack when none does - a partial
-- top-up still beats no offer. PacksConfig lists run smallest to largest.
local function pickPack(player: Player, section: string, covers: (number) -> boolean): number
	local progress = RewardsService.GetProgress(player)
	local entries = (PacksConfig :: any)[section]
	for index in entries do
		if covers(PacksConfig.GetAmount(section, index, progress)) then
			return index
		end
	end
	return #entries
end

-- nil while the pack's id is still a placeholder.
local function getProductId(productsKey: string, index: number): number?
	local products = MonetizationConfig.DevProducts[productsKey]
	local productId = products and products[index]
	if not productId or productId == 0 then
		return nil
	end
	return productId
end

-- Claims the player's next offer of this kind: false while the tutorial is
-- still running, during the session's opening grace period, or while either
-- cooldown hasn't elapsed. Stamps both cooldowns on success, before any prompt
-- goes out, so two triggers in a row can't both pass.
local function tryClaim(player: Player, kind: OfferKind): boolean
	if not DataManager.Get(player, "TutorialCompleted") then
		return false
	end

	local now = os.clock()
	if now - (joinedAt[player] or now) < PainPointOffersConfig.GRACE_SECONDS then
		return false
	end
	local perKind = lastOfferAt[player]
	local lastOfKind = perKind and perKind[kind]
	if lastOfKind and now - lastOfKind < PainPointOffersConfig.Cooldowns[kind] then
		return false
	end
	local lastAny = lastAnyOfferAt[player]
	if lastAny and now - lastAny < PainPointOffersConfig.GLOBAL_COOLDOWN then
		return false
	end

	if not perKind then
		perKind = {}
		lastOfferAt[player] = perKind
	end
	perKind[kind] = now
	lastAnyOfferAt[player] = now
	return true
end

-- A Cash purchase just failed for lack of money; cost is what it would have
-- charged.
function PainPointOffersService.OfferCash(player: Player, cost: number)
	local cashValue = DataManager.Get(player, "Cash")
	if cashValue == nil then
		return
	end

	local cash = BigNumber.FromAny(cashValue)
	local price = BigNumber.New(cost)
	-- Passive income ticks every second, so the gap may already have closed.
	if BigNumber.IsGreaterOrEqual(cash, price) then
		return
	end

	local shortfall = BigNumber.Subtract(price, cash)
	local index = pickPack(player, "Money", function(amount)
		return BigNumber.IsGreaterOrEqual(BigNumber.New(amount), shortfall)
	end)

	local productId = getProductId("MoneyPack", index)
	if not productId or not tryClaim(player, "Cash") then
		return
	end
	MonetizationService.PromptPurchaseById(player, productId)
end

-- A guard just caught the player. guardChaseSpeed is that guard's chase speed
-- (studs/s); carryModifier is the CarrySpeedConfig slowdown of the egg they
-- were holding (1 empty-handed). TreadmillService scales their WalkSpeed by
-- it, so the stat has to cover the slowdown too - otherwise a heavy-egg
-- carrier would look fast enough on paper and still get caught.
function PainPointOffersService.OfferSpeed(player: Player, guardChaseSpeed: number, carryModifier: number, delay: number?)
	local speed = DataManager.Get(player, "Speed")
	if speed == nil then
		return
	end

	local targetWalkSpeed = (guardChaseSpeed + PainPointOffersConfig.OUTRUN_MARGIN) / carryModifier
	local needed = WalkSpeedConfig.ComputeSpeedForWalkSpeed(targetWalkSpeed) - speed
	local index = pickPack(player, "Speed", function(amount)
		return amount >= needed
	end)

	local productId = getProductId("SpeedPack", index)
	if not productId or not tryClaim(player, "Speed") then
		return
	end

	task.delay(delay or 0, function()
		if player.Parent == Players then
			MonetizationService.PromptPurchaseById(player, productId)
		end
	end)
end

function PainPointOffersService.Start(Services)
	RewardsService = Services.RewardsService

	for _, player in Players:GetPlayers() do
		joinedAt[player] = os.clock()
	end
	Players.PlayerAdded:Connect(function(player)
		joinedAt[player] = os.clock()
	end)
	Players.PlayerRemoving:Connect(function(player)
		joinedAt[player] = nil
		lastOfferAt[player] = nil
		lastAnyOfferAt[player] = nil
	end)
end

return PainPointOffersService
