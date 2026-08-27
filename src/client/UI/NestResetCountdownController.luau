--[[
	NestResetCountdownController

	Bottom-right mockup HUD for the recurring nest-reset "night" event (see
	NestResetService). Built entirely at runtime - no Studio-authored frame
	exists for this yet, matching the placeholder/mockup framing of the
	feature itself. Reads NestResetState (ReplicatedStorage.NestResetState),
	the same "server-created Configuration + attributes, client polls" shape
	ReplicatedTween uses for ReplicatedTweens.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local localPlayer = Players.LocalPlayer

local REFRESH_INTERVAL = 1

local NestResetCountdownController = {}

local function BuildUI(): TextLabel
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "NestResetCountdown"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true

	local label = Instance.new("TextLabel")
	label.Name = "Countdown"
	label.AnchorPoint = Vector2.new(1, 1)
	label.Position = UDim2.new(1, -20, 1, -20)
	label.Size = UDim2.fromOffset(220, 32)
	label.BackgroundColor3 = Color3.new(0, 0, 0)
	label.BackgroundTransparency = 0.4
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = ""
	label.Parent = screenGui

	screenGui.Parent = localPlayer:WaitForChild("PlayerGui")
	return label
end

function NestResetCountdownController.Start()
	local label = BuildUI()
	local resetState = ReplicatedStorage:WaitForChild("NestResetState")

	task.spawn(function()
		while true do
			local now = Workspace:GetServerTimeNow()
			local eventEndsAt = resetState:GetAttribute("EventEndsAt") or 0

			if eventEndsAt > now then
				label.Text = `Morning in {math.ceil(eventEndsAt - now)}s`
			else
				local nextResetAt = resetState:GetAttribute("NextResetAt") or now
				label.Text = `Night in {math.ceil(nextResetAt - now)}s`
			end

			task.wait(REFRESH_INTERVAL)
		end
	end)
end

return NestResetCountdownController
