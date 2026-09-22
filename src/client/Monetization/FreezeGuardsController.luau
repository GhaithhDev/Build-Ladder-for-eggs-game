--[[
	FreezeGuardsController

	The HUD.LeftIcons.LeftIconsFrame.FreezeGuards icon: click -> ask the server
	to prompt the FreezeGuards dev product (FreezeGuardsService). Nothing on
	the icon changes after a purchase - the freeze itself is world-visible
	and the countdown is the "Guards Frozen" row in ActiveBoosts - so unlike
	SpeedPassController there's no refresh to do on PromptProductPurchaseFinished.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

local LocalPlayer = Players.LocalPlayer

local FreezeGuardsController = {}

function FreezeGuardsController.Start()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	local freezeGuards = playerGui:WaitForChild("HUD"):WaitForChild("Monetization"):WaitForChild("FreezeGuards")

	local button = freezeGuards

	button.Activated:Connect(function()
		Net:RemoteEvent(RemoteConfig.Shop.RequestFreezeGuards.Name):FireServer()
	end)
end

return FreezeGuardsController
