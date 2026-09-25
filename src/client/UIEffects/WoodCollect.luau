--!strict
--[[
	WoodCollect

	The "+1 [wood]" collect effect. When PlayerData.Wood goes up, one small frame per
	Wood point bursts out around the tree that just broke (TreeController's
	LastBreakPosition projected to the screen; screen centre if there isn't one), hops
	up with a Back ease, then flies along a quadratic bezier - dropping fading ghost
	copies of the icon as a trail - into HUD.Stats.Wood, which pops (a UIScale on the
	frame) and shakes (its icon and number jittering inside it) every time one lands.

	The counter ticks up per landing rather than jumping: WoodDisplayController shows
	Wood minus InFlight(), and listens to Changed, which this module fires only after
	InFlight is updated - so the display never sees the raw jump. Every number and
	sound name comes from Configs/UIEffects/WoodCollect; the icon, font and stroke are
	copied off the real Stats.Wood children so the frames match however that's styled.

	One RenderStepped loop drives every live frame and the shake, connected only while
	there is something to animate (Floaty's single-step-loop shape).
]]

--//Services
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

--//Configs
local WoodCollectConfig = require(ReplicatedStorage.Shared.Configs.UIEffects.WoodCollect)

--//Controllers
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local TreeController = require(script.Parent.Parent.Trees.TreeController)
local UIRef = require(script.Parent.Parent.UI.UIRef)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)


local GUI_DISPLAY_ORDER = 150 -- above Main (0), below ConfettiController's 199
local FRAME_Z_INDEX = 2 -- flying frames draw over their own trail ghosts (ZIndex 1)

local WoodCollect = {}

-- Created at load, not in Start, so WoodDisplayController can connect to it whatever
-- order the bootstrap's task.spawn'd Starts happen to run in.
local changed = Instance.new("BindableEvent")
changed.Name = "WoodCollectChanged"
WoodCollect.Changed = changed.Event

--//Cache
type Particle = {
	frame: Frame,
	scale: UIScale,
	icon: ImageLabel,
	spawnAt: number, -- os.clock() when it appears
	start: Vector2, -- absolute screen px it scatters to
	hopEnd: number,
	flyEnd: number,
	bend: number, -- signed CurveBend for this one's control point
	hopHeight: number, -- HopHeight in real px for the screen it was spawned on
	lastTrail: number,
}

local gui: ScreenGui
local woodFrame: Frame
local woodIcon: ImageLabel
local woodText: TextLabel
local amountLabel: TextLabel
local woodScale: UIScale

-- What the counter's two visible pieces are laid out at, so the shake has
-- something to offset from. See StepShake.
local iconBasePosition: UDim2
local textBasePosition: UDim2

local particles: { Particle } = {}
local inFlight = 0
local shakeUntil = 0
local popTween: Tween? = nil
local lastLandSound = 0
local stepConnection: RBXScriptConnection? = nil
local random = Random.new()

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

local function PlaySound(name: string?)
	if typeof(name) ~= "string" or name == "" then
		return
	end
	local sfx = SoundService:FindFirstChild("SFX")
	local sound = sfx and sfx:FindFirstChild(name)
	if sound and sound:IsA("Sound") then
		SoundController.PlayLocalSound(sound)
	end
end

local function EnsureUIScale(instance: GuiObject): UIScale
	local uiScale = instance:FindFirstChildOfClass("UIScale")
	if not uiScale then
		uiScale = Instance.new("UIScale")
		uiScale.Parent = instance
	end
	return uiScale :: UIScale
end

-- Config px are tuned for ReferenceViewportHeight; this converts them to real px so
-- the effect is the same share of the screen on a phone as on desktop. The gui
-- ignores the inset, so its height is the whole viewport.
local function PixelScale(): number
	local height = gui.AbsoluteSize.Y
	if height <= 0 then
		return 1
	end
	return height / WoodCollectConfig.ReferenceViewportHeight
end

-- Absolute screen px -> a Position inside our gui.
local function ToGuiPosition(absolute: Vector2): UDim2
	local origin = gui.AbsolutePosition
	return UDim2.fromOffset(absolute.X - origin.X, absolute.Y - origin.Y)
end

local function TargetPosition(): Vector2
	return woodFrame.AbsolutePosition + woodFrame.AbsoluteSize / 2
end

-- Where the burst comes from: the broken tree on screen, or the screen centre when
-- there's no recent tree or it isn't in view.
local function OriginFor(worldPosition: Vector3?): Vector2
	local camera = workspace.CurrentCamera
	local viewport = if camera then camera.ViewportSize else Vector2.new(1, 1)
	if worldPosition and camera then
		local point, onScreen = camera:WorldToViewportPoint(worldPosition)
		if onScreen then
			return Vector2.new(point.X, point.Y)
		end
	end
	return viewport / 2
end

local function Bezier(p0: Vector2, p1: Vector2, p2: Vector2, alpha: number): Vector2
	local inverse = 1 - alpha
	return p0 * (inverse * inverse) + p1 * (2 * inverse * alpha) + p2 * (alpha * alpha)
end

------------------------------------------------------------------------
-- Frame build
------------------------------------------------------------------------

local function BuildFrame(pixelScale: number): (Frame, UIScale, ImageLabel)
	local height = WoodCollectConfig.FrameHeight * pixelScale

	local frame = Instance.new("Frame")
	frame.Name = "WoodCollect"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.AutomaticSize = Enum.AutomaticSize.X
	frame.Size = UDim2.fromOffset(0, height)
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.ZIndex = FRAME_Z_INDEX
	frame.Visible = false

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, math.floor(height * 0.1))
	layout.Parent = frame

	local text = Instance.new("TextLabel")
	text.Name = "Amount"
	text.LayoutOrder = 1
	text.AutomaticSize = Enum.AutomaticSize.X
	text.Size = UDim2.fromOffset(0, height)
	text.BackgroundTransparency = 1
	text.FontFace = amountLabel.FontFace
	text.TextColor3 = amountLabel.TextColor3
	text.TextSize = height * 0.7
	text.Text = "+1"
	text.ZIndex = FRAME_Z_INDEX
	local stroke = amountLabel:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke:Clone().Parent = text
	end
	text.Parent = frame

	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.LayoutOrder = 2
	icon.Size = UDim2.fromOffset(height, height)
	icon.BackgroundTransparency = 1
	icon.Image = woodIcon.Image
	icon.ImageColor3 = woodIcon.ImageColor3
	icon.Rotation = woodIcon.Rotation
	icon.ScaleType = Enum.ScaleType.Fit
	icon.ZIndex = FRAME_Z_INDEX
	icon.Parent = frame

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 0
	uiScale.Parent = frame

	frame.Parent = gui
	return frame, uiScale, icon
