--[[
	WoodAnchorController

	Keeps HUD.Stats.Wood centered just above the Satchel hotbar, or above the
	inventory panel while that is open. The hotbar is built at runtime and its
	slots scale with the viewport (SatchelInit's applyIconMetrics), so an authored
	spot for the counter either collides with it or floats off it; this moves the
	counter whenever the hotbar, the panel, the HUD or the counter itself changes
	size or place.

	HUD and BackpackGui don't share an origin (HUD honours the device safe area,
	BackpackGui doesn't), so the math is done in absolute pixels and converted
	into HUD scale at the end. Pure scale also keeps HUDSlideController's
	off-screen positions right, and the write goes through it so a slide that is
	under way lands on the new spot instead of the old one.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local WoodAnchorConfig = require(ReplicatedStorage.Shared.Configs.UIEffects.WoodAnchor)

--//Controllers
local HUDSlideController = require(script.Parent.HUDSlideController)
local UIRef = require(script.Parent.UIRef)

local WoodAnchorController = {}

local hud: ScreenGui
local wood: GuiObject
local hotbar: GuiObject
local inventory: GuiObject

local function Reposition()
	-- A disabled HUD has no layout to read (see HUDSlideController's measure); it
	-- is picked up again when Enabled comes back.
	local hudSize = hud.AbsoluteSize
	if not hud.Enabled or hudSize.X <= 0 or hudSize.Y <= 0 then
		return
	end

	local target = inventory.Visible and inventory or hotbar
	local bottomY = target.AbsolutePosition.Y - WoodAnchorConfig.GapScale * hudSize.Y
	local centerX = target.AbsolutePosition.X + target.AbsoluteSize.X / 2

	-- WoodCollect pops a UIScale on the counter; divide it back out so a landing
	-- doesn't nudge the resting spot.
	local uiScale = wood:FindFirstChildOfClass("UIScale")
	local size = wood.AbsoluteSize / (uiScale and uiScale.Scale or 1)
	local anchor = wood.AnchorPoint
	local anchorX = centerX + (anchor.X - 0.5) * size.X
	local anchorY = bottomY - (1 - anchor.Y) * size.Y

	local hudOrigin = hud.AbsolutePosition
	HUDSlideController.SetRestingPosition(
		wood,
		UDim2.fromScale((anchorX - hudOrigin.X) / hudSize.X, (anchorY - hudOrigin.Y) / hudSize.Y)
	)
end

-- Several of the watched properties change together (a resize moves the hotbar,
-- the panel and the HUD in one frame), so they collapse into one reposition at
-- the end of the resumption cycle.
local queued = false
local function QueueReposition()
	if queued then
		return
	end
	queued = true
	task.defer(function()
		queued = false
		Reposition()
	end)
end

local function Watch(instance: Instance, properties: { string })
	for _, property in properties do
		instance:GetPropertyChangedSignal(property):Connect(QueueReposition)
	end
end

function WoodAnchorController.Start()
	hud = UIRef.HUD()
	wood = UIRef.Await({ "HUD", "Stats", "Wood" }) :: GuiObject
	hotbar = UIRef.Await({ "BackpackGui", "Backpack", "Hotbar" }) :: GuiObject
	inventory = UIRef.Await({ "BackpackGui", "Backpack", "Inventory" }) :: GuiObject

	-- Returns once Satchel has laid the hotbar out; before that the Hotbar frame
	-- still has its authored full-screen placeholder size. Already required (and
	-- cached) by InventoryController.
	require(ReplicatedStorage.Shared.Packages.Satchel.SatchelInit)

	Watch(hotbar, { "AbsolutePosition", "AbsoluteSize" })
	Watch(inventory, { "Visible", "AbsolutePosition", "AbsoluteSize" })
	Watch(hud, { "Enabled", "AbsolutePosition", "AbsoluteSize" })
	Watch(wood, { "AbsoluteSize" })
	Reposition()
end

return WoodAnchorController
