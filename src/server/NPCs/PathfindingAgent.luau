--[[
	PathfindingAgent

	Generic, decision-free NPC movement/lifecycle primitives shared by every
	pathfinding NPC service (BaseZombieService, WaiterService, ...): agent
	params, a global pathfinding-compute budget, LOS-aware steering, generic
	spawn/despawn, and a cadence-driven think/locomote loop runner.

	Callers own all decision logic (what state to be in, who to target, when
	to attack) — this module only owns "how to move" and "how to come and go".
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PathfindingService = game:GetService("PathfindingService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

--//Packages
local Packages = ReplicatedStorage.Shared.Packages
local SimplePath = require(Packages.SimplePath)
local Trove = require(Packages.Trove)

local PathfindingAgent = {}

--//Configs
local BasePathFindingConfig = require(ReplicatedStorage.Shared.Configs.BasePathFindingConfig)
local DEBUG = false
PathfindingAgent.DEFAULT_AGENT_PARAMS = {
	AgentRadius = 2,
	AgentHeight = 5,
	AgentCanJump = true,
	AgentCanClimb = false,
	WaypointSpacing = 4,
}

------------------------------------------------------------------------
-- GLOBAL COMPUTE BUDGET (soft, refilled each Heartbeat)
------------------------------------------------------------------------

local function debugPrint(...)
	if DEBUG then
		print(...)
	end
end
-- Horde safety valve: soft cap on heavy path computes per frame across every
-- NPC drawing from this module, regardless of which service spawned them.
local GLOBAL_COMPUTE_BUDGET = 8
local computeTokens = GLOBAL_COMPUTE_BUDGET

RunService.Heartbeat:Connect(function()
	computeTokens = GLOBAL_COMPUTE_BUDGET
end)

function PathfindingAgent.TakeComputeToken(): boolean
	if computeTokens > 0 then
		computeTokens -= 1
		return true
	end
	return false
end

------------------------------------------------------------------------
-- LINE OF SIGHT
------------------------------------------------------------------------

-- The two NPC folders every pathfinding NPC service currently wants excluded
-- from its own LOS checks, so a dense crowd doesn't block its own sight.
-- Centralized here (rather than each service re-deriving the same list) so
-- adding a third NPC folder later only needs one edit, not one per service.
function PathfindingAgent.BuildDefaultExcludeList(): { Instance }
	local exclude = {}
	local spawns = workspace:FindFirstChild("Spawns")
	local zombiesFolder = spawns and spawns:FindFirstChild("Zombies")
	if zombiesFolder then
		table.insert(exclude, zombiesFolder)
	end
	local allies = spawns and spawns:FindFirstChild("Allies")
	if allies then
		table.insert(exclude, allies)
	end
	return exclude
end

-- Excludes the NPC itself, every player character, and whatever extra
-- instances the caller supplies (e.g. a Zombies or Allies folder) so a dense
-- crowd of NPCs doesn't block its own LOS.
function PathfindingAgent.BuildLosParams(model: Model, extraExcludeInstances: { Instance }?): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude

	local exclude = { model }
	if extraExcludeInstances then
		for _, inst in extraExcludeInstances do
			table.insert(exclude, inst)
		end
	end

	for _, plr in Players:GetPlayers() do
		if plr.Character then
			table.insert(exclude, plr.Character)
		end
	end

	params.FilterDescendantsInstances = exclude
	return params
end

local function getLosSamplePoints(fromCFrame: CFrame, modelSize: Vector3): { Vector3 }

	local center = fromCFrame.Position
	local right = (modelSize.X/2 - BasePathFindingConfig.LOS_OFFSET_FROM_EDGE) * fromCFrame.RightVector
	local up = (modelSize.Y/2 - BasePathFindingConfig.LOS_OFFSET_FROM_EDGE) * fromCFrame.UpVector
	--[[return {
		center - right - up, -- bottom left
		center + right - up, -- bottom right
		center,              -- center
		center + right + up, -- top right
		center - right + up, -- top left
	}]]
	return {
		center + right, -- center right
		center,              -- center
		center - right, -- center left
	}
end

function PathfindingAgent.HasLineOfSight(fromCFrame: CFrame, toPos: Vector3, params: RaycastParams, modelSize: Vector3): boolean
	for _, fromPoint in getLosSamplePoints(fromCFrame,modelSize) do
		local result = workspace:Raycast(fromPoint, toPos - fromPoint, params)
		if result and result.Instance.Parent.Parent.Name ~= "Keycaps" then
			return false
		end
	end
	return true
end

------------------------------------------------------------------------
-- MOVEMENT
------------------------------------------------------------------------

function PathfindingAgent.StopPath(state)
	if state.path.Status == "Active" then
		pcall(function()
			state.path:Stop()
		end)
	end

	-- MoveToward's LOS-clear branch steers via a direct state.humanoid:MoveTo(),
	-- bypassing SimplePath entirely - state.path:Stop() above does nothing to
	-- cancel that, so without this the humanoid just keeps coasting toward
	-- whatever point it was last told to walk to. Re-issuing MoveTo at its own
	-- current position is the standard way to cancel an in-flight MoveTo.
	if state.humanoid then
		state.humanoid:MoveTo(state.root.Position)
	end
end

-- Ignore any velocity sample spanning more than this - the NPC sat idle, the
-- target was re-parented, or our own loop stalled on a yielding path compute,
-- and the implied speed would be garbage in every one of those cases.
local MAX_SAMPLE_DT = 0.5
-- Weight of the newest sample against the running one. Low enough to ride out
-- a single jittery replication frame, high enough to follow a real direction
-- change within a couple of ticks.
local LEAD_SMOOTHING = 0.4

-- Horizontal velocity of a moving target, derived from positions sampled across
-- our own ticks rather than from AssemblyLinearVelocity: a player character is
-- network-owned by its client, so its replicated velocity spikes on jumps and
-- knockback, while position deltas stay smooth. Returns the offset to lead by,
-- clamped, or zero until there's a usable sample.
local function sampleLeadOffset(state, targetPart: BasePart, leadTime: number, maxLead: number): Vector3
	local now = os.clock()
	local position = targetPart.Position

	-- A new target carries none of the previous one's velocity.
	if state._leadTarget ~= targetPart then
		state._leadTarget = targetPart
		state._leadLastPos = position
		state._leadLastClock = now
		state._leadVelocity = Vector3.zero
		return Vector3.zero
	end

	local dt = now - (state._leadLastClock or now)
	if dt <= 0 or dt > MAX_SAMPLE_DT then
		state._leadLastPos = position
		state._leadLastClock = now
		return Vector3.zero
	end

	local delta = position - state._leadLastPos
	-- Flat: guards chase along the ground, so vertical lead only ever aims into
	-- the floor or the sky.
	local sampled = Vector3.new(delta.X, 0, delta.Z) / dt
	local velocity = (state._leadVelocity or Vector3.zero):Lerp(sampled, LEAD_SMOOTHING)

	state._leadLastPos = position
	state._leadLastClock = now
	state._leadVelocity = velocity

	local lead = velocity * leadTime
	if lead.Magnitude > maxLead then
		lead = lead.Unit * maxLead
	end
	return lead
end

--[[
	LOS clear -> steer straight (cheap, tracks moving targets);
	LOS blocked -> SimplePath, recomputed only when stale or inactive.

	opts:
		computeBudget: (() -> boolean)?  -- defaults to the global token bucket
		repathDistance: number?          -- target drift (studs) that forces a fresh path
		aimOvershoot: number?            -- studs to extend the aim point past toPos (straight-steer branch only)
		leadTarget: BasePart?            -- lead this part's motion; omit for a static destination
		leadTime: number?                -- seconds of that motion to lead by
		maxLead: number?                 -- clamp on the lead offset
]]
function PathfindingAgent.MoveToward(state, toPos: Vector3, opts: { computeBudget: (() -> boolean)?, repathDistance: number?, aimOvershoot: number?, leadTarget: BasePart?, leadTime: number?, maxLead: number? }?)
	opts = opts or {}
	local computeBudget = opts.computeBudget or PathfindingAgent.TakeComputeToken
	local repathDistance = opts.repathDistance or 6

	-- Sampled every call, not just in the branch that reads it, so the stuck
	-- check below always compares against the immediately preceding tick.
	local now = os.clock()
	local dt = now - (state.lastNPCClock or now)
	local npcSpeed = math.huge
	if state.lastNPCPosition and dt > 0 and dt <= MAX_SAMPLE_DT then
		npcSpeed = (state.root.Position - state.lastNPCPosition).Magnitude / dt
	end
	state.lastNPCPosition = state.root.Position
	state.lastNPCClock = now

	local losParams = state._losParams or PathfindingAgent.BuildLosParams(state.model)
	local extents = state.model:GetExtentsSize()

	if PathfindingAgent.HasLineOfSight(state.root.CFrame, toPos, losParams, extents) then
		state._blockedTicks = 0

		-- Only cancel an in-progress SimplePath on the actual blocked->clear
		-- transition - re-issuing MoveTo below already replaces any prior
		-- WalkToPoint target on its own, so calling StopPath (which self-
		-- issues MoveTo(root.Position), a full stop) on every tick here was
		-- forcing the humanoid to stop-and-reaccelerate 10x/sec the entire
		-- time LOS stayed clear, which read as stutter/a big speed loss right
		-- when a chase closed in (the range at which LOS usually clears).
		if state.path.Status == "Active" then
			PathfindingAgent.StopPath(state)
		end

		local aim = toPos

		-- Lead cancels the lag between where the target actually is and the
		-- position we can see: our own tick period plus, for a player, however
		-- long their character took to replicate to the server.
		if opts.leadTarget then
			local lead = sampleLeadOffset(state, opts.leadTarget, opts.leadTime or 0.2, opts.maxLead or 8)
			-- Leading swings the heading off the raw target, so it can point
			-- into geometry the target itself wasn't behind. Same LOS test
			-- decides: unreachable in a straight line means no lead this tick.
			if lead.Magnitude > 0 then
				local predicted = toPos + lead
				if PathfindingAgent.HasLineOfSight(state.root.CFrame, predicted, losParams, extents) then
					aim = predicted
				end
			end
		end

		-- Overshoot extends along the SAME horizontal heading, so it never
		-- changes where the NPC walks - it only pushes WalkToPoint far enough
		-- out that the humanoid stays out of its arrival taper and holds full
		-- WalkSpeed instead of slowing to a stop every time it catches up to a
		-- point that was only ever a few studs ahead.
		local overshoot = opts.aimOvershoot
		if overshoot and overshoot > 0 then
			local flat = Vector3.new(aim.X - state.root.Position.X, 0, aim.Z - state.root.Position.Z)
			if flat.Magnitude > 0.05 then
				aim = aim + flat.Unit * overshoot
			end
		end

		state.humanoid:MoveTo(aim)
	else
		-- One ray of the three clipping a corner shouldn't tear down a
		-- perfectly good straight-line chase, so only a sustained block hands
		-- over to pathfinding; a single blocked tick coasts on the MoveTo
		-- already in flight.
		state._blockedTicks = (state._blockedTicks or 0) + 1
		if state._blockedTicks < BasePathFindingConfig.BLOCKED_TICKS_BEFORE_PATH then
			return
		end

		-- Path targets are never led or overshot: SimplePath owns arrival, and
		-- moving the goal around only churns recomputes.
		local targetMoved = (toPos - (state.lastPathTarget or Vector3.zero)).Magnitude
		local isStuck = npcSpeed < BasePathFindingConfig.STUCK_SPEED
		if isStuck then
			debugPrint( "[" .. state.model.Name .. "]" .. "NPC appears stuck; forcing a new path")
		end
		if state.path.Status ~= "Active" or targetMoved > repathDistance or isStuck then
			debugPrint( "[" .. state.model.Name .. "]" .. "computing new path to: ", toPos, "targetMoved: ", targetMoved, "lastPathTarget: ", state.lastPathTarget)
			if computeBudget() then
				state.lastPathTarget = toPos
				pcall(function()
					state.path:Run(toPos)
				end)
			end
		else
			debugPrint( "[" .. state.model.Name .. "]" .. "continuing existing path to: ", state.lastPathTarget, "targetMoved: ", targetMoved)
		end
	end
end

------------------------------------------------------------------------
-- SPAWN / DESPAWN
------------------------------------------------------------------------

--[[
	opts:
		model: Model?      -- use this existing instance as-is (no clone)
		template: Model?   -- clone this instead (exactly one of model/template required)
		name: string?      -- renames the model
		tag: string?       -- logging tag (defaults to the model's name)
		parent: Instance?  -- reparent into this; omit to leave wherever it already is
		spawnCFrame: CFrame?
		agentParams: table? -- defaults to PathfindingAgent.DEFAULT_AGENT_PARAMS
		setNetworkOwnerNil: boolean? -- defaults to true (server-authoritative movement)
		needsMeasurePath: boolean? -- defaults to false; only path-length-comparing callers (e.g. BaseZombieService's target selection) need this extra Path object
		registry: table?   -- [Model] = state; populated here, cleared by DespawnNPC
		onDied: ((state) -> ())? -- service-specific death bookkeeping; despawn always follows

	Returns the generic movement/lifecycle state table. Callers attach their
	own decision-logic fields (mode, target, etc.) to the returned table.
]]
function PathfindingAgent.SpawnNPC(opts): { [string]: any }
	local model = opts.model
	if not model then
		assert(opts.template, "PathfindingAgent.SpawnNPC requires opts.model or opts.template")
		model = opts.template:Clone()
	end

	if opts.name then
		model.Name = opts.name
	end

	if not model.PrimaryPart then
		model.PrimaryPart = model:FindFirstChild("HumanoidRootPart") :: BasePart
	end

	if opts.parent then
		model.Parent = opts.parent
	end

	if opts.spawnCFrame then
		model:PivotTo(opts.spawnCFrame)
	end

	local root = model.PrimaryPart :: BasePart
	--[[if opts.setNetworkOwnerNil ~= false then
		pcall(function()
			root:SetNetworkOwner(nil)
		end)
	end]]

	local agentParams = opts.agentParams or PathfindingAgent.DEFAULT_AGENT_PARAMS

	local trove = Trove.new()
	local path = SimplePath.new(model, agentParams)
	trove:Add(path)
	local measurePath = nil
	if opts.needsMeasurePath then
		measurePath = PathfindingService:CreatePath(agentParams)
		trove:Add(measurePath)
	end

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		warn("Humanoid wasn't found in " .. model.Name )
	end
	local state = {
		model = model,
		tag = opts.tag or model.Name,
		humanoid = humanoid,
		root = root,
		path = path,
		measurePath = measurePath,
		trove = trove,

		lastPathTarget = nil,
		lastNPCPosition = nil,
		lastNPCClock = nil,
		_losParams = nil,
		_blockedTicks = 0,
		_leadTarget = nil,
		_leadLastPos = nil,
		_leadLastClock = nil,
		_leadVelocity = nil,
		_alive = true,
	}

	-- in-progress path got obstructed -> force a fresh path next move
	trove:Connect(path.Blocked, function()
		state.lastPathTarget = nil
	end)

	if state.humanoid then
		trove:Connect(state.humanoid.Died, function()
			if opts.onDied then
				local ok, err = pcall(opts.onDied, state)
				if not ok then
					warn("[PathfindingAgent] onDied error:", err)
				end
			end
			PathfindingAgent.DespawnNPC(state, opts.registry)
		end)
	end

	if opts.registry then
		opts.registry[model] = state
	end

	return state
end

-- Idempotent: safe to call once from a manual removal and again if
-- Humanoid.Died also fires around the same time.
function PathfindingAgent.DespawnNPC(state, registry: { [Model]: any }?)
	if not state._alive then
		return
	end
	state._alive = false
	if registry then
		registry[state.model] = nil
	end
	state.trove:Destroy() -- destroys SimplePath, measurePath; disconnects events
	if state.model.Parent then
		state.model:Destroy()
	end
end

------------------------------------------------------------------------
-- LOOP RUNNER
------------------------------------------------------------------------

-- Alternates thinkFn (slow: target/state decisions) and locomoteFn (fast:
-- steering/attacks) on independent cadences, with a random initial phase so
-- a batch spawned on the same frame doesn't think in lockstep.
function PathfindingAgent.RunLoop(state, thinkFn: (any) -> (), locomoteFn: (any) -> (), thinkInterval: number, locomoteStep: number)
	state._lastThink = os.clock() - math.random() * thinkInterval

	while state._alive do
		if not state.model.Parent then
			break
		end

		local now = os.clock()
		if now - state._lastThink >= thinkInterval then
			state._lastThink = now
			local ok, err = pcall(thinkFn, state)
			if not ok then
				warn("[PathfindingAgent] think error:", err)
			end
		end

		local ok2, err2 = pcall(locomoteFn, state)
		if not ok2 then
			warn("[PathfindingAgent] locomote error:", err2)
		end

		task.wait(locomoteStep)
	end
end

return PathfindingAgent
