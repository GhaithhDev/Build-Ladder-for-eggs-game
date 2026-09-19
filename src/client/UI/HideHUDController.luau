--//Services
local ReplicatedStorage = game.ReplicatedStorage
local Players = game:GetService("Players")

--//CONSTS
local NOT_SELECTED_ICON = "rbxassetid://119590912997690"
local SELECTED_ICON = "rbxassetid://119590912997690"

--//Pacakges
local TopBarPlusIcon: any = require(ReplicatedStorage.Shared.Packages.topbarplus)
local localPlayer = Players.LocalPlayer
local isHidden 
local HideHUDController = {}

function HideHUDController.ToggleHUD(hide: boolean?)
	local shouldHide = hide or not isHidden

end

function HideHUDController.Start(Controllers)
   

	local hideIcon: any = TopBarPlusIcon.new()
		:setName("hideHud")
		:setCaption("hideHud")
		:bindToggleKey(Enum.KeyCode.Tab)
		:autoDeselect(false)
		:setOrder(0)
        :setImage(SELECTED_ICON, "Selected")
	    :setImage(NOT_SELECTED_ICON, "Deselected")
        :setImageScale(.8)
        
    hideIcon.toggled:Connect(HideHUDController.ToggleHUD)
end

return HideHUDController
