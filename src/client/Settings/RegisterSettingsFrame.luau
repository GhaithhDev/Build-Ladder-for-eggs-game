--//Services
local ReplicatedStorage = game.ReplicatedStorage
local Players = game:GetService("Players")

--//CONSTS
local NOT_SELECTED_ICON = "rbxassetid://119590912997690"
local SELECTED_ICON = "rbxassetid://119590912997690"

--//Pacakges
local TopBarPlusIcon: any = require(ReplicatedStorage.Shared.Packages.topbarplus)

local localPlayer = Players.LocalPlayer
local settingsFrame
local PopupController = nil
local RegisterSettingsFrame = {}

function RegisterSettingsFrame.Start(Controllers)
    settingsFrame = localPlayer:WaitForChild("PlayerGui"):WaitForChild("Main")
		:WaitForChild("Frames")
		:WaitForChild("Settings")
    local closeButton = settingsFrame:WaitForChild("Header"):WaitForChild("X")

    PopupController = Controllers.PopupController

	local settingsIcon: any = TopBarPlusIcon.new()
		:setName("Settings")
		:setCaption("Settings")
		:bindToggleKey(Enum.KeyCode.Tab)
		:autoDeselect(false)
		:setOrder(0)
        :setImage(SELECTED_ICON, "Selected")
	    :setImage(NOT_SELECTED_ICON, "Deselected")
        :setImageScale(.8)
        
    PopupController.Register(settingsFrame, closeButton, nil,true, settingsIcon.toggled)
end

return RegisterSettingsFrame
