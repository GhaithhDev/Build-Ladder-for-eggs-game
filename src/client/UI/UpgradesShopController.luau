--[[
	UpgradesShopController

	Drives Main.Frames.UpgradesShop, the two capacity upgrades sold at the Hub's
	UpgradeShop:
	  UpgradeStorage  PlayerData.WoodCapacity, +1 / +10 for Cash, +10 for Robux
	  UpgradeCarry    PlayerData.EggCarryCapacity, +1 for Cash, +1 for Robux

	Prices come from WoodCapacityConfig / EggCarryConfig - the same modules the
	server charges from - so a label can't disagree with what gets taken. At max
	the Cash buttons read "MAX" in the red state and the Robux button hides.

	The frame is hand-authored in Studio. What this reads from it, per panel:
	  Title, ImageLabel                  untouched
	  Capacity                           the current capacity
	  PurchaseButtons."+1Cash"           the raised two-look (Ready/NotReady) button
	  PurchaseButtons."+10Cash"          (UpgradeStorage only)
	  PurchaseButtons.Robux              the raised Robux button (single look)
	Two things about this frame specifically: the button names contain "+", so
	they're only reachable by FindFirstChild; and PurchaseButtons is a Folder
	here, not a Frame as in AxesFrame. Every button's price is Main.TextLabel;
	the static +1/+10 badge ("Amount") sits in its FreePos and is never touched.
	The Robux buttons have one look only, so the colour states below are for
	the Cash buttons.

	Opening/closing is PopupController's: the frame carries a CloseButton
	ObjectValue (Header.X) so it's registered at Init, and it opens by proximity
	through Workspace.Functional.OpenFrames.UpgradesShop, like AxesFrame. This
	controller never touches either.
]]

--//Services
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local EggCarryConfig = require(ReplicatedStorage.Shared.Configs.EggCarryConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local WoodCapacityConfig = require(ReplicatedStorage.Shared.Configs.WoodCapacityConfig)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local UIRef = require(script.Parent.UIRef)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)

local LocalPlayer = Players.LocalPlayer

local UpgradesShopController = {}

-- The raised button carries both looks - a ReadyColor / NotReadyColor gradient
-- on Main and a matching shade under it - and exactly one of each is on. Green
-- (can afford) is its Ready look, red its NotReady one.
local function setButtonReady(button: GuiButton, ready: boolean)
	local main = button:FindFirstChild("Main")
	local readyColor = main and main:FindFirstChild("ReadyColor")
	local notReadyColor = main and main:FindFirstChild("NotReadyColor")
	local readyShade = button:FindFirstChild("ReadyShade")
	local notReadyShade = button:FindFirstChild("NotReadyShade")
	if readyColor and readyColor:IsA("UIGradient") and notReadyColor and notReadyColor:IsA("UIGradient") then
		readyColor.Enabled = ready
		notReadyColor.Enabled = not ready
	end
	if readyShade and readyShade:IsA("GuiObject") and notReadyShade and notReadyShade:IsA("GuiObject") then
		readyShade.Visible = ready
		notReadyShade.Visible = not ready
	end
end

-- The raised buttons keep their label in Main as "TextLabel".
local function buttonLabel(button: GuiButton): TextLabel?
	local main = button:FindFirstChild("Main")
	local label = main and main:FindFirstChild("TextLabel")
	return if label and label:IsA("TextLabel") then label else nil
end

local function setButtonText(button: GuiButton, text: string)
	local label = buttonLabel(button)
	if label then
		label.Text = text
	end
end

-- Cash reaches the client as the CashMantissa/CashExponent attributes
-- CashDisplayController reads; compared as a BigNumber the way the server's
-- CurrencyService.TrySpend does.
local function canAfford(cashCost: number): boolean
	local cash = {
		mantissa = LocalPlayer:GetAttribute("CashMantissa") or 0,
		exponent = LocalPlayer:GetAttribute("CashExponent") or 0,
	}
	return BigNumber.IsGreaterOrEqual(cash, BigNumber.New(cashCost))
end

-- Takes the label rather than the button, same as ShopController's copy.
local function tryShowLivePrice(label: TextLabel?, productId: number)
	if not label then
		return
	end

	task.spawn(function()
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(productId, Enum.InfoType.Product)
		end)
		if ok and info and info.PriceInRobux then
			label.Text = tostring(info.PriceInRobux)
		end
		-- On failure, leave the authored placeholder text alone.
	end)
end

type Panel = {
	-- The Main.Frames.UpgradesShop child this drives.
	FrameName: string,
	-- PlayerData key holding the current capacity.
	DataKey: string,
	-- Cash cost of buying `count` more from `capacity`, and how many that
	-- actually buys (fewer near the cap).
	CostFor: (capacity: number, count: number) -> (number, number),
	-- Which "+<n>Cash" buttons this panel authored, by the n they buy.
	CashCounts: { number },
	-- The dev product behind the Robux button, and how much it grants.
	ProductId: number,
	-- Remotes: Cash takes the count, Robux takes nothing.
	CashRemote: string,
	RobuxRemote: string,
}

