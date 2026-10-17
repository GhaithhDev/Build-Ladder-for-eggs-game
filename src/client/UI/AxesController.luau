--[[
	AxesController

	Drives Main.Frames.AxesFrame, the Axe Shop: one card per AxesConfig.Items
	entry, cloned from the frame's authored Template. Each card is in one of
	three states: not owned (Cash + Robux buy buttons), owned but not in hand
	(Equip button), or in hand (EquippedLabel). Equipping simply replaces the
	axe being held - there's no unequip. Buying equips server-side, so a card
	goes straight from the buy buttons to EquippedLabel on the refresh that
	follows a purchase. A port of TrailsAndAurasController onto the Axes remotes.

	The frame is hand-authored in Studio. What this reads from it:
	  ScrollingFrame                      the card list (UIListLayout, LayoutOrder)
	  ScrollingFrame.UIListLayout.Template   the card template - parented under
	                                      the layout on purpose so it never renders;
	                                      clones go under the ScrollingFrame
	    AxeImage.Image, Title, Damage, Rate, Rarity (+ a rarity UIGradient)
	    Equip, EquippedLabel, PurchaseButtons.Cash, PurchaseButtons.Robux
	The buttons are the raised button component (label in Main.TextLabel). Equip
	and Cash carry both looks - ReadyColor/NotReadyColor on Main plus a matching
	ReadyShade/NotReadyShade - and Cash flips between them for can-afford vs
	can't-afford.

	Name, price, damage, cooldown, rarity and image all come from AxesConfig, so
	a card can't disagree with what the server charges or grants. The Rarity
	label's gradient is swapped for the matching Assets.Gradients one the way the
	Satchel hotbar colours tool names.

	Opening/closing is PopupController's: the frame carries a CloseButton
	ObjectValue (Header.X) so it's registered at Init, and it opens by proximity
	through Workspace.Functional.OpenFrames.AxesFrame, like Aura/Trail. Status is
	refreshed whenever the frame becomes visible.
]]

--//Services
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AxesConfig = require(ReplicatedStorage.Shared.Configs.AxesConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)

--//Packages
local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local UIRef = require(script.Parent.UIRef)

local LocalPlayer = Players.LocalPlayer
-- Resolved on first use, not at module scope: init.client.luau requires every
-- controller synchronously, so a wait out here stalls every controller queued
-- behind this one until the asset replicates.
local rarityGradients: Instance? = nil
local function RarityGradients(): Instance
	if not rarityGradients then
		rarityGradients = InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets", "Gradients" }, "Axes")
	end
	return rarityGradients :: Instance
end

local AxesController = {}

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

-- Swaps the label's rarity gradient for the given rarity's - same as the Satchel
-- hotbar's SetToolNameGradient. Clears first so the Template's authored
-- "Common" gradient never stacks under the real one.
local function setRarityGradient(label: TextLabel, rarity: string)
	for _, child in label:GetChildren() do
		if child:IsA("UIGradient") then
			child:Destroy()
		end
	end
	local gradient = RarityGradients():FindFirstChild(rarity)
	if gradient then
		gradient:Clone().Parent = label
	else
		warn(`AxesController: no gradient named "{rarity}" under Shared.Assets.Gradients`)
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

local function tryShowLivePrice(button: TextButton, productId: number)
	local label = buttonLabel(button)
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

