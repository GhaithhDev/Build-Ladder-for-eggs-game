--[[
	WoodProductController

	The HUD.Monetization.WoodProduct button: its Amount label shows the Wood a
	purchase would fill right now ("+{WoodProductConfig.AmountFor}", "FULL" at
	capacity), and a click asks the server to prompt the WoodProduct dev
	product (WoodProductService, which refuses with a toast if Wood is already
	full). The grant itself shows up through the usual Wood pipeline -
	WoodCollect's "+1" burst and WoodDisplayController - and the label follows
	the Wood value, so there's nothing to refresh on PromptProductPurchaseFinished.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WoodProductConfig = require(ReplicatedStorage.Shared.Configs.WoodProductConfig)

local LocalPlayer = Players.LocalPlayer

local WoodProductController = {}

function WoodProductController.Start()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	local button = playerGui:WaitForChild("HUD"):WaitForChild("Monetization"):WaitForChild("WoodProduct") :: TextButton
	local amount = button:WaitForChild("Amount") :: TextLabel

	local playerData = LocalPlayer:WaitForChild("PlayerData")
	local woodValue = playerData:WaitForChild("Wood") :: NumberValue
	local capacityValue = playerData:WaitForChild("WoodCapacity") :: NumberValue
	local function refreshAmount()
		local fill = WoodProductConfig.AmountFor(woodValue.Value, capacityValue.Value)
		amount.Text = if fill > 0 then `+{fill}` else "FULL"
	end
	refreshAmount()
	woodValue.Changed:Connect(refreshAmount)
	capacityValue.Changed:Connect(refreshAmount)

	button.Activated:Connect(function()
		Net:RemoteEvent(RemoteConfig.Wood.RequestPurchase.Name):FireServer()
	end)
end

return WoodProductController