end

-- A fading, shrinking copy of the icon left where the frame currently is.
local function DropTrailGhost(particle: Particle)
	local icon = particle.icon
	local size = icon.AbsoluteSize * WoodCollectConfig.TrailScale
	local ghost = Instance.new("ImageLabel")
	ghost.Name = "Trail"
	ghost.AnchorPoint = Vector2.new(0.5, 0.5)
	ghost.Position = ToGuiPosition(icon.AbsolutePosition + icon.AbsoluteSize / 2)
	ghost.Size = UDim2.fromOffset(size.X, size.Y)
	ghost.BackgroundTransparency = 1
	ghost.Image = icon.Image
	ghost.ImageColor3 = icon.ImageColor3
	ghost.Rotation = icon.Rotation
	ghost.ScaleType = Enum.ScaleType.Fit
	ghost.ZIndex = FRAME_Z_INDEX - 1
	ghost.Parent = gui

	local lifetime = WoodCollectConfig.TrailLifetime
	TweenService:Create(ghost, TweenInfo.new(lifetime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		ImageTransparency = 1,
		Size = UDim2.fromOffset(0, 0),
	}):Play()
	Debris:AddItem(ghost, lifetime + 0.05)
end

------------------------------------------------------------------------
-- Landing feedback on Stats.Wood
------------------------------------------------------------------------