local PANELS: { Panel } = {
	{
		FrameName = "UpgradeStorage",
		DataKey = "WoodCapacity",
		CostFor = WoodCapacityConfig.UpgradeCostFor,
		CashCounts = { 1, 10 },
		ProductId = MonetizationConfig.DevProducts.WoodCapacity10,
		CashRemote = RemoteConfig.Wood.RequestCapacityUpgrade.Name,
		RobuxRemote = RemoteConfig.Wood.RequestCapacityRobux.Name,
	},
	{
		FrameName = "UpgradeCarry",
		DataKey = "EggCarryCapacity",
		-- EggCarryConfig prices one step at a time; wrapped to the same shape
		-- so both panels refresh through one code path.
		CostFor = function(capacity: number, count: number): (number, number)
			local total, granted = 0, 0
			local at = capacity
			for _ = 1, count do
				local cost = EggCarryConfig.UpgradeCost(at)
				if not cost then
					break
				end
				total += cost
				granted += EggCarryConfig.CapacityPerUpgrade
				at += EggCarryConfig.CapacityPerUpgrade
			end
			return total, granted
		end,
		CashCounts = { 1 },
		ProductId = MonetizationConfig.DevProducts.EggCarry1,
		CashRemote = RemoteConfig.Eggs.RequestCarryUpgrade.Name,
		RobuxRemote = RemoteConfig.Eggs.RequestCarryRobux.Name,
	},
}

function UpgradesShopController.Start()
	local frame = UIRef.Await({ "Main", "Frames", "UpgradesShop" })
	local playerData = PlayerDataClient.AwaitFolder()

	local refreshers: { () -> () } = {}

	for _, panel in PANELS do
		local panelFrame = frame:WaitForChild(panel.FrameName)
		local purchaseButtons = panelFrame:WaitForChild("PurchaseButtons")
		local capacityLabel = panelFrame:FindFirstChild("Capacity")
		local capacityValue = playerData:WaitForChild(panel.DataKey) :: NumberValue

		-- [count] = the "+<count>Cash" button, for the counts this panel authored.
		local cashButtons: { [number]: GuiButton } = {}
		for _, count in panel.CashCounts do
			local button = purchaseButtons:FindFirstChild(`+{count}Cash`)
			if button and button:IsA("GuiButton") then
				cashButtons[count] = button
				button.Activated:Connect(function()
					if not button.Active then
						return -- maxed out; the label reads MAX
					end
					Net:RemoteEvent(panel.CashRemote):FireServer(count)
				end)
			else
				warn(`UpgradesShopController: {panel.FrameName} has no "+{count}Cash" button`)
			end
		end

		-- Always wired, even while the product id is still a 0 placeholder: the
		-- button stays alongside Cash so both ways to buy are on show, and the
		-- server answers a placeholder with its "not purchasable yet" toast.
		-- The live price only replaces the authored label once there's a real
		-- product to ask about.
		local robuxButton = purchaseButtons:FindFirstChild("Robux")
		if robuxButton and robuxButton:IsA("GuiButton") then
			if panel.ProductId and panel.ProductId ~= 0 then
				tryShowLivePrice(buttonLabel(robuxButton), panel.ProductId)
			end
			robuxButton.Activated:Connect(function()
				Net:RemoteEvent(panel.RobuxRemote):FireServer()
			end)
		end

		local function Refresh()
			local capacity = capacityValue.Value

			if capacityLabel and capacityLabel:IsA("TextLabel") then
				capacityLabel.Text = tostring(capacity)
			end

			for count, button in cashButtons do
				local cost, granted = panel.CostFor(capacity, count)
				if granted <= 0 then
					-- Nothing left to buy. The frame has no authored MAX state,
					-- so the price label carries it and the NotReady look marks
					-- it as unbuyable.
					setButtonText(button, "MAX")
					setButtonReady(button, false)
					button.Active = false
				else
					setButtonText(button, `${NumberFormat.Format(cost)}`)
					setButtonReady(button, canAfford(cost))
					button.Active = true
				end
			end

			if robuxButton then
				-- Hidden at max: the product would be refused server-side, so
				-- offering it would only take a click to a toast.
				local _, granted = panel.CostFor(capacity, 1)
				robuxButton.Visible = granted > 0
			end
		end

		table.insert(refreshers, Refresh)
		capacityValue:GetPropertyChangedSignal("Value"):Connect(Refresh)
	end

	local function RefreshAll()
		for _, refresh in refreshers do
			refresh()
		end
	end

	-- Cash changing only moves the can-afford colour, and the capacities have
	-- their own listeners - no server round trip anywhere in here.
	LocalPlayer:GetAttributeChangedSignal("CashMantissa"):Connect(RefreshAll)
	LocalPlayer:GetAttributeChangedSignal("CashExponent"):Connect(RefreshAll)

	-- A Robux purchase resolves async through Roblox's own purchase-finished
	-- signal. The capacity NumberValue changing covers the normal case; this
	-- catches a grant that lands while the shop is already open.
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, _productId, isPurchased)
		if isPurchased and userId == LocalPlayer.UserId then
			RefreshAll()
		end
	end)

	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if frame.Visible then
			RefreshAll()
		end
	end)

	RefreshAll()
end

return UpgradesShopController
