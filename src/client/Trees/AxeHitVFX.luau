--!strict
--[[
	AxeHitVFX

	The particle burst for a landed axe swing: a clone of the
	ReplicatedStorage.Shared.Assets.VFX.AxeHit Attachment, hung on an invisible marker part
	(PartUtils) created at the burst position, with its up-axis (the emitters' "Top")
	pointing along the given normal, spun a random amount about that axis so no two hits
	look the same. The marker part is the attachment's host and dies with it. Every
	ParticleEmitter under it bursts its EmitCount attribute after its EmitDelay attribute
	(seconds), the same convention the event VFX use - scaled by how big the hit was
	(TreesConfig.HitVFX.Scale) with a little jitter, and tinted by the held axe's rarity
	gradient (Assets.Gradients). The clone is thrown away once the longest-lived particle
	is gone.

	Only on this device, like the rest of the tree effects: trees are local clones, so
	other players' relayed swings show the arm animation only.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local TreesConfig = require(ReplicatedStorage.Shared.Configs.TreesConfig)

--//Packages
local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)
local PartUtils = require(ReplicatedStorage.Shared.Packages.PartUtils)

local ASSET_PATH = { "VFX", "AxeHit" } -- under ReplicatedStorage.Shared.Assets
local HOST_NAME = "AxeHitVFX" -- the marker part the burst hangs on
local GRADIENTS_FOLDER = "Gradients" -- under ReplicatedStorage.Shared.Assets, one UIGradient per rarity
local DEFAULT_EMIT_COUNT = 10 -- for an emitter with no EmitCount attribute
local REMOVE_SLACK = 0.1 -- extra seconds after the last particle can have died before the clone goes
local NO_TINT_ATTRIBUTE = "NoTint"

type Tint = { From: Color3, To: Color3 } -- the gradient's first and last colour

local AxeHitVFX = {}

--//Cache
local template: Attachment? = nil
local lifetime = 0 -- seconds from Play until every emitter's last particle is gone
local tints: { [string]: Tint | false } = {} -- by rarity; false = no usable gradient (already warned)
local random = Random.new()

local function EmitCountOf(emitter: ParticleEmitter): number
	local count = emitter:GetAttribute("EmitCount")
	return if typeof(count) == "number" then count else DEFAULT_EMIT_COUNT
end

local function EmitDelayOf(emitter: ParticleEmitter): number
	local delay = emitter:GetAttribute("EmitDelay")
	return if typeof(delay) == "number" then math.max(delay, 0) else 0
end

-- Walks ASSET_PATH down from Shared.Assets, waiting as long as it takes: these
-- assets are in the Rojo project, so a segment that isn't here yet is replicating
-- rather than absent, and the 10s bound this used to carry cost a slow join its
-- axe hit VFX for the whole session.
local function ResolveTemplate(): Attachment?
	local assets = InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets" }, "AxeHitVFX")
	local instance = InstanceUtils.AwaitPath(assets, ASSET_PATH, "AxeHitVFX")
	if not instance:IsA("Attachment") then
		warn(`[Trees] Shared.Assets.{table.concat(ASSET_PATH, ".")} is a {instance.ClassName}, not an Attachment - no axe hit VFX`)
		return nil
	end
	return instance
end

-- The rarity gradient's first and last colour, or nil (warned once) if there's no such
-- UIGradient under Shared.Assets.Gradients.
local function TintFor(rarity: string): Tint?
	local cached = tints[rarity]
	if cached ~= nil then
		return cached or nil
	end

	local assets = ReplicatedStorage:FindFirstChild("Shared") and ReplicatedStorage.Shared:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild(GRADIENTS_FOLDER)
	local gradient = folder and folder:FindFirstChild(rarity)
	if not (gradient and gradient:IsA("UIGradient")) then
		warn(`[Trees] no UIGradient named "{rarity}" under Shared.Assets.{GRADIENTS_FOLDER} - axe hit VFX untinted`)
		tints[rarity] = false
		return nil
	end

	local keypoints = gradient.Color.Keypoints
	local tint: Tint = { From = keypoints[1].Value, To = keypoints[#keypoints].Value }
	tints[rarity] = tint
	return tint
end

-- Multiplies an emitter's own colours by the tint: bright at birth, drifting Fade of the
-- way toward the gradient's darker end by the time the particle dies.
local function ApplyTint(emitter: ParticleEmitter, tint: Tint)
	local fade = math.clamp(TreesConfig.HitVFX.Tint.Fade, 0, 1)
	local keypoints: { ColorSequenceKeypoint } = {}
	for _, keypoint in emitter.Color.Keypoints do
		local shade = tint.From:Lerp(tint.To, fade * keypoint.Time)
		local own = keypoint.Value
		table.insert(keypoints, ColorSequenceKeypoint.new(keypoint.Time, Color3.new(own.R * shade.R, own.G * shade.G, own.B * shade.B)))
	end
	emitter.Color = ColorSequence.new(keypoints)
end

function AxeHitVFX.Start()
	if template then
		return
	end
	-- Spawned so a slow-replicating asset never holds up the axe itself; Play just
	-- does nothing until the template is in.
	task.spawn(function()
		local found = ResolveTemplate()
		if not found then
			return
		end
		local longest = 0
		for _, emitter in found:GetDescendants() do
			if emitter:IsA("ParticleEmitter") then
				longest = math.max(longest, EmitDelayOf(emitter) + emitter.Lifetime.Max)
			end
		end
		lifetime = longest
		template = found
	end)
end

-- Burst the effect at `position`, aimed along `normal` (out of the tree). scale multiplies
-- every emitter's count (1 when not given); rarity picks the Assets.Gradients tint (none
-- when not given). A zero normal just points it up.
function AxeHitVFX.Play(position: Vector3, normal: Vector3, scale: number?, rarity: string?)
	local cfg = TreesConfig.HitVFX
	if not cfg.Enabled or not template then
		return
	end
	local up = if normal.Magnitude > 1e-3 then normal.Unit else Vector3.yAxis
	local tint = if cfg.Tint.Enabled and rarity then TintFor(rarity) else nil
	local jitter = math.max(cfg.Jitter, 0)
	local strength = math.max(scale or 1, 0)

	-- its own marker part at the burst position, so the attachment has somewhere to hang
	-- that nothing else owns: it can't be swapped or destroyed under us the way a tree
	-- part can, and it goes away with the clone
	local host = PartUtils.createInvisiblePart()
	host.Name = HOST_NAME
	host.Size = Vector3.one
	host.Position = position

	local vfx = template:Clone()
	vfx.Parent = host
	-- lookAt aims -Z along the normal; the quarter turn about X swings +Y onto it instead,
	-- then a random spin about that Y so the spray leaves at a different angle each hit
	vfx.WorldCFrame = CFrame.lookAt(position, position + up)
		* CFrame.Angles(-math.pi / 2, 0, 0)
		* CFrame.Angles(0, random:NextNumber(0, 2 * math.pi), 0)

	for _, emitter in vfx:GetDescendants() do
		if not emitter:IsA("ParticleEmitter") then
			continue
		end
		if tint and not emitter:GetAttribute(NO_TINT_ATTRIBUTE) then
			ApplyTint(emitter, tint)
		end
		local base = EmitCountOf(emitter)
		local count = math.round(base * strength * (1 + random:NextNumber(-jitter, jitter)))
		if base >= 1 then
			count = math.max(count, 1) -- an emitter meant to fire always fires at least once
		end
		local delay = EmitDelayOf(emitter)
		if delay > 0 then
			task.delay(delay, function()
				if emitter.Parent then
					emitter:Emit(count)
				end
			end)
		else
			emitter:Emit(count)
		end
	end

	task.delay(lifetime + REMOVE_SLACK, function()
		host:Destroy() -- takes the attachment with it
	end)
end

return AxeHitVFX
