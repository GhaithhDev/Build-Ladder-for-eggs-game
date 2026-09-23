--[[
	DailyRewardsController

	Drives Main.Frames.DailyRewards: fills each day card from
	DailyRewardsConfig, colours its button from the server's streak state
	(CLAIMED / CLAIM / LOCKED), runs the header countdown, and sends claims.
	Opened from a TopBarPlus icon registered with PopupController the same
	way RegisterSettingsFrame does; the icon carries a notice while a reward
	is claimable.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local DailyRewardsConfig = require(ReplicatedStorage.Shared.Configs.DailyRewardsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local TopBarPlusIcon: any = require(ReplicatedStorage.Shared.Packages.topbarplus)
local PlayerProgress = require(ReplicatedStorage.Shared.Modules.PlayerProgress)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local UIRef = require(script.Parent.UIRef)


local ICON_IMAGE = "rbxassetid://108470961834199"
local CLAIMED_COLOR = Color3.fromRGB(30, 130, 40)
local CLAIM_COLOR = Color3.fromRGB(46, 190, 60)
local LOCKED_COLOR = Color3.fromRGB(220, 40, 40)
local COUNTDOWN_INTERVAL = 1

local DailyRewardsController = {}

local frame: Frame
local timerLabel: TextLabel
local icon: any = nil
local cards: { [number]: Frame } = {}

-- TopBarPlus clears a notice on icon.deselected by default; handing it a
-- signal that never fires leaves the notice under this controller's control
-- so it tracks CanClaim rather than whether the icon was clicked.
local noticeClearSignal = Instance.new("BindableEvent").Event
local noticeShown = false

local lastStatus
local lastStatusAt = 0
local claiming = false

local function formatCountdown(totalSeconds: number): string
	totalSeconds = math.max(0, math.floor(totalSeconds))
	local hours = totalSeconds // 3600
	local minutes = (totalSeconds % 3600) // 60
	local seconds = totalSeconds % 60
	return string.format("%02d:%02d:%02d", hours, minutes, seconds)
end

local function secondsUntilClaim(): number
	if not lastStatus or lastStatus.CanClaim then
		return 0
	end
	return lastStatus.SecondsUntilClaim - (os.clock() - lastStatusAt)
end

local function updateTimer()
	if not lastStatus or lastStatus.CanClaim then
		timerLabel.Visible = false
		return
	end
	timerLabel.Visible = true
	timerLabel.Text = `Next reward in {formatCountdown(secondsUntilClaim())}`
end

local function applyStatus()
	for day, card in cards do
		local claim = card.Claim
		local label = claim.TextLabel
		if not lastStatus then
			label.Text = "..."
			claim.BackgroundColor3 = LOCKED_COLOR
		elseif day <= lastStatus.ClaimedCount then
			label.Text = "CLAIMED"
			claim.BackgroundColor3 = CLAIMED_COLOR
		elseif day == lastStatus.Day then
			label.Text = "CLAIM"
			claim.BackgroundColor3 = CLAIM_COLOR
		else
			label.Text = "LOCKED"
			claim.BackgroundColor3 = LOCKED_COLOR
		end
	end

	local canClaim = lastStatus ~= nil and lastStatus.CanClaim
	if icon and canClaim ~= noticeShown then
		noticeShown = canClaim
		if canClaim then
			icon:notify(noticeClearSignal)
		else
			icon:clearNotices()
		end
	end
	updateTimer()
end

local function refreshStatus()
	local status = Net:Invoke(RemoteConfig.DailyRewards.GetStatus.Name)
	if not status then
		return
	end
	lastStatus = status
	lastStatusAt = os.clock()
	applyStatus()
end

local function onClaimPressed(day: number, confettiController)
	if claiming or not lastStatus or not lastStatus.CanClaim or day ~= lastStatus.Day then
		return
	end
	claiming = true
	local success = Net:Invoke(RemoteConfig.DailyRewards.Claim.Name, day)
	claiming = false
	if success and confettiController then
		confettiController.Play()
	end
	refreshStatus()
end

-- Scaled rewards (CashMinutes, AreaEgg, ...) show what they'd pay right now,
-- so cards are refilled whenever the published PlayerProgress changes.
local function fillCard(card: Frame, day: number, progress: PlayerProgress.Progress)
	local reward = DailyRewardsConfig.Rewards[day]
	if not reward then
		card.Visible = false
		return
	end
	local image, label = DailyRewardsConfig.GetDisplay(DailyRewardsConfig.Resolve(reward, progress))
	card.ItemImage.Image = image
	card.ItemName.Text = label
	card.DayLabel.Text = `DAY {day}`
end

-- Ticks the header countdown whether or not the frame is open, so it never
-- shows a stale value on open, and re-asks the server once it reaches zero
-- so the CLAIM button and icon badge flip over on their own.
local function startCountdownLoop()
	task.spawn(function()
		while true do
			task.wait(COUNTDOWN_INTERVAL)
			if not lastStatus or lastStatus.CanClaim then
				continue
			end
			if secondsUntilClaim() <= 0 then
				refreshStatus()
			else
				updateTimer()
			end
		end
	end)
end

local function autoOpenIfReady(popupController)
	if not DailyRewardsConfig.AutoOpenOnJoin or not popupController then
		return
	end
	task.delay(DailyRewardsConfig.AutoOpenDelaySeconds, function()
		-- Read, don't wait: a 10s WaitForChild here made "still replicating" look
		-- identical to "tutorial not finished", so a slow join silently lost the
		-- auto-open. If the value genuinely isn't here yet, neither is the status
		-- below, and not auto-opening is the right answer either way.
		if PlayerDataClient.Get("TutorialCompleted") ~= true then
			return
		end
		if not lastStatus or not lastStatus.CanClaim then
			return
		end
		for otherFrame in popupController.restingPositions do
			if otherFrame.Visible then
				return
			end
		end
		-- Selecting the icon fires icon.toggled, which is what opens the frame,
		-- so the icon's highlight stays in step with the frame.
		icon:select()
	end)
end

-- The CLAIM button of the day that can be claimed right now, or nil while none can -
-- what the tutorial's DailyReward step spotlights.
function DailyRewardsController.GetClaimButton(): GuiButton?
	local card = lastStatus and lastStatus.CanClaim and cards[lastStatus.Day]
	local claim = card and card:FindFirstChild("Claim")
	local button = claim and claim:FindFirstChild("ClaimButton")
	return if button and button:IsA("GuiButton") then button else nil
end

function DailyRewardsController.Start(Controllers)
	frame = UIRef.Await({ "Main", "Frames", "DailyRewards" })
	local header = frame:WaitForChild("Header")
	timerLabel = header:WaitForChild("Timer")
	local closeButton = header:WaitForChild("X")

	icon = TopBarPlusIcon.new()
		:setName("DailyRewards")
		:setCaption("Daily Rewards")
		:autoDeselect(false)
		:setOrder(1)
		:setImage(ICON_IMAGE, "Selected")
		:setImage(ICON_IMAGE, "Deselected")
		:setImageScale(1)
		:setRight()

	Controllers.PopupController.Register(frame, closeButton, nil, true, icon.toggled)

	local days = frame:WaitForChild("Days")
	for _, card in days:GetChildren() do
		local day = card:GetAttribute("Day")
		if card:IsA("Frame") and day then
			cards[day] = card
		end
	end
	local day7 = frame:WaitForChild("Day7")
	cards[day7:GetAttribute("Day") or 7] = day7

	local confettiController = Controllers and Controllers.ConfettiController
	local playerData = PlayerDataClient.AwaitFolder()
	local function fillCards()
		local progress = PlayerProgress.Read(playerData)
		for day, card in cards do
			fillCard(card, day, progress)
		end
	end
	fillCards()
	PlayerProgress.OnChanged(playerData, fillCards)
	for day, card in cards do
		card.Claim.ClaimButton.Activated:Connect(function()
			onClaimPressed(day, confettiController)
		end)
	end
	applyStatus()

	-- The server is the only writer of these two fields, so re-deriving state
	-- whenever they replicate keeps the cards current before the frame is ever
	-- opened - nothing has to be fetched on open.
	for _, key in { "DailyRewardStreak", "DailyRewardLastClaimAt" } do
		playerData:WaitForChild(key).Changed:Connect(refreshStatus)
	end

	refreshStatus()
	startCountdownLoop()
	autoOpenIfReady(Controllers and Controllers.PopupController)
end

return DailyRewardsController
