local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")

--//Pacakges
local Vector3Utils = require(ReplicatedStorage.Shared.Packages.Vector3Utils)
local SoundController = require(script.Parent.Parent.Sound.SoundController)

local LocalPlayer = Players.LocalPlayer

local PopupController = {}
PopupController.restingPositions = {}

local BOUNCE_OFFSET = UDim2.new(0, 0, 0.6, 0)
local BOUNCE_IN_TIME = 0.45
local BOUNCE_OUT_TIME = 0.3
local BLUR_SIZE = 24
local BLUR_TIME = 0.3
local HOVER_SCALE = 1.08
local HOVER_TIME = 0.15

-- Workspace.Functional.OpenFrames.<Name> parts trigger Main.<Name> open on
-- approach - default radius, overridable per-part via an optional "Radius"
-- attribute (same attribute-driven convention as ObstaclePaths/TreadmillService).
local PROXIMITY_CHECK_INTERVAL = 0.1

local blur: BlurEffect
local currentOpenFrame: Frame?
local activeTweens: { [Frame]: { Tween } } = {}

-- Main.Frames, resolved in Init and read again in Start to match OpenFrames
-- marker parts against the popups registered from it.
local framesFolder: Instance

-- True only while a frame is open *because* the player walked into its
-- OpenFrames trigger zone - lets leaving the zone auto-close it, without
-- also closing a frame the player opened manually (icon click) while
-- standing in the same zone.
local openedByProximity: { [Frame]: boolean } = {}

-- The HUD.RightIcons folder a frame's toggle icon sits in, when it has one.
-- Opening such a frame hides the whole icon group (the panel has its own close
-- button), so the icons aren't left cluttering the screen next to it.
local rightIconsFolders: { [Frame]: Instance } = {}

-- Only one popup is open at a time (Open closes the previous), so one record of
-- what we hid is enough. Keeping the icons we actually hid - rather than showing
-- every child on restore - means an icon already hidden for its own reason stays
-- hidden. It also guards a double-Open from overwriting the record with an empty
-- list and stranding the icons hidden.
local hiddenRightIcons: { GuiObject }? = nil

local function hideRightIcons(folder: Instance?)
	if not folder or hiddenRightIcons then
		return
	end

	local hidden = {}
	for _, child in folder:GetChildren() do
		if child:IsA("GuiObject") and child.Visible then
			child.Visible = false
			table.insert(hidden, child)
		end
	end
	hiddenRightIcons = hidden
end

local function showRightIcons()
	if not hiddenRightIcons then
		return
	end

	for _, icon in hiddenRightIcons do
		icon.Visible = true
	end
	hiddenRightIcons = nil
end

local function ensureBlur()
	if blur then
		return
	end
	blur = Lighting:WaitForChild("PopupBlur")
end

local function cancelTweens(frame: Frame)
	local tweens = activeTweens[frame]
	if not tweens then
		return
	end
	for _, tween in tweens do
		tween:Cancel()
	end
	activeTweens[frame] = nil
end

function PopupController.Open(frame: Frame)
	ensureBlur()
	if currentOpenFrame and currentOpenFrame ~= frame then
		PopupController.Close(currentOpenFrame)
	end

	-- After the Close above, which restores them: switching straight from one
	-- right-icon panel to another has to net out hidden.
	hideRightIcons(rightIconsFolders[frame])

	cancelTweens(frame)

	local restingPosition = PopupController.restingPositions[frame]
	local startPositionOverwrite = frame:GetAttribute("ClosePosition")
	frame.Position = startPositionOverwrite and startPositionOverwrite or restingPosition - BOUNCE_OFFSET
	frame.Visible = true
	SoundController.PlayLocalSound(SoundService.SFX.PopupOpen)

	local overwriteOpenPosition = frame:GetAttribute("OpenPosition")
	local bounceTween = TweenService:Create(
		frame,
		TweenInfo.new(BOUNCE_IN_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Position = overwriteOpenPosition and overwriteOpenPosition or restingPosition }
	)
	bounceTween:Play()

	local blurTween = TweenService:Create(
		blur,
		TweenInfo.new(BLUR_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = BLUR_SIZE }
	)

	local applyBlur = not frame:GetAttribute("NoBlur")
	if applyBlur then
		blurTween:Play()
	end

	activeTweens[frame] = { bounceTween, applyBlur and blurTween or nil }
	currentOpenFrame = frame
