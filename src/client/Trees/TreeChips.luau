--!strict
--[[
	TreeChips

	Little wood chips that pop off a tree when it drops a stage or breaks: they fly up and
	out, bounce on the ground once or twice, then shrink away. Coloured like the tree. Only
	on this device, and they never collide with anything. Port of the mining system's Chips.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local TreesConfig = require(ReplicatedStorage.Shared.Configs.TreesConfig)

type Chip = {
	Part: BasePart,
	Size: Vector3,
	Position: Vector3,
	Velocity: Vector3,
	Rotation: CFrame,
	Spin: Vector3,
	Floor: number,
	Grounded: boolean,
	Age: number,
	Life: number,
}

local GRAVITY = 80
local BOUNCINESS = 0.35
local GROUND_FRICTION = 7
local SHRINK_PORTION = 0.4 -- the last 40% of a chip's life is spent shrinking away
local EFFECT_DISTANCE = 300 -- studs from the camera past which chips aren't made at all

local TreeChips = {}

--//Cache
local chips: { Chip } = {}
local connection: RBXScriptConnection? = nil
local random = Random.new()

-- The tree's biggest visible part (for colour and material) and the box around its visible parts.
function TreeChips.Look(tree: Instance): (BasePart?, Vector3, Vector3)
	local sample: BasePart? = nil
	local biggest = 0
	local min = Vector3.one * math.huge
	local max = -min
	local candidates = tree:GetDescendants()
	table.insert(candidates, tree)
	for _, part in candidates do
		if not part:IsA("BasePart") or part.Transparency >= 1 then
			continue
		end
		local volume = part.Size.X * part.Size.Y * part.Size.Z
		if volume > biggest then
			sample, biggest = part, volume
		end
		local half = part.Size / 2
		min = min:Min(part.Position - half)
		max = max:Max(part.Position + half)
	end
	return sample, min, max
end

local function update(dt: number)
	dt = math.min(dt, 1 / 20)
	local parts: { BasePart } = {}
	local cframes: { CFrame } = {}

	for i = #chips, 1, -1 do
		local chip = chips[i]
		chip.Age += dt
		if chip.Age >= chip.Life then
			chip.Part:Destroy()
			table.remove(chips, i)
			continue
		end

		local half = math.min(chip.Size.X, chip.Size.Y, chip.Size.Z) / 2
		if chip.Grounded then
			local keep = math.max(1 - GROUND_FRICTION * dt, 0)
			chip.Velocity = Vector3.new(chip.Velocity.X * keep, 0, chip.Velocity.Z * keep)
			chip.Spin *= keep
		else
			chip.Velocity -= Vector3.new(0, GRAVITY * dt, 0)
		end
		chip.Position += chip.Velocity * dt

		if not chip.Grounded and chip.Position.Y - half < chip.Floor and chip.Velocity.Y < 0 then
			chip.Position = Vector3.new(chip.Position.X, chip.Floor + half, chip.Position.Z)
			local up = -chip.Velocity.Y * BOUNCINESS
			chip.Velocity = Vector3.new(chip.Velocity.X * 0.6, up, chip.Velocity.Z * 0.6)
			chip.Spin *= 0.5
			chip.Grounded = up < 3
		end

		chip.Rotation *= CFrame.Angles(chip.Spin.X * dt, chip.Spin.Y * dt, chip.Spin.Z * dt)
		local remaining = (chip.Life - chip.Age) / (chip.Life * SHRINK_PORTION)
		if remaining < 1 then
			chip.Part.Size = chip.Size * math.max(remaining, 0.01)
		end

		table.insert(parts, chip.Part)
		table.insert(cframes, CFrame.new(chip.Position) * chip.Rotation)
	end

	if #parts > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
	if #chips == 0 and connection then
		connection:Disconnect()
		connection = nil
	end
end

-- Pop chips off a tree. direction (optional) points from the swinger to the tree; chips fly
-- mostly that way, away from the swinger. count defaults to TreesConfig.StageSwap.Chips;
-- power scales how hard they fly.
function TreeChips.Burst(tree: Instance, direction: Vector3?, count: number?, power: number?)
	local cfg = TreesConfig.StageSwap
	local amount = math.floor(count or cfg.Chips)
	local strength = power or 1
	if amount <= 0 then
		return
	end
	local sample, min, max = TreeChips.Look(tree)
	local camera = workspace.CurrentCamera
	if not sample or not camera then
		return
	end

	local size = max - min
	local center = (min + max) / 2
	if (camera.CFrame.Position - center).Magnitude > EFFECT_DISTANCE then
		return -- too far away to see
	end
	local width = math.min(size.X, size.Z)
	local chipSize = math.clamp((size.X + size.Z) / 2 * cfg.ChipSize, 0.2, 1.2)
	local away = if direction then Vector3.new(direction.X, 0, direction.Z) else Vector3.zero
	away = if away.Magnitude > 1e-3 then away.Unit else Vector3.zero

	local ignore: { Instance } = { tree, camera }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore

	for _ = 1, amount do
		local angle = random:NextNumber(0, 2 * math.pi)
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle)) + away * 0.9
		out = if out.Magnitude > 1e-3 then out.Unit else Vector3.xAxis

		local start = Vector3.new(center.X, min.Y + size.Y * random:NextNumber(0.55, 0.9), center.Z)
			+ out * width * random:NextNumber(0.15, 0.35)
		local dims = Vector3.new(random:NextNumber(0.7, 1.2), random:NextNumber(0.55, 0.9), random:NextNumber(0.7, 1.2))
			* chipSize

		local part: BasePart = Instance.new("Part")
		part.Name = "WoodChip"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = sample.Material
		part.Color = sample.Color:Lerp(
			if random:NextNumber() < 0.5 then Color3.new(1, 1, 1) else Color3.new(0, 0, 0),
			random:NextNumber(0.03, 0.15)
		)
		part.Size = dims
		part.CFrame = CFrame.new(start)
		part.Parent = camera

		local ground = workspace:Raycast(start, Vector3.new(0, -(size.Y + 40), 0), params)
		table.insert(chips, {
			Part = part,
			Size = dims,
			Position = start,
			Velocity = (out * random:NextNumber(6, 13) + Vector3.new(0, random:NextNumber(14, 22), 0)) * strength,
			Rotation = CFrame.Angles(random:NextNumber(0, 6.28), random:NextNumber(0, 6.28), random:NextNumber(0, 6.28)),
			Spin = Vector3.new(random:NextNumber(-14, 14), random:NextNumber(-14, 14), random:NextNumber(-14, 14)),
			Floor = if ground then ground.Position.Y else min.Y,
			Grounded = false,
			Age = 0,
			Life = random:NextNumber(0.9, 1.3),
		})
	end

	if not connection then
		connection = RunService.Heartbeat:Connect(update)
	end
end

return TreeChips
