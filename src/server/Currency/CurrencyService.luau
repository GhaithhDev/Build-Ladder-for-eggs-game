--[[
	CurrencyService

	Passive income: once per second, every player's PlayerData.BaseAnimals adds its
	AnimalsConfig.Pets[animalName].MoneyPerSecond into PlayerData.Cash. Deliberately a
	single data-driven, server-wide loop rather than piggybacked onto each animal's own
	PathfindingAgent.RunLoop (AnimalsService) - economy bookkeeping shouldn't be
	coupled to whether a given animal's visual NPC instance happens to be spawned, and
	one Cash update per player per second is cheaper than N per-animal writes every
	0.5s.

	Cash itself is a BigNumber (src/shared/Modules/BigNumber.luau), not a plain
	number, so it's replicated to clients via two plain-number Attributes
	(CashMantissa/CashExponent) on the Player instance rather than through
	DataManager.SyncToClient (which silently skips table values) - the same
	Attribute + GetAttributeChangedSignal pattern ReplicatedTween/GrowingEggGuiController
	already use for other continuously-changing values.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local CurrencyConfig = require(ReplicatedStorage.Shared.Configs.CurrencyConfig)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)

--//Services
local AnimalsService = require(ServerScriptService.Server.NPCs.AnimalsService)
local DataManager = require(ServerScriptService.Server.Data.Manager)

local CurrencyService = {}

local function SyncCashAttributes(player: Player, cash: BigNumber.BigNumber)
	player:SetAttribute("CashMantissa", cash.mantissa)
	player:SetAttribute("CashExponent", cash.exponent)
end

-- Affordability check + deduction + attribute resync in one call - the
-- reusable spend primitive any service should call instead of hand-rolling
-- Get/Compare/Set/Sync.
function CurrencyService.TrySpend(player: Player, cost: BigNumber.BigNumber): boolean
	local currentCash = BigNumber.FromAny(DataManager.Get(player, "Cash"))
	if not BigNumber.IsGreaterOrEqual(currentCash, cost) then
		return false
	end

	local newCash = BigNumber.Subtract(currentCash, cost)
	DataManager.Set(player, "Cash", newCash)
	SyncCashAttributes(player, newCash)
	return true
end

-- Grant-side counterpart to TrySpend - the reusable primitive any service
-- should call to add Cash instead of hand-rolling Get/Add/Set/Sync.
function CurrencyService.Add(player: Player, amount: number)
	local currentCash = BigNumber.FromAny(DataManager.Get(player, "Cash"))
	local newCash = BigNumber.Add(currentCash, BigNumber.New(amount))
	DataManager.Set(player, "Cash", newCash)
	SyncCashAttributes(player, newCash)
end

local function InitPlayerCash(player: Player)
	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end

	SyncCashAttributes(player, BigNumber.FromAny(DataManager.Get(player, "Cash")))
end

local function Tick()
	for _, player in Players:GetPlayers() do
		local baseAnimals = DataManager.Get(player, "BaseAnimals")
		if not baseAnimals then
			continue
		end

		local perSecond = 0
		for _, data in baseAnimals do
			local petConfig = AnimalsConfig.Pets[data.AnimalName]
			if petConfig then
				perSecond += petConfig.MoneyPerSecond * AnimalsService.GetSizeMoneyMultiplier(data.AnimalName, data.Scale)
			end
		end
		if perSecond <= 0 then
			continue
		end

		local currentCash = BigNumber.FromAny(DataManager.Get(player, "Cash"))
		local delta = BigNumber.New(perSecond * CurrencyConfig.CASH_TICK_INTERVAL)
		local newCash = BigNumber.Add(currentCash, delta)

		DataManager.Set(player, "Cash", newCash)
		SyncCashAttributes(player, newCash)
	end
end

function CurrencyService.Start(Services)
	for _, player in Players:GetPlayers() do
		task.spawn(InitPlayerCash, player)
	end
	Players.PlayerAdded:Connect(InitPlayerCash)

	task.spawn(function()
		while true do
			task.wait(CurrencyConfig.CASH_TICK_INTERVAL)
			Tick()
		end
	end)
end

return CurrencyService