end

function PopupController.Close(frame: Frame)
	if not frame.Visible then
		return
	end

	-- Restored as the close tween starts rather than on its Completed, so the
	-- icons are back while the panel is still sliding away.
	showRightIcons()

	ensureBlur()
	cancelTweens(frame)

	local restingPosition = PopupController.restingPositions[frame]
	SoundController.PlayLocalSound(SoundService.SFX.PopupClose)

	local overWriteSpawnPosition = frame:GetAttribute("ClosePosition")
	local bounceTween = TweenService:Create(
		frame,
		TweenInfo.new(BOUNCE_OUT_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.In),
		{ Position = overWriteSpawnPosition and overWriteSpawnPosition or restingPosition - BOUNCE_OFFSET }
	)
	bounceTween.Completed:Once(function()
		frame.Visible = false
	end)
	bounceTween:Play()

	local blurTween = TweenService:Create(
		blur,
		TweenInfo.new(BLUR_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Size = 0 }
	)
	blurTween:Play()

	activeTweens[frame] = { bounceTween, blurTween }

	if currentOpenFrame == frame then
		currentOpenFrame = nil
	end
end

local function ensureUIScale(icon: GuiButton): UIScale
	local uiScale = icon:FindFirstChildOfClass("UIScale")
	if not uiScale then
		uiScale = Instance.new("UIScale")
		uiScale.Scale = 1
		uiScale.Parent = icon
	end
	return uiScale
end

local function wireHover(icon: GuiButton)
	local uiScale = ensureUIScale(icon)

	icon.MouseEnter:Connect(function()
		TweenService:Create(
			uiScale,
			TweenInfo.new(HOVER_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Scale = HOVER_SCALE }
		):Play()
	end)

	icon.MouseLeave:Connect(function()
		TweenService
			:Create(uiScale, TweenInfo.new(HOVER_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 })
			:Play()
	end)
end

-- icon is optional - a frame with a valid CloseButton but no (or an unset)
-- ToggleButton still gets its resting position captured and its close button
-- wired, so PopupController.Open/.Close work when driven externally (e.g. a
-- keybind-only panel like AdminPanel), it just has no icon to hover/click.
local function registerPopup(
	frame,
	closeButton: GuiButton?,
	icon: GuiButton?,
	skipHover: boolean?,
	openCloseSignal: RBXScriptSignal?
)
	PopupController.restingPositions[frame] = frame.Position

	-- Read off the already-resolved icon instead of waiting on PlayerGui.HUD:
	-- the bootstrap runs every Init inline, so a yield here stalls every other
	-- controller (the same reason HideHUDController resolves its HUD lazily).
	-- A frame registered without an icon just never gets an entry.
	rightIconsFolders[frame] = icon and icon:FindFirstAncestor("RightIcons")

	if icon and not skipHover then
		wireHover(icon)
	end

	local signal = icon and icon.Activated or openCloseSignal
	if signal then
		signal:Connect(function()
			openedByProximity[frame] = false
			if frame.Visible then
				PopupController.Close(frame)
			else
				PopupController.Open(frame)
			end
		end)
	end

	local closeSignal = closeButton and closeButton.Activated or openCloseSignal
	if closeSignal then
		closeSignal:Connect(function()
			PopupController.Close(frame)
		end)
	end
end

