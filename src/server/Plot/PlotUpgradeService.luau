--[[
	PlotUpgradeService

	Validates + applies RequestBaseUpgrade: ownership, level cap, Cash cost,
	then increments PlayerData.BaseLevel and re-runs PlotAssignment's full
	base setup (respawns the ServerAssets.Plots.PlotLevel<n> model, redoes
	the player sign + pen door, restores base animals/growing eggs - the
	previous base model and everything cloned under it get destroyed by
	PlotBaseSpawner.SpawnBase's own ClearAllChildren).
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local BaseUpgradesConfig = require(ReplicatedStorage.Shared.Configs.BaseUpgradesConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Services
local CurrencyService = require(ServerScriptService.Server.Currency.CurrencyService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local PlotAssignment = require(ServerScriptService.Server.Plot.PlotAssignment)

local PlotUpgradeService = {}

local function OnRequestUpgrade(player: Player)
	local currentLevel = DataManager.Get(player, "BaseLevel") or 1
	if currentLevel >= BaseUpgradesConfig.MAX_LEVEL then
		return
	end

	local nextLevel = currentLevel + 1
	local levelConfig = BaseUpgradesConfig.Levels[nextLevel]
	if not levelConfig or not levelConfig.UpgradeCost then
		return
	end

	if not CurrencyService.TrySpend(player, BigNumber.New(levelConfig.UpgradeCost)) then
		Net:RemoteEvent(RemoteConfig.Notifications.Notify.Name):FireClient(player, "error", "Not Enough Money")
		return
	end

	DataManager.Set(player, "BaseLevel", nextLevel)
	PlotAssignment.RefreshPlotBase(player)
	Net:RemoteEvent(RemoteConfig.Notifications.Notify.Name):FireClient(player, "success", "Successfully Upgraded your Base!")
end

function PlotUpgradeService.Start()
	Net:Connect(RemoteConfig.Base.RequestUpgrade.Name, OnRequestUpgrade)
end

return PlotUpgradeService
