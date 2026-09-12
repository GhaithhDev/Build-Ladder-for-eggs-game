--//Services
local Players = game:GetService("Players")

--//Cache
local localPlayer = Players.LocalPlayer
local settingsFrame

--//Controllers
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local HidePetsController = require(script.Parent.Parent.Animals.HidePetsController)

--//Classes
local SettingSlider = require(script.Parent.SettingSlider)
local ToggleButton = require(script.Parent.ToggleButton)

--//Configs
local DEFAULT_SFX_VOLUME = 1

local SettingsController = {}


function SettingsController.Start(controllers)
	settingsFrame = localPlayer:WaitForChild("PlayerGui"):WaitForChild("Main")
		:WaitForChild("Frames")
		:WaitForChild("Settings")

	SoundController.SetVolume(DEFAULT_SFX_VOLUME)

	SettingSlider.new(
		settingsFrame:WaitForChild("Content"):WaitForChild("SFX"),
		0,
		2,
		DEFAULT_SFX_VOLUME,
		function(progress)
			SoundController.SetVolume(progress)
		end,
		true
	)

	ToggleButton.new(
		settingsFrame.Content:WaitForChild("HiderPlayerPets"):WaitForChild("ToggleFrame"):WaitForChild("Toggle"),
		function(enabled)
			HidePetsController.SetHideOwnPets(enabled)
		end,
		false
	)

	ToggleButton.new(
		settingsFrame.Content:WaitForChild("HideOthersPets"):WaitForChild("ToggleFrame"):WaitForChild("Toggle"),
		function(enabled)
			HidePetsController.SetHideOthersPets(enabled)
		end,
		false
	)
end

return SettingsController
