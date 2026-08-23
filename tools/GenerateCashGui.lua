--[[
	One-time generator for the Cash HUD.

	HOW TO USE
	1. In Roblox Studio, make sure you're in EDIT mode (not Play mode) — instances created
	   here only stick around permanently if built in Edit mode and then saved.
	2. Open the Command Bar (View tab > Command Bar).
	3. Paste this entire script in and press Enter.
	4. Save the place (Ctrl+S / Publish). The GUI now exists as a real, editable instance:
	     StarterGui.Main.CashDisplay
	5. Re-running this script is safe — it replaces whatever it created last time, so you
	   can regenerate the base structure without losing anything else in StarterGui.Main.
	   Any hand styling you've done ON TOP of this instance will be lost on a re-run —
	   treat it as a starting point, not something to re-run casually once designers have
	   styled it.

	See src/client/UI/CashDisplayController.luau for the code that reads this tree
	(watches the local player's CashMantissa/CashExponent attributes and writes the
	formatted text into the Amount TextLabel below).
]]

local StarterGui = game:GetService("StarterGui")

local Main = StarterGui:FindFirstChild("Main")
if not Main then
	Main = Instance.new("ScreenGui")
	Main.Name = "Main"
	Main.ResetOnSpawn = false
	Main.IgnoreGuiInset = true
	Main.Parent = StarterGui
end

local existing = Main:FindFirstChild("CashDisplay")
if existing then
	existing:Destroy()
end

--============================================================
-- CashDisplay
--============================================================

local CashDisplay = Instance.new("Frame")
CashDisplay.Name = "CashDisplay"
CashDisplay.AnchorPoint = Vector2.new(0, 0)
CashDisplay.Position = UDim2.new(0, 16, 0, 16)
CashDisplay.Size = UDim2.fromOffset(200, 50)
CashDisplay.BackgroundColor3 = Color3.fromRGB(25, 27, 29)
CashDisplay.BackgroundTransparency = 0.3
CashDisplay.BorderSizePixel = 0
CashDisplay.Parent = Main

local Corner = Instance.new("UICorner")
Corner.Name = "Corner"
Corner.CornerRadius = UDim.new(0, 10)
Corner.Parent = CashDisplay

local Amount = Instance.new("TextLabel")
Amount.Name = "Amount"
Amount.BackgroundTransparency = 1
Amount.Size = UDim2.fromScale(1, 1)
Amount.Font = Enum.Font.Unknown
Amount.FontFace = Font.new("rbxasset://fonts/families/DenkOne.json", Enum.FontWeight.Regular, Enum.FontStyle.Normal)
Amount.TextColor3 = Color3.new(1, 1, 1)
Amount.TextStrokeColor3 = Color3.new(0, 0, 0)
Amount.TextStrokeTransparency = 0
Amount.TextScaled = true
Amount.Text = "$0"
Amount.Parent = CashDisplay

local AmountPadding = Instance.new("UIPadding")
AmountPadding.PaddingLeft = UDim.new(0, 10)
AmountPadding.PaddingRight = UDim.new(0, 10)
AmountPadding.PaddingTop = UDim.new(0, 6)
AmountPadding.PaddingBottom = UDim.new(0, 6)
AmountPadding.Parent = Amount

print("GenerateCashGui: done. StarterGui.Main.CashDisplay is ready. Save the place to keep it.")
