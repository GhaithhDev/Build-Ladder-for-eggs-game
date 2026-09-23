--!strict
--[[
	AxeSwing

	The axe swing, animated in code so it works with nothing to upload (uploaded
	animations only play in games owned by whoever uploaded them). Port of the
	mining system's Swing module.

	Works on R15 and R6, with Motor6D or AnimationConstraint joints. Only the right shoulder
	and, on R15, the right elbow move: the head and torso are never touched. The swing is
	layered over whatever the character's own animations are doing and hands control back
	smoothly when it ends.

	Joints moved from code don't replicate, so every device plays every player's swing
	itself; TreeSwingRelayController passes other players' swings along.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local TreesConfig = require(ReplicatedStorage.Shared.Configs.TreesConfig)

type Pose = {
	Pitch: number, -- degrees the arm is raised forward (0 = hanging down, 180 = straight up)
	Roll: number, -- degrees the arm is swung out to the side, away from the head
	Elbow: number, -- degrees the elbow is bent
}

type SwingState = {
	Start: number,
	From: Pose,
	FromWeight: number,
	Last: Pose,
	LastWeight: number,
	Shoulder: any, -- Motor6D or AnimationConstraint
	ShoulderFrame: CFrame,
	Elbow: any?,
	ElbowFrame: CFrame,
}

local WIND_UP: Pose = { Pitch = 185, Roll = 14, Elbow = 80 } -- axe pulled back over the shoulder
local CHOP: Pose = { Pitch = 45, Roll = 3, Elbow = 8 } -- arm out in front, axe down on the tree
local RECOIL = 12 -- degrees the arm bounces back up off the tree

local SHOULDER_NAMES = { "RightShoulder", "Right Shoulder" }
local ELBOW_NAMES = { "RightElbow" }

local AxeSwing = {}

--//Cache
local active: { [Model]: SwingState } = {}
local written: { [any]: CFrame } = {} -- joint -> the Transform it had before the swing was layered on
local connections: { RBXScriptConnection } = {}

local function findJoint(character: Model, names: { string }): Instance?
	local fallback: Instance? = nil
	for _, descendant in character:GetDescendants() do
		if table.find(names, descendant.Name) then
			if descendant:IsA("Motor6D") then
				return descendant
			elseif descendant:IsA("AnimationConstraint") then
				fallback = descendant
			end
		end
	end
	return fallback
end

-- The rotation of the joint's own frame inside the part it hangs from, so poses can be
-- written in torso space and still come out right on any rig.
local function jointFrame(joint: Instance): CFrame
	if joint:IsA("Motor6D") then
		return joint.C0.Rotation
	elseif joint:IsA("AnimationConstraint") and joint.Attachment0 then
		return joint.Attachment0.CFrame.Rotation
	end
	return CFrame.identity
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function lerpPose(a: Pose, b: Pose, t: number): Pose
	return { Pitch = lerp(a.Pitch, b.Pitch, t), Roll = lerp(a.Roll, b.Roll, t), Elbow = lerp(a.Elbow, b.Elbow, t) }
end

local function smoothstep(edge0: number, edge1: number, x: number): number
	local t = math.clamp((x - edge0) / (edge1 - edge0), 0, 1)
	return t * t * (3 - 2 * t)
end

local function isCustomAnimation(): boolean
	return TreesConfig.Swing.AnimationId ~= ""
end

-- Pose and blend weight at time t into the swing, or nil once it's over.
local function sample(state: SwingState, t: number): (Pose?, number)
	local cfg = TreesConfig.Swing
	local windUp = math.max(cfg.WindUp, 0.01)
	local strike = math.max(cfg.Strike, 0.01)
	local recover = math.max(cfg.Recover, 0.01)

	if t < windUp then
		local e = 1 - (1 - t / windUp) ^ 3 -- quick lift that eases into the top
		return lerpPose(state.From, WIND_UP, e), lerp(state.FromWeight, 1, e)
	end
	t -= windUp
	if t < strike then
		local e = (t / strike) ^ 2 -- speeds up into the hit
		return lerpPose(WIND_UP, CHOP, e), 1
	end
	t -= strike
	if t < recover then
		local u = t / recover
		local bounce = RECOIL * math.sin(math.min(u * 2, 1) * math.pi)
		return { Pitch = CHOP.Pitch + bounce, Roll = CHOP.Roll, Elbow = CHOP.Elbow }, 1 - smoothstep(0.25, 1, u)
	end
	return nil, 0
end

local function layer(joint: any, frame: CFrame, rotation: CFrame, weight: number)
	if not joint.Parent then
		return
	end
	local base: CFrame = written[joint] or joint.Transform
	written[joint] = base
	joint.Transform = base:Lerp(frame:Inverse() * rotation * frame, weight)
end

local function stop()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

-- Before the character's animations run: put back what they wrote last frame, so a joint no
-- animation is playing on doesn't keep the swing forever.
local function undo()
	for joint, before in written do
		if joint.Parent then
			joint.Transform = before
		end
	end
	table.clear(written)
	if next(active) == nil then
		stop()
	end
end

-- After the character's animations run: layer the swing on top.
local function apply()
	local now = os.clock()
	for character, state in active do
		local pose, weight = sample(state, now - state.Start)
		if not pose or not character.Parent then
			active[character] = nil
			continue
		end
		state.Last, state.LastWeight = pose, weight

		local arm = CFrame.Angles(math.rad(pose.Pitch), 0, 0) * CFrame.Angles(0, 0, math.rad(pose.Roll))
		layer(state.Shoulder, state.ShoulderFrame, arm, weight)
		if state.Elbow then
			layer(state.Elbow, state.ElbowFrame, CFrame.Angles(math.rad(pose.Elbow), 0, 0), weight)
		end
	end
end

local swingTracks: { [Animator]: AnimationTrack } = {}

-- This character's swing track, loaded on first use and kept until its Animator goes away.
local function getTrack(character: Model): AnimationTrack?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return nil
	end
	local track = swingTracks[animator]
	if not track then
		local animation = Instance.new("Animation")
		animation.AnimationId = TreesConfig.Swing.AnimationId
		local loaded = animator:LoadAnimation(animation)
		loaded.Priority = Enum.AnimationPriority.Action4
		swingTracks[animator] = loaded
		animator.Destroying:Once(function()
			swingTracks[animator] = nil
		end)
		track = loaded
	end
	return track
end

local function playCustomAnimation(character: Model)
	local track = getTrack(character)
	if not track then
		return
	end
	track:Play(0.05, 1, TreesConfig.Swing.Speed)
end

-- Load and cache this character's swing track ahead of the first swing, so SwingLength can
-- report the clip's real length by the time the cooldown asks for it.
function AxeSwing.Prepare(character: Model)
	if TreesConfig.Swing.Enabled and isCustomAnimation() then
		getTrack(character)
	end
end

-- Seconds one swing takes, at the speed it's actually played. AxeController adds the axe's
-- own cooldown on top of this, so a swing always plays out before the next one can start.
function AxeSwing.SwingLength(character: Model): number
	local cfg = TreesConfig.Swing
	if not cfg.Enabled then
		return 0
	end
	if not isCustomAnimation() then
		return math.max(cfg.WindUp, 0.01) + math.max(cfg.Strike, 0.01) + math.max(cfg.Recover, 0)
	end
	local speed = math.max(cfg.Speed, 0.01)
	local track = getTrack(character)
	-- Length stays 0 until the uploaded clip resolves, so the config value covers the first
	-- swing or two after joining.
	if track and track.Length > 0 then
		return track.Length / speed
	end
	return cfg.AnimationLength / speed
end

-- Swing this character's arm. isLocalPlayer: whether it's this device's own character (a
-- custom uploaded animation replicates by itself, so it only gets played for that one).
function AxeSwing.Play(character: Model, isLocalPlayer: boolean)
	if not TreesConfig.Swing.Enabled then
		return
	end
	if isCustomAnimation() then
		if isLocalPlayer then
			playCustomAnimation(character)
		end
		return
	end

	local shoulder = findJoint(character, SHOULDER_NAMES)
	if not shoulder then
		return
	end
	local elbow = findJoint(character, ELBOW_NAMES)

	-- swinging again before the last swing finished carries on from where the arm is
	local previous = active[character]
	active[character] = {
		Start = os.clock(),
		From = if previous then previous.Last else WIND_UP,
		FromWeight = if previous then previous.LastWeight else 0,
		Last = if previous then previous.Last else WIND_UP,
		LastWeight = if previous then previous.LastWeight else 0,
		Shoulder = shoulder,
		ShoulderFrame = jointFrame(shoulder),
		Elbow = elbow,
		ElbowFrame = if elbow then jointFrame(elbow) else CFrame.identity,
	}

	if #connections == 0 then
		table.insert(connections, RunService.PreAnimation:Connect(undo))
		table.insert(connections, RunService.PreSimulation:Connect(apply))
	end
end

return AxeSwing
