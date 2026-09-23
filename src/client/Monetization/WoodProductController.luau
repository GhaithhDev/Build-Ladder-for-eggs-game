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

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WoodProductConfig = require(ReplicatedStorage.Shared.Configs.WoodProductConfig)
local UIRef = require(script.Parent.Parent.UI.UIRef)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)


local WoodProductController = {}

function WoodProductController.Start()
	local button = UIRef.Await({ "HUD", "Monetization", "WoodProduct" }) :: TextButton
	local amount = button:WaitForChild("Amount") :: TextLabel

	local woodValue = PlayerDataClient.Await("Wood") :: NumberValue
	local capacityValue = PlayerDataClient.Await("WoodCapacity") :: NumberValue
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