local function PopAndShake()
	if popTween then
		popTween:Cancel()
	end
	woodScale.Scale = WoodCollectConfig.PopScale
	local tween = TweenService:Create(
		woodScale,
		TweenInfo.new(WoodCollectConfig.PopTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	)
	popTween = tween
	tween:Play()

	shakeUntil = os.clock() + WoodCollectConfig.ShakeTime
end

-- The icon and the number are jittered rather than the Stats.Wood frame around
-- them, which looks the same and keeps the effect to instances nothing else
-- writes. The frame itself belongs to HUDSlideController, which slides it off
-- screen whenever a panel opens and reads its Position to know where to put it
-- back - shaking it there left the counter permanently a few pixels adrift,
-- because a jittered Position is what got captured as its resting spot. Children
-- are positioned within the frame, so they come along with the slide for free.
local function StepShake(now: number)
	if now < shakeUntil then
		local pixels = WoodCollectConfig.ShakePixels * PixelScale()
		local offset =
			UDim2.fromOffset(random:NextNumber(-pixels, pixels), random:NextNumber(-pixels, pixels))
		woodIcon.Position = iconBasePosition + offset
		woodText.Position = textBasePosition + offset
	elseif woodIcon.Position ~= iconBasePosition then
		woodIcon.Position = iconBasePosition
		woodText.Position = textBasePosition
	end
end

------------------------------------------------------------------------
-- Animation loop
------------------------------------------------------------------------

local function Land(particle: Particle)
	particle.frame:Destroy()
	inFlight = math.max(inFlight - 1, 0)
	changed:Fire()
	PopAndShake()

	local now = os.clock()
	if now - lastLandSound >= WoodCollectConfig.Sounds.LandMinInterval then
		lastLandSound = now
		PlaySound(WoodCollectConfig.Sounds.Land)
	end
end

local function StepParticle(particle: Particle, now: number): boolean
	if now < particle.spawnAt then
		return true
	end
	local frame = particle.frame
	frame.Visible = true

	if now < particle.hopEnd then
		local alpha = (now - particle.spawnAt) / WoodCollectConfig.HopTime
		particle.scale.Scale = TweenService:GetValue(alpha, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		local rise = -particle.hopHeight * math.sin(math.pi * alpha)
		frame.Position = ToGuiPosition(particle.start + Vector2.new(0, rise))
		return true
	end

	local flyTime = particle.flyEnd - particle.hopEnd
	local alpha = math.clamp((now - particle.hopEnd) / flyTime, 0, 1)
	local eased = TweenService:GetValue(alpha, WoodCollectConfig.FlyEasingStyle, WoodCollectConfig.FlyEasingDirection)

	-- control point: the midpoint pushed sideways, so each frame takes its own arc
	local target = TargetPosition()
	local delta = target - particle.start
	local perpendicular = if delta.Magnitude > 0 then Vector2.new(-delta.Y, delta.X).Unit else Vector2.new(0, -1)
	local control = (particle.start + target) / 2 + perpendicular * particle.bend

	frame.Position = ToGuiPosition(Bezier(particle.start, control, target, eased))
	particle.scale.Scale = 1 + (WoodCollectConfig.EndScale - 1) * eased

	if now - particle.lastTrail >= WoodCollectConfig.TrailInterval then
		particle.lastTrail = now
		DropTrailGhost(particle)
	end

	if alpha >= 1 then
		Land(particle)
		return false
	end
	return true
end

local function Step()
	local now = os.clock()
	for index = #particles, 1, -1 do
		if not StepParticle(particles[index], now) then
			table.remove(particles, index)
		end
	end
	StepShake(now)

	if #particles == 0 and now >= shakeUntil and stepConnection then
		stepConnection:Disconnect()
		stepConnection = nil
	end
end

local function EnsureStepping()
	if not stepConnection then
		stepConnection = RunService.RenderStepped:Connect(Step)
	end
end

------------------------------------------------------------------------
-- Public
------------------------------------------------------------------------

function WoodCollect.InFlight(): number
	return inFlight
end

-- Burst `count` "+1" frames out around `originWorld` (a world position, projected to
-- the screen) and fly them into the counter. Fires Changed once the in-flight count
-- includes them.
function WoodCollect.Play(count: number, originWorld: Vector3?)
	if not gui then
		return
	end
	local frames = math.min(math.floor(count), WoodCollectConfig.MaxFrames)
	if frames <= 0 then
		return
	end

	local origin = OriginFor(originWorld)
	local now = os.clock()
	local pixelScale = PixelScale()
	for index = 1, frames do
		local frame, uiScale, icon = BuildFrame(pixelScale)
		local angle = random:NextNumber(0, math.pi * 2)
		local radius = math.sqrt(random:NextNumber(0, 1)) * WoodCollectConfig.ScatterRadius * pixelScale -- sqrt: even fill, not centre-heavy
		local spawnAt = now + (index - 1) * WoodCollectConfig.SpawnStagger
		local hopEnd = spawnAt + WoodCollectConfig.HopTime
		local variance = WoodCollectConfig.FlyTimeVariance
		local flyTime = math.max(WoodCollectConfig.FlyTime + random:NextNumber(-variance, variance), 0.05)

		table.insert(particles, {
			frame = frame,
			scale = uiScale,
			icon = icon,
			spawnAt = spawnAt,
			start = origin + Vector2.new(math.cos(angle), math.sin(angle)) * radius,
			hopEnd = hopEnd,
			flyEnd = hopEnd + flyTime,
			bend = random:NextNumber(-1, 1) * WoodCollectConfig.CurveBend * pixelScale,
			hopHeight = WoodCollectConfig.HopHeight * pixelScale,
			lastTrail = hopEnd,
		})
	end

	inFlight += frames
	changed:Fire()
	PlaySound(WoodCollectConfig.Sounds.Burst)
	EnsureStepping()
end

function WoodCollect.Start()
	woodFrame = UIRef.Await({ "HUD", "Stats", "Wood" }) :: Frame
	woodIcon = woodFrame:WaitForChild("WoodIcon") :: ImageLabel
	woodText = woodFrame:WaitForChild("TextBackground") :: TextLabel
	amountLabel = woodText:WaitForChild("Amount") :: TextLabel
	woodScale = EnsureUIScale(woodFrame)

	-- Read once: these two are laid out in Studio and nothing else ever moves
	-- them, which is exactly why the shake uses them (see StepShake).
	iconBasePosition = woodIcon.Position
	textBasePosition = woodText.Position

	-- Own ScreenGui so the frames draw over the whole HUD and, with IgnoreGuiInset,
	-- viewport coordinates (WorldToViewportPoint) line up with absolute gui pixels.
	gui = Instance.new("ScreenGui")
	gui.Name = "WoodCollect"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = GUI_DISPLAY_ORDER
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = UIRef.PlayerGui()

	local woodValue = PlayerDataClient.Await("Wood") :: NumberValue
	local lastWood = woodValue.Value
	woodValue:GetPropertyChangedSignal("Value"):Connect(function()
		local delta = woodValue.Value - lastWood
		lastWood = woodValue.Value
		if delta > 0 then
			WoodCollect.Play(delta, TreeController.LastBreakPosition())
		end
		-- always, so a spend (or a grant too small for a frame) still refreshes the display
		changed:Fire()
	end)
end

return WoodCollect
