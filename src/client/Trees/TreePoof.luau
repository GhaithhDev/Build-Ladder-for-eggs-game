--!strict
--[[
	TreePoof

	Soft effects around a tree breaking or growing back, timed to TreeBounce's animations.
	Port of the mining system's Poof module.

	Breaking:
	  charge  a soft white glow builds up on the tree while it squishes and shivers
	  pop     the tree turns solid white; little puffs swirl out low around its base and a
	          burst of wood chips flies off
	  poof    the white tree spins down into nothing; each puff slows, drifts up, flattens
	          out like a settling cloud and melts away

	Growing back:
	  gather  little puffs spiral in toward the tree's base, getting pulled in and absorbed
	  pop     where they meet, the tree pops up with a soft fading glow and a tiny ring of puffs

	Everything is on this device only, nothing collides, and nothing is made for trees too far
	from the camera to see.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

--//Configs
local TreesConfig = require(ReplicatedStorage.Shared.Configs.TreesConfig)

--//Controllers
local TreeChips = require(script.Parent.TreeChips)

type Puff = {
	Part: BasePart,
	Gathering: boolean, -- spiralling in (growing back) rather than swirling out (breaking)
	Position: Vector3,
	Velocity: Vector3,
	Facing: CFrame, -- which way it's stretched
	Size: number,
	Age: number, -- negative while waiting its turn
	Life: number,
	-- spiralling in only
	Center: Vector3,
	Radius: number,
	Angle: number,
	Spin: number,
	Height: number,
}

type Look = {
	Color: Color3,
	Min: Vector3,
	Max: Vector3,
}

local EFFECT_DISTANCE = 300 -- studs from the camera past which effects aren't made at all
local PUFF_DRAG = 5
local PUFF_LIFT = 2 -- studs/s^2 of gentle float
local PUFF_EVAPORATE_LIFT = 7 -- extra float while a puff melts away
local PUFF_GROW_TIME = 0.12
local PUFF_MELT_PORTION = 0.55 -- the last 55% of a swirling puff's life is spent melting away
local PUFF_MAX_STRETCH = 0.7 -- how long a fast puff gets, stretched along where it's going
local PUFF_STAGGER = 0.07 -- seconds over which a ring of puffs appears, one after another
local GATHER_TURNS = 0.6 -- how far around a gathering puff travels on its way in
local CHIP_POWER = 1.25

local TreePoof = {}

--//Cache
local puffs: { Puff } = {}
local connection: RBXScriptConnection? = nil
local random = Random.new()

-- 0 -> 1 with a little overshoot at the end, like something popping into place.
local function easeOutBack(u: number): number
	local c1 = 1.70158
	local c3 = c1 + 1
	return 1 + c3 * (u - 1) ^ 3 + c1 * (u - 1) ^ 2
end

local function smoothstep(edge0: number, edge1: number, x: number): number
	local t = math.clamp((x - edge0) / (edge1 - edge0), 0, 1)
	return t * t * (3 - 2 * t)
end

local function isNearCamera(position: Vector3): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - position).Magnitude <= EFFECT_DISTANCE
end

-- What the tree looks like right now, for sizing and tinting puffs, or nil if it has nothing visible.
local function lookAt(tree: Instance): Look?
	local sample, min, max = TreeChips.Look(tree)
	if not sample then
		return nil
	end
	return { Color = sample.Color, Min = min, Max = max }
end

-- One puff's shape and see-through-ness this frame.
local function shapePuff(puff: Puff, diameter: number, flatten: number, fade: number, dt: number)
	local speed = puff.Velocity.Magnitude
	if speed > 0.5 then
		puff.Facing = CFrame.lookAt(Vector3.zero, puff.Velocity)
	end
	if flatten > 0 then
		puff.Facing = puff.Facing:Lerp(CFrame.identity, math.min(dt * 10 * flatten, 1)) -- settle upright
	end
	local stretch = 1 + math.min(speed / 14, 1) * PUFF_MAX_STRETCH
	local across = diameter / math.sqrt(stretch)
	local wide = 1 + 0.35 * flatten -- spreads out ...
	local tall = 1 - 0.45 * flatten -- ... and flattens, like a cloud settling
	puff.Part.Size = Vector3.new(across * wide, across * tall, diameter * stretch * wide)
	local base = math.clamp(TreesConfig.Break.PuffTransparency, 0, 1)
	puff.Part.Transparency = base + (1 - base) * fade
end

local function updateSwirl(puff: Puff, dt: number)
	local u = puff.Age / puff.Life
	local melt = smoothstep(1 - PUFF_MELT_PORTION, 1, u) -- 0 until it starts melting, 1 at the very end
	puff.Velocity = puff.Velocity * math.exp(-PUFF_DRAG * dt)
		+ Vector3.new(0, (PUFF_LIFT + PUFF_EVAPORATE_LIFT * melt) * dt, 0)
	puff.Position += puff.Velocity * dt

	local grow = easeOutBack(math.clamp(puff.Age / PUFF_GROW_TIME, 0, 1))
	local remaining = (1 - melt * melt) ^ 1.5 -- eases all the way down to nothing, no pop at the end
	shapePuff(puff, math.max(puff.Size * grow * remaining, 0.02), melt, melt ^ 0.8, dt)
end

local function updateGather(puff: Puff, dt: number)
	local u = puff.Age / puff.Life
	local pull = u * u -- slow at first, then pulled in faster and faster
	local angle = puff.Angle + puff.Spin * GATHER_TURNS * 2 * math.pi * u ^ 1.5
	local position = puff.Center
		+ Vector3.new(math.cos(angle), 0, math.sin(angle)) * puff.Radius * (1 - pull)
		+ Vector3.new(0, puff.Height * (1 - pull), 0)
	puff.Velocity = if dt > 0 then (position - puff.Position) / dt else Vector3.zero
	puff.Position = position

	local grow = easeOutBack(math.clamp(puff.Age / PUFF_GROW_TIME, 0, 1))
	local absorbed = smoothstep(0.4, 1, u)
	shapePuff(puff, math.max(puff.Size * grow * (1 - absorbed), 0.02), 0, smoothstep(0.5, 1, u), dt)
end

local function update(dt: number)
	dt = math.min(dt, 1 / 20)
	local parts: { BasePart } = {}
	local cframes: { CFrame } = {}

	for i = #puffs, 1, -1 do
		local puff = puffs[i]
		puff.Age += dt
		if puff.Age >= puff.Life then
			puff.Part:Destroy()
			table.remove(puffs, i)
			continue
		elseif puff.Age < 0 then
			continue -- still waiting its turn
		end

		if puff.Gathering then
			updateGather(puff, dt)
		else
			updateSwirl(puff, dt)
		end
		table.insert(parts, puff.Part)
		table.insert(cframes, CFrame.new(puff.Position) * puff.Facing)
	end

	if #parts > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
	if #puffs == 0 and connection then
		connection:Disconnect()
		connection = nil
	end
end

local function newPuffPart(color: Color3, position: Vector3): BasePart?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local part = Instance.new("Part")
	part.Name = "TreePuff"
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = Vector3.one * 0.02
	part.CFrame = CFrame.new(position)
	local mesh = Instance.new("SpecialMesh") -- a sphere that can be squished into an oval
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	part.Parent = camera
	return part
end

local function startLoop()
	if not connection then
		connection = RunService.Heartbeat:Connect(update)
	end
end

-- A ring of little puffs swirling out low around the tree's base.
local function spawnSwirl(look: Look, amount: number, sizeScale: number, speedScale: number)
	local count = math.floor(amount)
	if count <= 0 then
		return
	end
	local size = look.Max - look.Min
	local center = (look.Min + look.Max) / 2
	local width = math.min(size.X, size.Z)
	local baseSize = math.clamp(width * TreesConfig.Break.PuffSize, 0.35, 2) * sizeScale
	local speed = math.clamp(width / 4, 1, 3) ^ 0.5 * speedScale
	local color = Color3.new(1, 1, 1):Lerp(look.Color, 0.25) -- soft white with a hint of the tree
	local swirl = if random:NextNumber() < 0.5 then -1 else 1 -- the whole ring spins the same way

	for i = 1, count do
		local angle = (i / count) * 2 * math.pi + random:NextNumber(-0.3, 0.3)
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local around = Vector3.new(-out.Z, 0, out.X) * swirl
		local r = random:NextNumber()
		local diameter = baseSize * (0.45 + 0.85 * r * r) -- mostly small, the odd bigger one
		local start = Vector3.new(center.X, look.Min.Y + math.max(diameter * 0.45, size.Y * random:NextNumber(0.03, 0.2)), center.Z)
			+ out * width * random:NextNumber(0.3, 0.42)
		local part = newPuffPart(color, start)
		if not part then
			return
		end
		local velocity = (out * random:NextNumber(6, 11) + around * random:NextNumber(2.5, 4.5)) * speed
			+ Vector3.new(0, random:NextNumber(0.5, 2.5), 0)
		table.insert(puffs, {
			Part = part,
			Gathering = false,
			Position = start,
			Velocity = velocity,
			Facing = CFrame.lookAt(Vector3.zero, velocity),
			Size = diameter,
			Age = -random:NextNumber(0, PUFF_STAGGER),
			Life = random:NextNumber(0.6, 0.9),
			Center = center,
			Radius = 0,
			Angle = 0,
			Spin = 0,
			Height = 0,
		})
	end
	startLoop()
end

-- Little puffs spiralling in to the tree's base, all arriving right as duration ends.
local function spawnGather(look: Look, amount: number, duration: number)
	local count = math.floor(amount)
	if count <= 0 or duration <= 0.05 then
		return
	end
	local size = look.Max - look.Min
	local width = math.min(size.X, size.Z)
	local center = Vector3.new((look.Min.X + look.Max.X) / 2, look.Min.Y, (look.Min.Z + look.Max.Z) / 2)
	local baseSize = math.clamp(width * TreesConfig.Break.PuffSize, 0.35, 2)
	local color = Color3.new(1, 1, 1):Lerp(look.Color, 0.25)
	local spin = if random:NextNumber() < 0.5 then -1 else 1

	for i = 1, count do
		local angle = (i / count) * 2 * math.pi + random:NextNumber(-0.25, 0.25)
		local r = random:NextNumber()
		local diameter = baseSize * (0.5 + 0.7 * r * r)
		local radius = width * random:NextNumber(0.75, 1.0) + diameter
		local height = diameter * 0.5 + size.Y * random:NextNumber(0.05, 0.35)
		local start = center + Vector3.new(math.cos(angle) * radius, height, math.sin(angle) * radius)
		local part = newPuffPart(color, start)
		if not part then
			return
		end
		local wait = random:NextNumber(0, math.min(PUFF_STAGGER, duration * 0.3))
		table.insert(puffs, {
			Part = part,
			Gathering = true,
			Position = start,
			Velocity = Vector3.zero,
			Facing = CFrame.identity,
			Size = diameter,
			Age = -wait,
			Life = duration - wait, -- everyone arrives together
			Center = center,
			Radius = radius,
			Angle = angle,
			Spin = spin,
			Height = height,
		})
	end
	startLoop()
end

local function glow(tree: Instance, from: number, fadeTime: number)
	local camera = workspace.CurrentCamera
	if not camera or from >= 1 then
		return
	end
	local highlight = Instance.new("Highlight")
	highlight.Name = "TreeGlow"
	highlight.Adornee = tree
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.OutlineColor = Color3.new(1, 1, 1)
	highlight.FillTransparency = from
	highlight.OutlineTransparency = from
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = camera
	TweenService:Create(highlight, TweenInfo.new(fadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		FillTransparency = 1,
		OutlineTransparency = 1,
	}):Play()
	task.delay(fadeTime + 0.05, function()
		highlight:Destroy()
	end)
end

-- Play the break effects on a tree, starting now (when the last hit lands). direction
-- (optional) points from the swinger to the tree.
function TreePoof.Play(tree: Instance, direction: Vector3?)
	local camera = workspace.CurrentCamera
	local look = lookAt(tree)
	if not camera or not look or not isNearCamera((look.Min + look.Max) / 2) then
		return
	end
	local chargeEnd, _, duration = TreesConfig.BreakTimes()

	local highlight = Instance.new("Highlight")
	highlight.Name = "TreePoof"
	highlight.Adornee = tree
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.OutlineColor = Color3.new(1, 1, 1)
	highlight.FillTransparency = 1
	highlight.OutlineTransparency = 1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = camera
	TweenService:Create(highlight, TweenInfo.new(chargeEnd, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		FillTransparency = 0.45,
		OutlineTransparency = 0.2,
	}):Play()

	task.delay(chargeEnd, function()
		highlight.FillTransparency = 0
		highlight.OutlineTransparency = 0
		if not tree:IsDescendantOf(workspace) then
			return
		end
		local now = lookAt(tree) or look
		spawnSwirl(now, TreesConfig.Break.Puffs, 1, 1)
		TreeChips.Burst(tree, direction, TreesConfig.Break.Chips, CHIP_POWER)
	end)

	task.delay(duration + 0.05, function()
		highlight:Destroy()
	end)
end

-- Play the grow-back effects on a tree that just came back: puffs gather in for gatherTime,
-- then the tree pops up with a glow and a tiny ring of puffs. Call before TreeBounce.Appear,
-- while the tree is still its full size, so the puffs know how big it is.
function TreePoof.Appear(tree: Instance, gatherTime: number)
	local look = lookAt(tree)
	if not look or not isNearCamera((look.Min + look.Max) / 2) then
		return
	end
	local cfg = TreesConfig.Respawn
	spawnGather(look, cfg.Puffs, gatherTime)

	task.delay(gatherTime, function()
		if not tree:IsDescendantOf(workspace) then
			return
		end
		glow(tree, cfg.Glow, math.max(cfg.GrowTime, 0.05))
		spawnSwirl(look, cfg.PopPuffs, 0.7, 0.55)
	end)
end

return TreePoof
