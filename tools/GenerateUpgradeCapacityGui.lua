--[[
	One-time generator for the placeholder "+1 Capacity" HUD button.

	HOW TO USE
	1. In Roblox Studio, make sure you're in EDIT mode (not Play mode) — instances created
	   here only stick around permanently if built in Edit mode and then saved.
	2. Open the Command Bar (View tab > Command Bar).
	3. Paste this entire script in and press Enter.
	4. Save the place (Ctrl+S / Publish). The GUI now exists as a real, editable instance:
	     StarterGui.Main.UpgradeCapacityButton
	5. Re-running this script is safe — it replaces whatever it created last time. Any hand
	   styling you've done ON TOP of this instance will be lost on a re-run — treat it as a
	   starting point, not something to re-run casually once designers have styled it.

	It sits just right of StarterGui.Main.Stats.Wood (the "wood / capacity" readout, which
	WoodDisplayController drives). See src/client/UI/UpgradeCapacityController.luau for the
	code that reads this button (labels it with the next upgrade's cost and fires
	RemoteConfig.Wood.RequestCapacityUpgrade on click) - it only needs a TextButton at
	that path, so restyle or move this freely.
]]

local StarterGui = game:GetService("StarterGui")

local Main = StarterGui:FindFirstChild("Main")
if not Main then
	error("GenerateUpgradeCapacityGui: StarterGui.Main not found - this button lives inside the existing HUD ScreenGui.")
end

local existing = Main:FindFirstChild("UpgradeCapacityButton")
if existing then
	existing:Destroy()
end

--============================================================
-- UpgradeCapacityButton
--============================================================

-- Stats.Wood is at x 0.014..0.166, y 0.714..0.857 (scale); this lines up with its
-- vertical centre and starts just past its right edge.
local UpgradeCapacityButton = Instance.new("TextButton")
UpgradeCapacityButton.Name = "UpgradeCapacityButton"
UpgradeCapacityButton.AnchorPoint = Vector2.new(0, 0.5)
UpgradeCapacityButton.Position = UDim2.fromScale(0.175, 0.786)
UpgradeCapacityButton.Size = UDim2.fromScale(0.11, 0.05)
UpgradeCapacityButton.BackgroundColor3 = Color3.fromRGB(70, 170, 90)
UpgradeCapacityButton.BorderSizePixel = 0
UpgradeCapacityButton.AutoButtonColor = true
UpgradeCapacityButton.FontFace = Font.new("rbxasset://fonts/families/DenkOne.json", Enum.FontWeight.Regular, Enum.FontStyle.Normal)
UpgradeCapacityButton.TextColor3 = Color3.new(1, 1, 1)
UpgradeCapacityButton.TextScaled = true
UpgradeCapacityButton.Text = "+1 Capacity"
UpgradeCapacityButton.Parent = Main

local Corner = Instance.new("UICorner")
Corner.Name = "Corner"
Corner.CornerRadius = UDim.new(0, 8)
Corner.Parent = UpgradeCapacityButton

local Stroke = Instance.new("UIStroke")
Stroke.Name = "Stroke"
Stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
Stroke.Color = Color3.fromRGB(30, 80, 40)
Stroke.Thickness = 2
Stroke.Parent = UpgradeCapacityButton

local Padding = Instance.new("UIPadding")
Padding.PaddingLeft = UDim.new(0, 8)
Padding.PaddingRight = UDim.new(0, 8)
Padding.PaddingTop = UDim.new(0, 4)
Padding.PaddingBottom = UDim.new(0, 4)
Padding.Parent = UpgradeCapacityButton

print("GenerateUpgradeCapacityGui: done. StarterGui.Main.UpgradeCapacityButton is ready. Save the place to keep it.")
