--[[
	HideHUDController

	Tab (or the topbarplus "hideHud" icon) toggles StarterGui.HUD.Enabled, so the
	whole HUD ScreenGui - icons, stats, boosts, events - goes away in one flip.
	The icon's selected state reads as "HUD hidden", and ToggleHUD keeps the two
	in step whichever side started the toggle.
]]

--//Services
local ReplicatedStorage = game.ReplicatedStorage
local Players = game:GetService("Players")

--//CONSTS
local NOT_SELECTED_ICON = "rbxassetid://99496547504894"
local SELECTED_ICON = "rbxassetid://99496547504894"

--//Pacakges
local TopBarPlusIcon: any = require(ReplicatedStorage.Shared.Packages.topbarplus)
local localPlayer = Players.LocalPlayer
local isHidden = false
local hud: ScreenGui? = nil
local hideIcon: any = nil
local HideHUDController = {}

-- Pass nothing to flip, or true/false to set it outright. The icon connects its
-- own isSelected here, so a Tab press arrives as ToggleHUD(true/false).
function HideHUDController.ToggleHUD(hide: boolean?)
	if not hud then
		return -- Start hasn't resolved the ScreenGui yet
	end

	local shouldHide = if hide == nil then not isHidden else hide
	if shouldHide == isHidden then
		return
	end

	isHidden = shouldHide
	hud.Enabled = not isHidden

	-- Only matters when something other than the icon called this: setState
	-- early-outs when the icon already matches, so the toggled connection in
	-- Start can't loop back into here.
	if hideIcon then
		if isHidden then
			hideIcon:select()
		else
			hideIcon:deselect()
		end
	end
end

function HideHUDController.IsHidden(): boolean
	return isHidden
end

function HideHUDController.Start(Controllers)
	hud = localPlayer:WaitForChild("PlayerGui"):WaitForChild("HUD") :: ScreenGui
	isHidden = not (hud :: ScreenGui).Enabled

	hideIcon = TopBarPlusIcon.new()
		:setName("hideHud")
		:setCaption("hideHud")
		:bindToggleKey(Enum.KeyCode.Tab)
		:autoDeselect(false)
		:setRight() -- the other three icons stay left-aligned (topbarplus' default)
		:setOrder(0)
		:setImage(SELECTED_ICON, "Selected")
		:setImage(NOT_SELECTED_ICON, "Deselected")
		:setImageScale(.8)

	if isHidden then
		hideIcon:select()
	end

	hideIcon.toggled:Connect(HideHUDController.ToggleHUD)
end

return HideHUDController
