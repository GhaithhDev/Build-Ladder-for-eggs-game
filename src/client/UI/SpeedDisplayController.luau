--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

local localPlayer = Players.LocalPlayer

local SpeedDisplayController = {}

local amountLabel: TextLabel

local function Refresh(speedValue: NumberValue)
	amountLabel.Text = `{NumberFormat.Format(speedValue.Value)} Speed`
end

function SpeedDisplayController.Start()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	amountLabel = playerGui:WaitForChild("Main"):WaitForChild("SpeedBackground"):WaitForChild("SpeedAmount") :: TextLabel

	local playerData = localPlayer:WaitForChild("PlayerData")
	local speedValue = playerData:WaitForChild("Speed") :: NumberValue

	speedValue:GetPropertyChangedSignal("Value"):Connect(function()
		Refresh(speedValue)
	end)
	Refresh(speedValue)
end

return SpeedDisplayController
