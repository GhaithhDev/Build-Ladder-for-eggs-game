--!strict
--[[
	TreeBounce

	How trees move on this device. Port of the mining system's Bounce module.

	Hit: the tree squishes down, leans away from the hit, then wobbles back on damped springs.
	Shrink: it swells up for a moment, then pops down to its new size with a springy
	overshoot and a little twist that wobbles out. (Unused by trees - stage swaps replace
	the model instead - but kept intact.)
	Break: it squishes and shivers, stretches up big, then spins down into nothing and stays
	hidden until TreeController destroys it.
	Appear: a tree that just came back (or a freshly swapped-in stage) stays hidden for a
	moment, then grows up from nothing, stretched tall with a little twist, overshoots its
	size and wobbles into place.

	It always stays planted on its original base. A tree at full size snaps back to its exact
	built CFrame and Size when it settles.

	Trees are client-only clones, so every part here is ours to move. Only Anchored parts are
	moved. Old-style SpecialMesh (FileMesh) parts are scaled through the mesh too.

	While a tree breaks or grows in it doesn't collide on this device, so it never shoves a
	player standing next to it; and while it's hidden, anything glowing on it (lights,
	particles, beams, trails, fire, billboard and surface GUIs) is switched off here too.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local TreesConfig = require(ReplicatedStorage.Shared.Configs.TreesConfig)

type MeshRecord = {
	Mesh: SpecialMesh,
	Scale: Vector3,
	Offset: Vector3,
}

type TreeState = {
	Tree: Instance,
	Parts: { BasePart },
	RestCFrames: { CFrame }, -- as built, full size
	RestSizes: { Vector3 },
	Meshes: { [BasePart]: MeshRecord },
	Ghosted: { [BasePart]: boolean }, -- parts we switched collision off on -> their own CanCollide
	Extras: { [Instance]: boolean }, -- lights/effects/GUIs we switched off -> their own Enabled
	Base: Vector3, -- bottom centre, the point the tree squashes, leans, twists and shrinks around
	Scale: number, -- size shown right now, as a fraction of the built size
	Shrinking: boolean,
	ShrinkFrom: number,
	ShrinkTo: number,
	ShrinkTime: number,
	Squash: number,
	SquashVelocity: number,
	Tilt: Vector3, -- horizontal, points where the top leans; length = angle in radians
	TiltVelocity: Vector3,
	Twist: number, -- radians around the vertical axis
	TwistVelocity: number,
	Appearing: boolean,
	AppearTime: number,
	AppearDelay: number, -- seconds it stays hidden before growing
	AppearKicked: boolean,
	Breaking: boolean,
	BreakFrom: number,
	BreakTime: number,
	Gone: boolean, -- finished breaking: hidden
	Awake: boolean,
	Connections: { RBXScriptConnection },
}

local MAX_STEP = 1 / 240
local MAX_SPRING_DT = 1 / 15 -- springs step at most this far in one frame (keeps them stable)
local MAX_TIMER_DT = 0.5 -- animation timers follow real time, up to a big hitch
local MAX_SQUASH = 0.45
local MAX_TILT = math.rad(25)
local MAX_TWIST = math.rad(60)
local FIND_TOLERANCE = 0.5 -- studs: how close a built position has to be to count as the same part
local EXTRA_CLASSES = { "Light", "ParticleEmitter", "Beam", "Trail", "Fire", "Smoke", "Sparkles", "BillboardGui", "SurfaceGui" }

local TreeBounce = {}

--//Cache
local states: { [Instance]: TreeState } = {}
-- every part being tracked -> where it was built (weak keys: never keeps a deleted part alive)
local builtAt: { [BasePart]: CFrame } = setmetatable({}, { __mode = "k" }) :: any
local connection: RBXScriptConnection? = nil

local function isExtra(instance: Instance): boolean
	for _, class in EXTRA_CLASSES do
		if instance:IsA(class) then
			return true
		end
	end
	return false
end

local function fileMesh(part: BasePart): SpecialMesh?
	local mesh = part:FindFirstChildOfClass("SpecialMesh")
	if mesh and mesh.MeshType == Enum.MeshType.FileMesh then
		return mesh
	end
	return nil
end

-- Collision off (while breaking / growing in) or back to each part's own setting.
local function ghostPart(state: TreeState, part: BasePart)
	if state.Ghosted[part] == nil then
		state.Ghosted[part] = part.CanCollide
		part.CanCollide = false
	end
end

local function unghostPart(state: TreeState, part: BasePart)
	local own = state.Ghosted[part]
	if own ~= nil then
		part.CanCollide = own
		state.Ghosted[part] = nil
	end
end

local function setGhost(state: TreeState, on: boolean)
	for _, part in state.Parts do
		if on then
			ghostPart(state, part)
		else
			unghostPart(state, part)
		end
	end
end

local function hideExtra(state: TreeState, extra: Instance)
	if state.Extras[extra] == nil then
		local e = extra :: any
		state.Extras[extra] = e.Enabled
		e.Enabled = false
	end
end

local function setExtrasHidden(state: TreeState, hidden: boolean)
	if hidden then
		for _, descendant in state.Tree:GetDescendants() do
			if isExtra(descendant) then
				hideExtra(state, descendant)
			end
		end
	else
		for extra, own in state.Extras do
			(extra :: any).Enabled = own
		end
		table.clear(state.Extras)
	end
end

local function isGhostTime(state: TreeState): boolean
	return state.Breaking or state.Gone or state.Appearing
end

local function isHiddenNow(state: TreeState): boolean
	return state.Gone or (state.Appearing and state.AppearTime < state.AppearDelay)
end

local function addPart(state: TreeState, part: BasePart)
	if table.find(state.Parts, part) then
		return
	end
	table.insert(state.Parts, part)
	table.insert(state.RestCFrames, part.CFrame)
	table.insert(state.RestSizes, part.Size)
	builtAt[part] = part.CFrame
	local mesh = fileMesh(part)
	if mesh then
		state.Meshes[part] = { Mesh = mesh, Scale = mesh.Scale, Offset = mesh.Offset }
	end
	if isGhostTime(state) then
		ghostPart(state, part)
	end
end

-- Put one part back exactly as built.
local function restorePart(state: TreeState, index: number)
	local part = state.Parts[index]
	part.Size = state.RestSizes[index]
	part.CFrame = state.RestCFrames[index]
	part.LocalTransparencyModifier = 0
	unghostPart(state, part)
	local record = state.Meshes[part]
	if record then
		record.Mesh.Scale = record.Scale
		record.Mesh.Offset = record.Offset
	end
end

local function removePart(state: TreeState, part: BasePart)
	local index = table.find(state.Parts, part)
	if not index then
		return
	end
	restorePart(state, index) -- in case it's moving somewhere else rather than going away
	table.remove(state.Parts, index)
	table.remove(state.RestCFrames, index)
	table.remove(state.RestSizes, index)
	state.Meshes[part] = nil
	builtAt[part] = nil
end

-- Bottom centre of everything as built.
local function findBase(state: TreeState)
	if #state.Parts == 0 then
		return
	end
	local min = Vector3.one * math.huge
	local max = -min
	for i, cf in state.RestCFrames do
		local size = state.RestSizes[i]
		local half = Vector3.new(
			math.abs(cf.XVector.X) * size.X + math.abs(cf.YVector.X) * size.Y + math.abs(cf.ZVector.X) * size.Z,
			math.abs(cf.XVector.Y) * size.X + math.abs(cf.YVector.Y) * size.Y + math.abs(cf.ZVector.Y) * size.Z,
			math.abs(cf.XVector.Z) * size.X + math.abs(cf.YVector.Z) * size.Y + math.abs(cf.ZVector.Z) * size.Z
		) / 2
		min = min:Min(cf.Position - half)
		max = max:Max(cf.Position + half)
	end
	state.Base = Vector3.new((min.X + max.X) / 2, min.Y, (min.Z + max.Z) / 2)
end

-- How long a part's own axis becomes when the tree is scaled horizontally by h and vertically by v.
local function stretch(axis: Vector3, h: number, v: number): number
	return math.sqrt((axis.X * axis.X + axis.Z * axis.Z) * h * h + axis.Y * axis.Y * v * v)
end

local function pose(state: TreeState, scale: number, squashAmount: number, twist: number)
	if #state.Parts == 0 then
		return
	end
	local squash = math.clamp(squashAmount, -MAX_SQUASH, MAX_SQUASH)
	local v = scale * (1 - squash)
	local h = scale * (1 + squash * 0.5) -- bulge out a little while squashed, thin out while stretched

	local tilt = state.Tilt
	local angle = math.min(tilt.Magnitude, MAX_TILT)
	local lean = if angle > 1e-5 then CFrame.fromAxisAngle(Vector3.yAxis:Cross(tilt.Unit), angle) else CFrame.identity
	local turn = lean * CFrame.Angles(0, twist, 0)

	local cframes: { CFrame } = table.create(#state.Parts)
	for i, part in state.Parts do
		local rest = state.RestCFrames[i]
		local size = state.RestSizes[i]
		local offset = rest.Position - state.Base
		local moved = turn:VectorToWorldSpace(Vector3.new(offset.X * h, offset.Y * v, offset.Z * h))
		cframes[i] = CFrame.new(state.Base + moved) * turn * rest.Rotation
		local factor = Vector3.new(stretch(rest.XVector, h, v), stretch(rest.YVector, h, v), stretch(rest.ZVector, h, v))
		part.Size = size * factor
		local record = state.Meshes[part]
		if record then
			record.Mesh.Scale = record.Scale * factor
			record.Mesh.Offset = record.Offset * factor
		end
	end
	workspace:BulkMoveTo(state.Parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

local function restore(state: TreeState)
	for i in state.Parts do
		restorePart(state, i)
	end
	setExtrasHidden(state, false)
end

local function drop(tree: Instance)
	local state = states[tree]
	if not state then
		return
	end
	states[tree] = nil
	for _, part in state.Parts do
		builtAt[part] = nil
	end
	for _, c in state.Connections do
		c:Disconnect()
	end
end

-- Done breaking: collapsed to nothing, and hidden (decals, lights and all) until it's removed.
local function vanish(state: TreeState)
	state.Breaking = false
	state.Appearing = false
	state.Shrinking = false
	state.Gone = true
	state.Awake = false
	state.Scale = 0
	setGhost(state, true)
	pose(state, 0, 0, 0)
	for _, part in state.Parts do
		part.LocalTransparencyModifier = 1
	end
	setExtrasHidden(state, true)
end

-- Growing in is over (or was cut short): collide and glow like normal again.
local function endAppear(state: TreeState)
	state.Appearing = false
	setGhost(state, false)
	setExtrasHidden(state, false)
end

-- Everything has come to rest: hold the size, or go back to exactly as built.
local function settle(tree: Instance, state: TreeState)
	state.Awake = false
	state.Squash, state.SquashVelocity = 0, 0
	state.Tilt, state.TiltVelocity = Vector3.zero, Vector3.zero
	state.Twist, state.TwistVelocity = 0, 0
	if math.abs(state.Scale - 1) < 1e-4 then
		restore(state)
		drop(tree)
	else
		pose(state, state.Scale, 0, 0)
	end
end

-- A part came or went while the tree is resting: show everything in its current look again.
local function refresh(tree: Instance, state: TreeState)
	if state.Awake then
		return -- the next frame poses it anyway
	elseif state.Gone then
		vanish(state)
	else
		settle(tree, state)
	end
end

local function capture(tree: Instance, allowEmpty: boolean): TreeState?
	local state: TreeState = {
		Tree = tree,
		Parts = {},
		RestCFrames = {},
		RestSizes = {},
		Meshes = {},
		Ghosted = {},
		Extras = {},
		Base = Vector3.zero,
		Scale = 1,
		Shrinking = false,
		ShrinkFrom = 1,
		ShrinkTo = 1,
		ShrinkTime = 0,
		Squash = 0,
		SquashVelocity = 0,
		Tilt = Vector3.zero,
		TiltVelocity = Vector3.zero,
		Twist = 0,
		TwistVelocity = 0,
		Appearing = false,
		AppearTime = 0,
		AppearDelay = 0,
		AppearKicked = true,
		Breaking = false,
		BreakFrom = 1,
		BreakTime = 0,
		Gone = false,
		Awake = false,
		Connections = {},
	}
	if tree:IsA("BasePart") and tree.Anchored then
		addPart(state, tree)
	end
	for _, descendant in tree:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Anchored then
			addPart(state, descendant)
		end
	end
	if #state.Parts == 0 and not allowEmpty then
		return nil
	end
	findBase(state)

	table.insert(
		state.Connections,
		tree.AncestryChanged:Connect(function()
			if states[tree] == state and not tree:IsDescendantOf(workspace) then
				if tree.Parent then
					restore(state) -- moved somewhere else by another script: leave it as built
				end
				drop(tree) -- broken, streamed out, or deleted
			end
		end)
	)
	table.insert(
		state.Connections,
		tree.DescendantAdded:Connect(function(descendant)
			if states[tree] ~= state then
				return
			end
			if descendant:IsA("BasePart") and descendant.Anchored then
				addPart(state, descendant)
				findBase(state)
				refresh(tree, state)
			elseif descendant:IsA("SpecialMesh") then
				local part = descendant.Parent
				local index = if part and part:IsA("BasePart") then table.find(state.Parts, part) else nil
				if part and part:IsA("BasePart") and index then
					restorePart(state, index)
					local mesh = fileMesh(part)
					if mesh then
						state.Meshes[part] = { Mesh = mesh, Scale = mesh.Scale, Offset = mesh.Offset }
					end
					if isGhostTime(state) then
						ghostPart(state, part)
					end
					refresh(tree, state)
				end
			elseif isHiddenNow(state) and isExtra(descendant) then
				hideExtra(state, descendant)
			end
		end)
	)
	table.insert(
		state.Connections,
		tree.DescendantRemoving:Connect(function(descendant)
			if states[tree] ~= state then
				return
			end
			if descendant:IsA("BasePart") then
				removePart(state, descendant)
				findBase(state)
			elseif state.Extras[descendant] ~= nil then
				(descendant :: any).Enabled = state.Extras[descendant]
				state.Extras[descendant] = nil
			end
		end)
	)

	states[tree] = state
	return state
end

local function angularFrequency(): number
	return 2 * math.pi * math.max(TreesConfig.Bounce.Frequency, 0.1)
end

local function damping(): number
	return math.clamp(TreesConfig.Bounce.Damping, 0.05, 0.95)
end

-- The highest point a spring at rest reaches after being kicked with speed 1, times omega.
-- Dividing by this makes Squash = 0.14 really peak at 14%.
local function peakGain(zeta: number): number
	local ratio = math.sqrt(1 - zeta * zeta)
	local phase = math.atan2(ratio, zeta)
	return math.exp(-zeta * phase / ratio) * math.sin(phase) / ratio
end

local function kickStrength(): number
	return angularFrequency() / peakGain(damping())
end

-- Size during a shrink: swell up, then pop down past the new size and wobble into it.
local function shrinkCurve(state: TreeState): (number, boolean)
	local cfg = TreesConfig.StageSwap
	local puffTime = math.max(cfg.PuffTime, 0.01)
	local settleTime = math.max(cfg.SettleTime, 0.01)
	local peak = state.ShrinkFrom * (1 + cfg.Puff)
	local t = state.ShrinkTime

	if t < puffTime then
		local e = 1 - (1 - t / puffTime) ^ 2
		return state.ShrinkFrom + (peak - state.ShrinkFrom) * e, false
	end
	local u = (t - puffTime) / settleTime
	if u >= 1 then
		return state.ShrinkTo, true
	end
	local wobble = math.exp(-4 * u) * math.cos(3 * math.pi * u) * (1 - u)
	return state.ShrinkTo + (peak - state.ShrinkTo) * wobble, false
end

-- Size while growing in: hidden for AppearDelay, then up from nothing, past full size,
-- and wobbling into it.
local function appearCurve(state: TreeState): (number, boolean)
	local t = state.AppearTime - state.AppearDelay
	if t <= 0 then
		return 0, false
	end
	local u = t / math.max(TreesConfig.Respawn.GrowTime, 0.05)
	if u >= 1 then
		return 1, true
	end
	return 1 - math.exp(-4 * u) * math.cos(3 * math.pi * u) * (1 - u), false
end

-- Size, squash and twist during a break, and whether it's over.
local function breakCurve(state: TreeState): (number, number, number, boolean)
	local chargeEnd, popEnd, duration = TreesConfig.BreakTimes()
	local t = state.BreakTime
	local from = state.BreakFrom

	if t < chargeEnd then
		-- squish down and shiver, like it's about to burst
		local u = t / chargeEnd
		local squash = 0.3 * (1 - (1 - u) ^ 2)
		local shiver = math.rad(6) * math.sin(t * 2 * math.pi * 16) * math.sin(math.pi * u)
		return from, squash, shiver, false
	elseif t < popEnd then
		-- stretch up tall and swell
		local e = 1 - (1 - (t - chargeEnd) / (popEnd - chargeEnd)) ^ 3
		return from * (1 + 0.3 * e), 0.3 + (-0.25 - 0.3) * e, 0, false
	elseif t < duration then
		-- spin down into nothing, faster and faster
		local e = ((t - popEnd) / (duration - popEnd)) ^ 2
		return from * 1.3 * (1 - e), -0.25 * (1 - e), math.rad(TreesConfig.Break.Spin) * e, false
	end
	return 0, 0, 0, true
end

local function update(frameDt: number)
	local dt = math.min(frameDt, MAX_SPRING_DT)
	local timerDt = math.min(frameDt, MAX_TIMER_DT) -- so a slow device doesn't fall behind
	local omega = angularFrequency()
	local stiffness = omega * omega
	local friction = 2 * damping() * omega
	local steps = math.ceil(dt / MAX_STEP)
	local h = dt / steps
	local anyAwake = false

	for tree, state in states do
		if not state.Awake then
			continue
		end
		-- parts deleted without us hearing about it yet (deferred events)
		for i = #state.Parts, 1, -1 do
			if not state.Parts[i].Parent then
				removePart(state, state.Parts[i])
			end
		end
		if #state.Parts == 0 then
			if not tree:IsDescendantOf(workspace) then
				drop(tree)
				continue
			elseif not (state.Breaking or state.Appearing or state.Shrinking) then
				state.Awake = false -- nothing to move until parts come back
				continue
			end
		end

		for _ = 1, steps do
			state.SquashVelocity += (-stiffness * state.Squash - friction * state.SquashVelocity) * h
			state.Squash += state.SquashVelocity * h
			state.TiltVelocity += (state.Tilt * -stiffness - state.TiltVelocity * friction) * h
			state.Tilt += state.TiltVelocity * h
			state.TwistVelocity += (-stiffness * state.Twist - friction * state.TwistVelocity) * h
			state.Twist += state.TwistVelocity * h
		end

		if state.Breaking then
			state.BreakTime += timerDt
			local scale, squash, twist, done = breakCurve(state)
			if done then
				vanish(state)
			else
				pose(state, scale, squash + state.Squash, twist + state.Twist)
				anyAwake = true
			end
			continue
		end

		if state.Appearing then
			local wasHidden = state.AppearTime < state.AppearDelay
			state.AppearTime += timerDt
			if wasHidden and state.AppearTime >= state.AppearDelay then
				setExtrasHidden(state, false) -- visible from here on
			end
			if not state.AppearKicked and state.AppearTime >= state.AppearDelay then
				-- pops up stretched tall, with a little twist
				state.AppearKicked = true
				local kick = kickStrength()
				state.SquashVelocity -= TreesConfig.Bounce.Squash * kick
				local spin = if math.random() < 0.5 then -1 else 1
				state.TwistVelocity += spin * math.rad(TreesConfig.Respawn.Twist) * kick
			end
			local scale, done = appearCurve(state)
			state.Scale = scale
			if done then
				endAppear(state)
			end
		end

		if state.Shrinking then
			state.ShrinkTime += timerDt
			local scale, done = shrinkCurve(state)
			state.Scale = scale
			state.Shrinking = not done
		end

		local springsDone = math.abs(state.Squash) < 1e-3
			and math.abs(state.SquashVelocity) < 1e-2
			and state.Tilt.Magnitude < 1e-3
			and state.TiltVelocity.Magnitude < 1e-2
			and math.abs(state.Twist) < 1e-3
			and math.abs(state.TwistVelocity) < 1e-2
		if springsDone and not state.Shrinking and not state.Appearing then
			settle(tree, state)
		else
			pose(state, state.Scale, state.Squash, math.clamp(state.Twist, -MAX_TWIST, MAX_TWIST))
			anyAwake = true
		end
	end

	if not anyAwake and connection then
		connection:Disconnect()
		connection = nil
	end
end

local function wake(state: TreeState)
	state.Awake = true
	if not connection then
		connection = RunService.Heartbeat:Connect(update)
	end
end

-- Kick a tree. direction points from the swinger towards the tree; the tree leans that way.
-- Returns false when the tree has no Anchored parts to move.
function TreeBounce.Hit(tree: Instance, direction: Vector3): boolean
	if not TreesConfig.Bounce.Enabled then
		return true
	end
	local state = states[tree] or capture(tree, false)
	if not state or #state.Parts == 0 then
		return false
	elseif state.Gone then
		return true
	end

	local kick = kickStrength()
	state.SquashVelocity += TreesConfig.Bounce.Squash * kick
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude > 1e-3 then
		state.TiltVelocity += flat.Unit * math.rad(TreesConfig.Bounce.Tilt) * kick
	end
	wake(state)
	return true
end

-- Show a tree at a size straight away, no animation.
function TreeBounce.SetScale(tree: Instance, scale: number)
	local existing = states[tree]
	if not existing and math.abs(scale - 1) < 1e-4 then
		return -- already exactly as built
	end
	local state = existing or capture(tree, true)
	if not state or state.Breaking or state.Gone then
		return
	end
	state.Shrinking = false
	if state.Appearing then
		endAppear(state)
	end
	state.Scale = scale
	if not state.Awake then
		settle(tree, state)
	end
end

-- Animate a tree down to a new size (a fraction of its built size).
function TreeBounce.Shrink(tree: Instance, scale: number): boolean
	if not TreesConfig.StageSwap.Enabled then
		TreeBounce.SetScale(tree, scale)
		return true
	end
	local state = states[tree] or capture(tree, true)
	if not state then
		return false
	elseif state.Breaking or state.Gone then
		return true
	end

	if state.Appearing then
		endAppear(state)
	end
	state.Shrinking = true
	state.ShrinkFrom = state.Scale
	state.ShrinkTo = scale
	state.ShrinkTime = 0
	local spin = if math.random() < 0.5 then -1 else 1
	state.TwistVelocity += spin * math.rad(TreesConfig.StageSwap.Twist) * kickStrength()
	wake(state)
	return true
end

-- Play the break: squish and shiver, pop up big, spin down into nothing, then stay hidden.
function TreeBounce.Break(tree: Instance): boolean
	local state = states[tree] or capture(tree, true)
	if not state then
		return false
	elseif state.Breaking or state.Gone then
		return true
	end
	state.Breaking = true
	state.BreakTime = 0
	state.BreakFrom = state.Scale
	state.Shrinking = false
	state.Appearing = false
	setGhost(state, true) -- it swells up big: don't shove anyone standing next to it
	wake(state)
	return true
end

-- Grow a tree that just came in: hidden for delay seconds, then up from nothing.
function TreeBounce.Appear(tree: Instance, delay: number?): boolean
	local state = states[tree] or capture(tree, true)
	if not state then
		return false
	end
	state.Gone, state.Breaking, state.Shrinking = false, false, false
	state.Appearing = true
	state.AppearTime = 0
	state.AppearDelay = math.max(delay or 0, 0)
	state.AppearKicked = false
	state.Scale = 0
	for _, part in state.Parts do
		part.LocalTransparencyModifier = 0
	end
	setGhost(state, true) -- it grows past full size: don't shove anyone standing next to it
	if state.AppearDelay > 0 then
		setExtrasHidden(state, true)
	end
	pose(state, 0, 0, 0) -- hidden this very frame, before it's drawn at full size
	wake(state)
	return true
end

-- Hide a broken tree straight away.
function TreeBounce.Hide(tree: Instance)
	local state = states[tree] or capture(tree, true)
	if state and not state.Gone then
		vanish(state)
	end
end

-- Whether a tree is hidden or on its way out on this device (breaking, broken, or not grown
-- in yet), so it shouldn't be aimed at.
function TreeBounce.IsHidden(tree: Instance): boolean
	local state = states[tree]
	return state ~= nil and (state.Breaking or isHiddenNow(state))
end

-- Where a part was built (its live position is off while it wobbles).
function TreeBounce.RestPosition(part: BasePart): Vector3
	local built = builtAt[part]
	return if built then built.Position else part.Position
end

-- A tracked (bouncing, breaking or growing) part that was built at this point, if any.
function TreeBounce.FindPartBuiltAt(point: Vector3): BasePart?
	local best: BasePart? = nil
	local bestDistance = FIND_TOLERANCE
	for part, built in builtAt do
		local distance = (built.Position - point).Magnitude
		if distance < bestDistance and part.Parent then
			best, bestDistance = part, distance
		end
	end
	return best
end

return TreeBounce
