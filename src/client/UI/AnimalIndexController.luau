--[[
	AnimalIndexController

	Drives Main.Frames.AnimalIndex: pick a biome tab -> Content lists every
	animal that can hatch there (IndexConfig.GetAnimalsForArea), cloning a
	rarity-specific card template per animal (Content.UIListLayout.<Rarity>)
	and dimming/renaming ones never discovered (PlayerData.DiscoveredAnimals,
	fetched via the AnimalIndex.GetStatus remote since it's a table and
	Manager.SyncToClient never replicates those). Clicking a card mirrors it
	into AnimalStatAndRewards' matching rarity panel and refreshes the
	biome's completion reward.

	Opening/closing the panel itself (ToggleButton/CloseButton) is already
	fully handled by the generic PopupController - this only reacts to the
	frame becoming visible to pick up newly-hatched animals.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local IndexConfig = require(ReplicatedStorage.Shared.Configs.IndexConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

local localPlayer = Players.LocalPlayer

local RARITIES = { "Common", "UnCommon", "Rare", "Epic", "Legendary", "Mythic", "Secret", "Cosmic" }

local DISCOVERED_COLOR = Color3.new(1, 1, 1)
local UNDISCOVERED_COLOR = Color3.new(0, 0, 0)

local AnimalIndexController = {}

local animalIndexFrame: Frame
local biomesList: Frame
local content: ScrollingFrame
local rarityTemplates: { [string]: Frame } = {}
local statFrames: { [string]: Frame } = {}
local rewardFrame: Frame
local speedRewardLabel: TextLabel
local moneyRewardLabel: TextLabel
local claimButton: TextButton
local unlockedCounterLabel: TextLabel
local rewardTextLabel: TextLabel
local fillFrame: Frame

local status = { Discovered = {}, ClaimedBiomes = {} }
local contentCards: { Frame } = {}
local currentBiomeButtonName: string? = nil

local function RefreshStatus()
	local result = Net:Invoke(RemoteConfig.AnimalIndex.GetStatus.Name)
	if result then
		status = result
	end
end

local function ApplyDiscoveredLook(imageLabel: ImageLabel, nameLabel: TextLabel, animalName: string, discovered: boolean)
	imageLabel.Image = AnimalsConfig.Pets[animalName] and AnimalsConfig.Pets[animalName].Image or ""
	imageLabel.ImageColor3 = discovered and DISCOVERED_COLOR or UNDISCOVERED_COLOR
	nameLabel.Text = discovered and animalName or "???"
end

local function ShowAnimalStats(animalName: string)
	local rarity = AnimalsConfig.GetRarity(animalName)
	if not rarity then
		return
	end

	local discovered = status.Discovered[animalName] == true
	local petConfig = AnimalsConfig.Pets[animalName]

	for statRarity, frame in statFrames do
		frame.Visible = statRarity == rarity
	end

	local statFrame = statFrames[rarity]
	if not statFrame then
		return
	end

	local imageLabel = statFrame:FindFirstChild("ImageLabel") :: ImageLabel?
	local petNameLabel = statFrame:FindFirstChild("PetName") :: TextLabel?
	local rarityLabel = statFrame:FindFirstChild("Rarity") :: TextLabel?
	local amountLabel = statFrame:FindFirstChild("AmountPerSec") :: TextLabel?

	if imageLabel and petNameLabel then
		ApplyDiscoveredLook(imageLabel, petNameLabel, animalName, discovered)
	end
	if rarityLabel then
		rarityLabel.Text = rarity
	end
	if amountLabel then
		amountLabel.Text = if petConfig then `${NumberFormat.Format(petConfig.MoneyPerSecond)}/s` else ""
	end
end

local function ClearContent()
	for _, card in contentCards do
		card:Destroy()
	end
	table.clear(contentCards)
end

local function CreateCard(animalName: string)
	local rarity = AnimalsConfig.GetRarity(animalName)
	local template = rarity and rarityTemplates[rarity]
	if not template then
		return
	end

	local card = template:Clone()
	local item = card:FindFirstChild("Item") :: TextButton?
	if not item then
		card:Destroy()
		return
	end

	local imageLabel = item:FindFirstChild("ImageLabel") :: ImageLabel?
	local nameLabel = item:FindFirstChild("ItemName") :: TextLabel?
	if imageLabel and nameLabel then
		ApplyDiscoveredLook(imageLabel, nameLabel, animalName, status.Discovered[animalName] == true)
	end

	item.Activated:Connect(function()
		ShowAnimalStats(animalName)
	end)

	card.Visible = true
	card.Parent = content
	table.insert(contentCards, card)
end

local function RefreshReward(area: string, animals: { string })
	local reward = IndexConfig.RewardsPerBiome[area]
	if not reward then
		return
	end

	if moneyRewardLabel then
		moneyRewardLabel.Text = NumberFormat.Format(reward.Cash)
	end
	if speedRewardLabel then
		speedRewardLabel.Text = NumberFormat.Format(reward.Speed)
	end

	local discoveredCount = 0
	for _, animalName in animals do
		if status.Discovered[animalName] then
			discoveredCount += 1
		end
	end
	local complete = #animals > 0 and discoveredCount >= #animals
	local claimed = status.ClaimedBiomes[area] == true

	if claimButton then
		claimButton.Text = if claimed then "Claimed!" elseif complete then "Claim!" else "Locked"
	end
end

local function RefreshProgress(area: string, animals: { string })
	local discoveredCount = 0
	for _, animalName in animals do
		if status.Discovered[animalName] then
			discoveredCount += 1
		end
	end

	if unlockedCounterLabel then
		unlockedCounterLabel.Text = `{discoveredCount}/{#animals}`
	end

	local reward = IndexConfig.RewardsPerBiome[area]
	if rewardTextLabel and reward then
		rewardTextLabel.Text = `+{NumberFormat.Format(reward.Cash)} Cash, +{NumberFormat.Format(reward.Speed)} Speed`
	end

	if fillFrame then
		local ratio = if #animals > 0 then discoveredCount / #animals else 0
		fillFrame.Size = UDim2.new(ratio, 0, fillFrame.Size.Y.Scale, fillFrame.Size.Y.Offset)
	end
end

local function SelectBiome(biomeButtonName: string)
	local area = IndexConfig.BiomeButtonToArea[biomeButtonName]
	if not area then
		return
	end

	currentBiomeButtonName = biomeButtonName
	local animals = IndexConfig.GetAnimalsForArea(area)

	ClearContent()
	for _, animalName in animals do
		CreateCard(animalName)
	end

	if animals[1] then
		ShowAnimalStats(animals[1])
	end

	RefreshProgress(area, animals)
	RefreshReward(area, animals)
end

local function RefreshCurrentBiome()
	if currentBiomeButtonName then
		SelectBiome(currentBiomeButtonName)
	end
end

local function OnClaimPressed()
	if not currentBiomeButtonName then
		return
	end

	local area = IndexConfig.BiomeButtonToArea[currentBiomeButtonName]
	if not area or status.ClaimedBiomes[area] then
		return
	end

	local success = Net:Invoke(RemoteConfig.AnimalIndex.ClaimBiomeReward.Name, currentBiomeButtonName)
	if success then
		status.ClaimedBiomes[area] = true
		RefreshCurrentBiome()
	end
end

local function BuildUI(mainFrames: Instance)
	animalIndexFrame = mainFrames:WaitForChild("AnimalIndex") :: Frame

	biomesList = animalIndexFrame:WaitForChild("Biomes"):WaitForChild("BiomesList") :: Frame
	content = animalIndexFrame:WaitForChild("Content") :: ScrollingFrame

	local contentListLayout = content:WaitForChild("UIListLayout")
	for _, rarity in RARITIES do
		local template = contentListLayout:FindFirstChild(rarity)
		if template and template:IsA("Frame") then
			rarityTemplates[rarity] = template
		end
	end

	local animalStatAndRewards = animalIndexFrame:WaitForChild("AnimalStatAndRewards")
	for _, rarity in RARITIES do
		local frame = animalStatAndRewards:FindFirstChild(rarity)
		if frame and frame:IsA("Frame") then
			statFrames[rarity] = frame
		end
	end

	rewardFrame = animalStatAndRewards:WaitForChild("Reward") :: Frame
	local speedFrame = rewardFrame:WaitForChild("SpeedFrame")
	local moneyFrame = rewardFrame:WaitForChild("MoneyFrame")
	speedRewardLabel = speedFrame:WaitForChild("Rewards") :: TextLabel
	moneyRewardLabel = moneyFrame:WaitForChild("Rewards") :: TextLabel

	local claimRewardsFrame = rewardFrame:WaitForChild("ClaimRewards")
	claimButton = claimRewardsFrame:WaitForChild("TextButton") :: TextButton
	claimButton.Activated:Connect(OnClaimPressed)

	local tabProgressFrame = animalIndexFrame:WaitForChild("TabProgressFrame")
	unlockedCounterLabel = tabProgressFrame:WaitForChild("UnlockedCounter") :: TextLabel
	rewardTextLabel = tabProgressFrame:WaitForChild("RewardText") :: TextLabel
	fillFrame = tabProgressFrame:WaitForChild("Fill") :: Frame

	for _, biomeFrame in biomesList:GetChildren() do
		if not biomeFrame:IsA("Frame") then
			continue
		end
		local button = biomeFrame:FindFirstChildOfClass("TextButton")
		if button then
			button.Activated:Connect(function()
				SelectBiome(biomeFrame.Name)
			end)
		end
	end

	animalIndexFrame:GetPropertyChangedSignal("Visible"):Connect(function()
		if animalIndexFrame.Visible then
			RefreshStatus()
			RefreshCurrentBiome()
		end
	end)
end

function AnimalIndexController.Start()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local mainFrames = playerGui:WaitForChild("Main"):WaitForChild("Frames")
	BuildUI(mainFrames)

	RefreshStatus()

	local defaultBiomeName = "GreenFields"
	if not biomesList:FindFirstChild(defaultBiomeName) then
		for _, biomeFrame in biomesList:GetChildren() do
			if biomeFrame:IsA("Frame") then
				defaultBiomeName = biomeFrame.Name
				break
			end
		end
	end
	SelectBiome(defaultBiomeName)
end

return AnimalIndexController
