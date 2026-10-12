--[[
	FreezeGuardsController

	The HUD.LeftIcons.LeftIconsFrame.FreezeGuards icon: click -> ask the server
	to prompt the FreezeGuards dev product (FreezeGuardsService). Nothing on
	the icon changes after a purchase - the freeze itself is world-visible
	and the countdown is the "Guards Frozen" row in ActiveBoosts - so unlike
	SpeedPassController there's no refresh to do on PromptProductPurchaseFinished.
	The icon's RobuxPrice label is filled with the product's live price.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local MonetizationUtils = require(ReplicatedStorage.Shared.Utils.MonetizationUtils)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local FreezeGuardsController = {}

function FreezeGuardsController.Start()
	local button = UIRef.Await({ "HUD", "Monetization", "FreezeGuards" })

	UIRef.OnReady({ "HUD", "Monetization", "FreezeGuards", "Icon", "RobuxPrice" }, function(priceLabel)
		local price = MonetizationUtils.GetProductPriceInRobux(MonetizationConfig.DevProducts.FreezeGuards)
		if price then
			(priceLabel :: TextLabel).Text = tostring(price)
		end
		-- On failure, leave the authored placeholder text alone.
	end)

	button.Activated:Connect(function()
		Net:RemoteEvent(RemoteConfig.Shop.RequestFreezeGuards.Name):FireServer()
	end)
end

return FreezeGuardsController
