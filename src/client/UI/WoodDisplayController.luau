--[[
	WoodDisplayController

	Writes "wood / capacity" into Main.Stats.Wood. The stat is drawn as two
	stacked TextLabels - TextBackground (the dark back layer) and its Amount
	child (the light front layer) - so both get the exact same string, or the
	layers drift apart.

	The wood shown is PlayerData.Wood minus the "+1" frames still flying in
	(UIEffects/WoodCollect), so a grant ticks up one per landing instead of
	jumping. It refreshes off WoodCollect.Changed rather than the raw NumberValue
	because WoodCollect fires that only after its in-flight count is up to date;
	listening to Wood directly could run first and flash the full total. A spend
	still shows instantly (Wood drops, in-flight is untouched, clamped at 0).
]]

--//Services
local Players = game:GetService("Players")

--//Controllers
local WoodCollect = require(script.Parent.Parent.UIEffects.WoodCollect)

local localPlayer = Players.LocalPlayer

local WoodDisplayController = {}

local backgroundLabel: TextLabel
local amountLabel: TextLabel

local function Refresh(woodValue: NumberValue, capacityValue: NumberValue)
	local shown = math.max(math.floor(woodValue.Value) - WoodCollect.InFlight(), 0)
	local text = `{shown} / {math.floor(capacityValue.Value)}`
	backgroundLabel.Text = text
	amountLabel.Text = text
end

function WoodDisplayController.Start()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local woodFrame = playerGui:WaitForChild("Main"):WaitForChild("Stats"):WaitForChild("Wood")
	backgroundLabel = woodFrame:WaitForChild("TextBackground") :: TextLabel
	amountLabel = backgroundLabel:WaitForChild("Amount") :: TextLabel

	local playerData = localPlayer:WaitForChild("PlayerData")
	local woodValue = playerData:WaitForChild("Wood") :: NumberValue
	local capacityValue = playerData:WaitForChild("WoodCapacity") :: NumberValue

	local function OnChanged()
		Refresh(woodValue, capacityValue)
	end
	WoodCollect.Changed:Connect(OnChanged)
	capacityValue:GetPropertyChangedSignal("Value"):Connect(OnChanged)
	OnChanged()
end

return WoodDisplayController