-- Workspace.Functional.OpenFrames.<Name> parts (marker parts, same
-- convention as SpawnZombiePositions/ObstaclePaths) open Main.<Name> when
-- the player walks within range - only parts whose name matches an
-- already-registered popup (present in restingPositions) are wired.
--
-- Keyed by part rather than held in an array so a part streaming out is a
-- single nil-out of both tables - workspace.StreamingEnabled is on, so these
-- marker parts come and go as the player moves, and an array would need a
-- linear scan that mutates itself mid-iteration.
local function startProximityTriggers(framesFolder: Instance)
	local openFramesFolder = workspace:WaitForChild("Functional"):WaitForChild("OpenFrames")

	local triggers: { [BasePart]: Frame } = {}
	local playerInsideZone: { [BasePart]: boolean } = {}

	local function SetupProximityTrigger(part: Instance)
		if not part:IsA("BasePart") then
			return
		end
		local frame = framesFolder:FindFirstChild(part.Name)
		if frame and frame:IsA("Frame") and PopupController.restingPositions[frame] then
			triggers[part] = frame
		end
	end

	for _, part in openFramesFolder:GetChildren() do
		SetupProximityTrigger(part)
	end
	openFramesFolder.ChildAdded:Connect(SetupProximityTrigger)
	openFramesFolder.ChildRemoved:Connect(function(part)
		triggers[part] = nil
		playerInsideZone[part] = nil
	end)

	-- Started unconditionally, even with nothing registered yet: with streaming
	-- on, the marker parts routinely haven't replicated by the time this runs,
	-- and they arrive through ChildAdded above - gating the loop on the initial
	-- count would leave those late arrivals in a table nothing ever reads.
	task.spawn(function()
		while true do
			task.wait(PROXIMITY_CHECK_INTERVAL)
			local character = LocalPlayer.Character
			local rootPart = character and character:FindFirstChild("HumanoidRootPart")
			if not rootPart then
				continue
			end
			for part, frame in triggers do
				local wasInside = playerInsideZone[part] or false
				local isInside = Vector3Utils.isInsideBox(rootPart.Position, part)
				if isInside and not wasInside then
					if not frame.Visible then
						openedByProximity[frame] = true
						PopupController.Open(frame)
					end
				elseif not isInside and wasInside then
					if openedByProximity[frame] then
						PopupController.Close(frame)
						openedByProximity[frame] = false
					end
				end

				playerInsideZone[part] = isInside
			end
		end
	end)
end

function PopupController.Register(
	frame,
	closeButton: GuiButton?,
	icon: GuiButton?,
	skipHover: boolean?,
	openCloseSignal: RBXScriptSignal?
)
	registerPopup(frame, closeButton, icon, skipHover, openCloseSignal)
end

function PopupController.Init()
	ensureBlur()

	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	local mainGui = playerGui:WaitForChild("Main")
	framesFolder = mainGui:WaitForChild("Frames")

	for _, frame in framesFolder:GetChildren() do
		if not frame:IsA("Frame") then
			continue
		end

		local closeButton = frame:FindFirstChild("CloseButton")
		local closeInstance = closeButton and closeButton:IsA("ObjectValue") and closeButton.Value
		if not (closeInstance and closeInstance:IsA("GuiButton")) then
			continue
		end

		local toggleButton = frame:FindFirstChild("ToggleButton")
		local icon = toggleButton and toggleButton:IsA("ObjectValue") and toggleButton.Value
		if not (icon and icon:IsA("GuiButton")) then
			icon = nil
		end

		registerPopup(frame, closeInstance, icon)
	end
end

-- Separate from Init because resolving the OpenFrames folder has to wait on
-- replication, and the bootstrap calls every Init inline (a yield here stalls
-- every other controller) while it task.spawns each Start. The split is also
-- what guarantees restingPositions is fully populated before any trigger is
-- matched against it, since every Init runs before the first Start.
function PopupController.Start()
	startProximityTriggers(framesFolder)
end

return PopupController
