--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)

local localPlayer = Players.LocalPlayer

local CashDisplayController = {}

local amountLabel: TextLabel

local function Refresh()
	local formatted = BigNumber.Format({
		mantissa = localPlayer:GetAttribute("CashMantissa") or 0,
		exponent = localPlayer:GetAttribute("CashExponent") or 0,
	})
	amountLabel.Text = `${formatted}`
end

function CashDisplayController.Start()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	amountLabel = playerGui:WaitForChild("Main"):WaitForChild("CashDisplay"):WaitForChild("Amount") :: TextLabel

	localPlayer:GetAttributeChangedSignal("CashMantissa"):Connect(Refresh)
	localPlayer:GetAttributeChangedSignal("CashExponent"):Connect(Refresh)
	Refresh()
end

return CashDisplayController
