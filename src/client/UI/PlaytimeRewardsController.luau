--[[
	PlaytimeRewardsController

	Drives Main.Frames.PlaytimeRewards: fills each tier card from
	PlaytimeRewardsConfig, counts the session locally from the server's
	PlaytimeSessionStartedAt, and flips cards between locked / ready / claimed.
	Opened from the RightIcons.PlaytimeRewards button registered with
	PopupController; its Notice badge is visible while any tier is claimable.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local PlaytimeRewardsConfig = require(ReplicatedStorage.Shared.Configs.PlaytimeRewardsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local PlayerProgress = require(ReplicatedStorage.Shared.Modules.PlayerProgress)
local LocalPlayer = Players.LocalPlayer

local ICON_IMAGE = "rbxassetid://106702715360422"
local STARTED_AT_KEY = "PlaytimeSessionStartedAt"
local TICK_INTERVAL = 1

local READY_COLOR = Color3.new(0.180392, 0.745098, 0.235294)
local IDLE_COLOR = Color3.new(0.38, 0.38, 0.40)
local READY_STROKE = Color3.new(1, 1, 1)
local IDLE_STROKE = Color3.new(0, 0, 0)
local READY_STROKE_THICKNESS = 4
local IDLE_STROKE_THICKNESS = 3
local LOCKED_IMAGE_TINT = Color3.new(0.72, 0.72, 0.72)
local WHITE = Color3.new(1, 1, 1)

local PlaytimeRewardsController = {}

local frame: Frame
local timerLabel: TextLabel
local progressFill: Frame
local progressLabel: TextLabel
local icon: any = nil
local notificationController
local cards: { [number]: Frame } = {}

local noticeShown = false

local lastStatus
local notifiedReady: { [number]: boolean } = {}
local claiming = false

local function formatClock(totalSeconds: number): string
	totalSeconds = math.max(0, math.floor(totalSeconds))
	return string.format("%02d:%02d:%02d", totalSeconds // 3600, (totalSeconds % 3600) // 60, totalSeconds % 60)
end

local function formatCountdown(totalSeconds: number): string
	totalSeconds = math.max(0, math.ceil(totalSeconds))
	local hours = totalSeconds // 3600
	local minutes = (totalSeconds % 3600) // 60
	local seconds = totalSeconds % 60
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, minutes, seconds)
	end
	return string.format("%02d:%02d", minutes, seconds)
end

local function elapsedSeconds(): number
	if not lastStatus then
		return 0
	end
	return Workspace:GetServerTimeNow() - lastStatus.StartedAt
end

local function tierState(tierIndex: number, elapsed: number): "claimed" | "ready" | "locked"
	if lastStatus.Claimed[tierIndex] then
		return "claimed"
	end
	if elapsed >= PlaytimeRewardsConfig.Tiers[tierIndex].Minutes * 60 then
		return "ready"
	end
	return "locked"
end

local function nextLockedTierIndex(elapsed: number): number?
	for tierIndex, tier in PlaytimeRewardsConfig.Tiers do
		if elapsed < tier.Minutes * 60 then
			return tierIndex
		end
	end
	return nil
end

local function styleCard(card: Frame, ready: boolean, dimmed: boolean, text: string)
	local claim = card.Claim
	claim.BackgroundColor3 = ready and READY_COLOR or IDLE_COLOR
	claim.TextLabel.Text = text
	for _, stroke in { card.UIStroke, claim.UIStroke } do
		stroke.Color = ready and READY_STROKE or IDLE_STROKE
		stroke.Thickness = ready and READY_STROKE_THICKNESS or IDLE_STROKE_THICKNESS
	end
	card.LockedOverlay.Visible = dimmed
	card.ItemImage.ImageColor3 = dimmed and LOCKED_IMAGE_TINT or WHITE
end

local function setNotice(anyReady: boolean)
	if not icon or anyReady == noticeShown then
		return
	end
	noticeShown = anyReady
	icon:WaitForChild("Notice").Visible = anyReady
end

local function applyStatus()
	if not lastStatus then
		timerLabel.Text = `Time played  {formatClock(0)}`
		progressFill.Size = UDim2.fromScale(0, 1)
		progressLabel.Text = "Next reward in --:--"
		for _, card in cards do
			styleCard(card, false, true, "LOCKED")
		end
		setNotice(false)
		return
	end

	local elapsed = elapsedSeconds()
	timerLabel.Text = `Time played  {formatClock(elapsed)}`

	local nextLocked = nextLockedTierIndex(elapsed)
	local anyReady = false
	local allClaimed = true
	for tierIndex, card in cards do
		local tier = PlaytimeRewardsConfig.Tiers[tierIndex]
		local state = tierState(tierIndex, elapsed)
		if state == "ready" then
			anyReady = true
			allClaimed = false
			styleCard(card, true, false, "CLAIM")
			if not notifiedReady[tierIndex] and notificationController then
				notifiedReady[tierIndex] = true
				local progress = PlayerProgress.Read(LocalPlayer:WaitForChild("PlayerData"))
				local _, label = PlaytimeRewardsConfig.GetDisplay(PlaytimeRewardsConfig.Resolve(tier.Reward, progress))
				notificationController.Show("success", `Playtime reward ready: {label}!`)
			end
		elseif state == "claimed" then
			styleCard(card, false, false, "CLAIMED")
		else
			allClaimed = false
			styleCard(card, false, tierIndex ~= nextLocked, formatCountdown(tier.Minutes * 60 - elapsed))
		end
	end

	if nextLocked then
		local previous = PlaytimeRewardsConfig.Tiers[nextLocked - 1]
		local from = previous and previous.Minutes * 60 or 0
		local target = PlaytimeRewardsConfig.Tiers[nextLocked].Minutes * 60
		progressFill.Size = UDim2.fromScale(math.clamp((elapsed - from) / (target - from), 0, 1), 1)
		progressLabel.Text = `Next reward in {formatCountdown(target - elapsed)}`
	else
		progressFill.Size = UDim2.fromScale(1, 1)
		progressLabel.Text = allClaimed and "All rewards claimed!" or "All rewards unlocked!"
	end

	setNotice(anyReady)
end

local function refreshStatus()
	local status = Net:Invoke(RemoteConfig.PlaytimeRewards.GetStatus.Name)
	if not status then
		return
	end
	local claimed = {}
	for _, tierIndex in status.ClaimedTiers do
		claimed[tierIndex] = true
	end
	lastStatus = { StartedAt = status.StartedAt, Claimed = claimed }
	applyStatus()
end

local function onClaimPressed(tierIndex: number)
	if claiming or not lastStatus or tierState(tierIndex, elapsedSeconds()) ~= "ready" then
		return
	end
	claiming = true
	Net:Invoke(RemoteConfig.PlaytimeRewards.Claim.Name, tierIndex)
	claiming = false
	refreshStatus()
end

-- Scaled rewards (CashMinutes, AreaEgg, ...) show what they'd pay right now,
-- so cards are refilled whenever the published PlayerProgress changes.
local function fillCard(card: Frame, tierIndex: number, progress: PlayerProgress.Progress)
	local tier = PlaytimeRewardsConfig.Tiers[tierIndex]
	local image, label = PlaytimeRewardsConfig.GetDisplay(PlaytimeRewardsConfig.Resolve(tier.Reward, progress))
	card.ItemImage.Image = image
	card.ItemName.Text = label
	card.TimePill.TimeLabel.Text = `{tier.Minutes} MIN`
end

-- Cards are matched to tiers by their Minutes attribute so the Studio frame
-- and the config can be reordered independently.
local function collectCards(container: Frame)
	local minutesToIndex = {}
	for tierIndex, tier in PlaytimeRewardsConfig.Tiers do
		minutesToIndex[tier.Minutes] = tierIndex
	end

	for _, card in container:GetChildren() do
		if not card:IsA("Frame") then
			continue
		end
		local minutes = card:GetAttribute("Minutes")
		local tierIndex = minutes and minutesToIndex[minutes]
		if tierIndex then
			cards[tierIndex] = card
		else
			warn(`PlaytimeRewardsController: {card.Name} has Minutes={tostring(minutes)} with no matching tier`)
			card.Visible = false
		end
	end

	for tierIndex, tier in PlaytimeRewardsConfig.Tiers do
		if not cards[tierIndex] then
			warn(`PlaytimeRewardsController: no card for the {tier.Minutes} minute tier`)
		end
	end
end

-- Runs whether or not the frame is open so the badge and ready toast fire
-- while it is closed.
local function startTickLoop()
	task.spawn(function()
		while true do
			task.wait(TICK_INTERVAL)
			if lastStatus then
				applyStatus()
			end
		end
	end)
end

function PlaytimeRewardsController.Start(Controllers)
	notificationController = Controllers and Controllers.NotificationController

	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	local mainGui = playerGui:WaitForChild("Main")
	frame = mainGui:WaitForChild("Frames"):WaitForChild("PlaytimeRewards")
	frame.Visible = false
	local header = frame:WaitForChild("Header")
	timerLabel = header:WaitForChild("Timer")
	local closeButton = header:WaitForChild("X")
	local progressBar = frame:WaitForChild("ProgressBar")
	progressFill = progressBar:WaitForChild("Fill")
	progressLabel = progressBar:WaitForChild("Label")

	icon = playerGui:WaitForChild("HUD"):WaitForChild("RightIcons"):WaitForChild("PlaytimeRewards"):WaitForChild("ImageButton")

	Controllers.PopupController.Register(frame, closeButton, icon)

	collectCards(frame:WaitForChild("Rewards"))
	local playerData = LocalPlayer:WaitForChild("PlayerData")
	local function fillCards()
		local progress = PlayerProgress.Read(playerData)
		for tierIndex, card in cards do
			fillCard(card, tierIndex, progress)
		end
	end
	fillCards()
	PlayerProgress.OnChanged(playerData, fillCards)
	for tierIndex, card in cards do
		card.Claim.ClaimButton.Activated:Connect(function()
			onClaimPressed(tierIndex)
		end)
	end
	applyStatus()

	-- The server pushes this once the profile is loaded (and again when the
	-- Studio debug offset changes), so waiting on it guarantees GetStatus
	-- won't return nil.
	playerData:WaitForChild(STARTED_AT_KEY).Changed:Connect(refreshStatus)

	refreshStatus()
	startTickLoop()
end

return PlaytimeRewardsController