function AxesController.Start()
	local frame = UIRef.Await({ "Main", "Frames", "AxesFrame" })
	local list = frame:WaitForChild("ScrollingFrame") :: ScrollingFrame
	local template = list:WaitForChild("UIListLayout"):WaitForChild("Template") :: Frame

	local lastStatus = nil
	local refreshStatus -- forward-declared: button handlers below close over this
	local cards: { [string]: Frame } = {}
	local cardsByProductId: { [number]: Frame } = {}

	-- Exactly one of the three shows: EquippedLabel (in hand), the Equip button
	-- (owned, not in hand) or the two purchase buttons (not owned).
	local function applyCardState(card: Frame, axeId: string, owned: boolean, equipped: boolean)
		local item = AxesConfig.Items[axeId]
		local purchaseButtons = card:FindFirstChild("PurchaseButtons")
		local cashButton = purchaseButtons and purchaseButtons:FindFirstChild("Cash")
		local robuxButton = purchaseButtons and purchaseButtons:FindFirstChild("Robux")
		local equipButton = card:FindFirstChild("Equip")
		local equippedLabel = card:FindFirstChild("EquippedLabel")

		if cashButton then
			cashButton.Visible = not owned
			setButtonReady(cashButton, canAfford(item.CashCost))
		end
		if robuxButton then
			robuxButton.Visible = not owned
		end
		if equipButton then
			equipButton.Visible = owned and not equipped
		end
		if equippedLabel then
			equippedLabel.Visible = equipped
		end
	end

	local function buildCard(axeId: string, order: number): Frame
		local item = AxesConfig.Items[axeId]

		local card = template:Clone()
		card.Name = axeId
		card.LayoutOrder = order
		card.Visible = true

		local title = card:FindFirstChild("Title")
		if title and title:IsA("TextLabel") then
			title.Text = item.Name
		end
		local imageFrame = card:FindFirstChild("AxeImage")
		local image = imageFrame and imageFrame:FindFirstChild("Image")
		if image and image:IsA("ImageLabel") then
			image.Image = item.Image
		end
		local damage = card:FindFirstChild("Damage")
		if damage and damage:IsA("TextLabel") then
			damage.Text = `Damage: {item.Damage}`
		end
		local rate = card:FindFirstChild("Rate")
		if rate and rate:IsA("TextLabel") then
			rate.Text = `Reload: {item.Cooldown}s`
		end
		local rarity = card:FindFirstChild("Rarity")
		if rarity and rarity:IsA("TextLabel") then
			rarity.Text = item.Rarity
			setRarityGradient(rarity, item.Rarity)
		end

		local purchaseButtons = card:FindFirstChild("PurchaseButtons")

		local cashButton = purchaseButtons and purchaseButtons:FindFirstChild("Cash")
		if cashButton and cashButton:IsA("GuiButton") then
			setButtonText(cashButton, `${NumberFormat.Format(item.CashCost)}`)
			cashButton.Activated:Connect(function()
				Net:Invoke(RemoteConfig.Axes.BuyWithCash.Name, axeId)
				refreshStatus()
			end)
		end

		-- Always wired, even while the product id is still a 0 placeholder: the
		-- button stays alongside Cash so both ways to buy are on show, and the
		-- server answers a placeholder with its "not purchasable with Robux yet"
		-- toast. The live price only replaces the authored label once there's a
		-- real product to ask about.
		local robuxButton = purchaseButtons and purchaseButtons:FindFirstChild("Robux")
		if robuxButton and robuxButton:IsA("TextButton") then
			local passes = MonetizationConfig.GamePasses.Axes
			local productId = passes and passes[axeId]
			if productId and productId ~= 0 then
				tryShowLivePrice(robuxButton, productId)
				cardsByProductId[productId] = card
			end
			robuxButton.Activated:Connect(function()
				Net:RemoteEvent(RemoteConfig.Axes.RequestRobuxPurchase.Name):FireServer(axeId)
			end)
		end

		-- Only shown while the axe is owned but not in hand, so a press is always
		-- a real switch - the server puts the old axe away itself.
		local equipButton = card:FindFirstChild("Equip")
		if equipButton and equipButton:IsA("GuiButton") then
			equipButton.Activated:Connect(function()
				Net:Invoke(RemoteConfig.Axes.Equip.Name, axeId)
				refreshStatus()
			end)
		end

		card.Parent = list
		return card
	end

	for order, axeId in AxesConfig.SortedIds() do
		cards[axeId] = buildCard(axeId, order)
	end

	local function applyStatus()
		if not lastStatus then
			return
		end
		local owned = lastStatus.Owned or {}
		for axeId, card in cards do
			local isOwned = owned[axeId] == true
			applyCardState(card, axeId, isOwned, isOwned and axeId == lastStatus.Equipped)
		end
	end

	refreshStatus = function()
		lastStatus = Net:Invoke(RemoteConfig.Axes.GetStatus.Name)
		applyStatus()
	end

	-- Robux purchases resolve async through Roblox's own purchase-finished
	-- signal - refresh so the card flips to Owned without reopening the shop.
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, isPurchased)
		if not isPurchased or userId ~= LocalPlayer.UserId then
			return
		end
		if cardsByProductId[productId] then
			refreshStatus()
		end
	end)

	-- Cash changing only moves the can-afford colour, which needs no server
	-- round trip - re-apply the cached status.
	LocalPlayer:GetAttributeChangedSignal("CashMantissa"):Connect(applyStatus)
	LocalPlayer:GetAttributeChangedSignal("CashExponent"):Connect(applyStatus)

	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if frame.Visible then
			refreshStatus()
		end
	end)

	refreshStatus()
end

return AxesController
