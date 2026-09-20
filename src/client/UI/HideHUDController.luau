--[[
	HideHUDController

	Tab (or the topbarplus "hideHud" icon) toggles StarterGui.HUD.Enabled, so the
	whole HUD ScreenGui - icons, stats, boosts, events - goes away in one flip.
	The icon's selected state reads as "HUD hidden", and ToggleHUD keeps the two
	in step whichever side started the toggle.

	SetForcedHidden(true) is for things that need the HUD out of the way whatever
	the player wants (the tutorial): it hides the HUD and locks the icon so Tab and
	clicks can't bring it back. SetForcedHidden(false) unlocks and shows it again.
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
local isForced = false
local hud: ScreenGui? = nil
local hideIcon: any = nil
local HideHUDController = {}

-- Resolved on first use rather than only in Start: controllers Start in whatever
-- order task.spawn lands them, and the tutorial may force-hide before we're up.
local function GetHud(): ScreenGui
	if not hud then
		hud = localPlayer:WaitForChild("PlayerGui"):WaitForChild("HUD") :: ScreenGui
	end
	return hud :: ScreenGui
end

-- Pass nothing to flip, or true/false to set it outright. The icon connects its
-- own isSelected here, so a Tab press arrives as ToggleHUD(true/false).
function HideHUDController.ToggleHUD(hide: boolean?)
	local shouldHide = if hide == nil then not isHidden else hide
	if isForced and not shouldHide then
		return -- held hidden; only SetForcedHidden(false) lets it back
	end
	if shouldHide == isHidden then
		return
	end

	isHidden = shouldHide
	GetHud().Enabled = not isHidden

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

function HideHUDController.SetForcedHidden(forced: boolean)
	if forced == isForced then
		return
	end
	isForced = forced

	-- lock() drops the icon's click and Tab handling but leaves select/deselect
	-- alone, so ToggleHUD can still keep it in step.
	if hideIcon then
		if forced then
			hideIcon:lock()
		else
			hideIcon:unlock()
		end
	end

	HideHUDController.ToggleHUD(forced)
end

function HideHUDController.IsHidden(): boolean
	return isHidden
end

function HideHUDController.Start(Controllers)
	isHidden = not GetHud().Enabled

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

	-- Catch up with anything that ran before Start (see GetHud).
	if isHidden then
		hideIcon:select()
	end
	if isForced then
		hideIcon:lock()
	end

	hideIcon.toggled:Connect(HideHUDController.ToggleHUD)
end

return HideHUDController
