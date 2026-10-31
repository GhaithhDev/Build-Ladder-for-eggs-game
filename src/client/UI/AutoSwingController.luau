--[[
	AutoSwingController

	The Auto Swing toggle (HUD.AutoSwing, the raised ON/OFF button built in
	Studio). With it on, AxeController keeps swinging at whatever tree is in
	reach instead of waiting for clicks - see its SetAutoSwing, which is the only
	thing this controller drives in the gameplay layer.

	State lives in PlayerData.AutoSwing (profile template, on by default), so the
	server is the only writer: a press fires SetAutoSwing and the icon repaints
	when the value comes back, rather than flipping optimistically and lying if
	the write never lands. One round trip of latency buys one source of truth.

	The button hides while the player is on their treadmill - HUD.MiniGames
	takes its spot there (MiniGamesController). The keybind works either way,
	so the saved choice can still be flipped.

	Nothing here yields. The HUD ScreenGui routinely replicates seconds after
	Main, and auto swinging shouldn't wait on an icon to start working - so the
	data subscription and the keybind are live immediately and the icon wires
	itself up whenever it arrives.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TreadmillConfig = require(ReplicatedStorage.Shared.Configs.TreadmillConfig)
local TreesConfig = require(ReplicatedStorage.Shared.Configs.TreesConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Controllers
local AxeController = require(script.Parent.Parent.Trees.AxeController)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.UIRef)

local ON_TEXT = "Auto Swing : ON"
local OFF_TEXT = "Auto Swing : OFF"

--//Cache
local enabled = false
local ready = false -- PlayerData.AutoSwing has landed at least once
local onTreadmill = false
local button: GuiButton? = nil

local AutoSwingController = {}

-- The raised button carries both looks - a ReadyColor / NotReadyColor gradient
-- on Main and a matching shade under it - and exactly one of each is on: green
-- ON is its Ready look, red OFF its NotReady one. No-ops until the button has
-- replicated; the OnReady below repaints it once it has.
local function ApplyVisuals()
	if not button then
		return
	end
	local main = (button :: any).Main
	main.ReadyColor.Enabled = enabled
	main.NotReadyColor.Enabled = not enabled
	button.ReadyShade.Visible = enabled
	button.NotReadyShade.Visible = not enabled
	main.TextLabel.Text = if enabled then ON_TEXT else OFF_TEXT
end

local function UpdateVisibility()
	if button then
		button.Visible = not onTreadmill
	end
end

-- Flip-or-set, so the icon and the keybind share one path.
function AutoSwingController.Toggle(value: boolean?)
	if not ready then
		return -- no real value yet; a write now would just be a guess
	end
	local target = if value == nil then not enabled else value
	if target == enabled then
		return
	end
	SoundController.PlayLocalSound(SoundService.SFX.Click)
	Net:RemoteEvent(RemoteConfig.Trees.SetAutoSwing.Name):FireServer(target)
end

function AutoSwingController.Start()
	PlayerDataClient.Observe("AutoSwing", function(value)
		ready = true
		enabled = value == true
		AxeController.SetAutoSwing(enabled)
		ApplyVisuals()
	end)

	PlayerDataClient.Observe(TreadmillConfig.X2Boost.ON_TREADMILL_VALUE, function(value)
		onTreadmill = value == true
		UpdateVisibility()
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or input.KeyCode ~= TreesConfig.Axe.AutoSwingKey then
			return
		end
		AutoSwingController.Toggle()
	end)

	UIRef.OnReady({ "HUD", "AutoSwing" }, function(found)
		local toggle = found :: GuiButton
		toggle:WaitForChild("Main"):WaitForChild("TextLabel")
		toggle:WaitForChild("ReadyShade")
		toggle:WaitForChild("NotReadyShade")
		local shortcut = toggle:WaitForChild("FreePos"):WaitForChild("Shortcut") :: GuiObject
		button = toggle

		toggle.Activated:Connect(function()
			AutoSwingController.Toggle()
		end)

		-- The "[R]" hint only means something with a keyboard; follows device switches live.
		local function UpdateShortcut()
			shortcut.Visible = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
		end
		UpdateShortcut()
		UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(UpdateShortcut)

		-- Catch up with whatever already replicated before the icon got here.
		UpdateVisibility()
		ApplyVisuals()
	end)
end

return AutoSwingController
