--[[
	NestResetService

	Recurring "night" event, every NestResetConfig.RESET_INTERVAL seconds: the
	border between Animals and Bases seals for a fixed 10s window (rise 2s ->
	hold 6s -> fall 2s), players caught in the Animals zone get pulled back
	across it, the sky tweens to night in sync with the rise and back to day
	in sync with the fall, every wild nest is cleared and respawned once
	sealed, and (via GetGrowthTimeScale, polled by GrowingEggsService's growth
	loop) every growing egg on the server grows NIGHT_GROWTH_MULTIPLIER times
	faster for the whole window.

	The seal is two separate Parts, deliberately: sealCollider is invisible
	and toggled instantly (CanCollide flipped, no tween) before anyone gets
	teleported, so there's never a window where the border is physically open
	while the cosmetic wall is still mid-rise or not yet visible. barrier is
	the visible one players actually see rise/fall - a plain procedural Part,
	since no barrier asset exists yet (placeholder mockup, same spirit as the
	bottom-right countdown HUD in NestResetCountdownController).

	NestResetState (a Configuration replicated under ReplicatedStorage, mirror
	of ReplicatedTween's ReplicatedStorage.ReplicatedTweens convention) is the
	client's only window into this service: NextResetAt/EventEndsAt attributes,
	polled - no remotes needed.
]]

--//Services
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local NestResetConfig = require(ReplicatedStorage.Shared.Configs.NestResetConfig)
local ZoneConfig = require(ReplicatedStorage.Shared.Configs.ZoneConfig)

--//Modules
local ReplicatedTween = require(ReplicatedStorage.Shared.Modules.ReplicatedTween)

--//Services
local AreaEggsService = require(ServerScriptService.Server.Eggs.AreaEggsService)
local CarryEggsService = require(ServerScriptService.Server.Eggs.CarryEggsService)
local ZoneTrackerService = require(ServerScriptService.Server.Zones.ZoneTrackerService)

local NestResetService = {}

local resetState: Configuration
local nightGrowthEndsAt = 0

-- Pushes every player currently in the Animals zone back across the border
-- into Bases, reusing TreadmillService's zero-velocity-then-PivotTo pattern
-- for a clean, physics-safe teleport. Force-drops whatever egg they're
-- carrying first (same as a guard catch) instead of letting the forced
-- teleport double as a free claim across the border - the dropped egg then
-- gets swept up by ClearDroppedEggs like any other wild egg.
local function PullPlayersBack(borderPart: BasePart, groundY: number)
	local targetZ = borderPart.Position.Z + NestResetConfig.TELEPORT_BUFFER

	for _, player in ZoneTrackerService.GetPlayersInZone(ZoneConfig.Zones.Animals) do
		local character = player.Character
		local rootPart = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not character or not rootPart then
			continue
		end

		CarryEggsService.ForceDropEgg(character)

		local lookVector = character:GetPivot().LookVector
		local targetPosition = Vector3.new(rootPart.Position.X, groundY + 3, targetZ)

		-- Briefly take network ownership so the teleport lands cleanly instead
		-- of racing the client's own physics simulation, then hand it straight
		-- back - leaving it server-owned is what made movement feel delayed
		-- after being pulled back.
		rootPart:SetNetworkOwner()
		rootPart.AssemblyLinearVelocity = Vector3.zero
		rootPart.AssemblyAngularVelocity = Vector3.zero
		character:PivotTo(CFrame.lookAt(targetPosition, targetPosition + lookVector))
		rootPart:SetNetworkOwner(player)
	end
end

-- Returns >1 while a night event's 10s window is active - polled by
-- GrowingEggsService's growth loop to temporarily speed up every growing egg.
function NestResetService.GetGrowthTimeScale(): number
	if nightGrowthEndsAt > Workspace:GetServerTimeNow() then
		return NestResetConfig.NIGHT_GROWTH_MULTIPLIER
	end
	return 1
end

function NestResetService.Start()
	local borderPart = Workspace.Functional.ZoneBorders:WaitForChild("AnimalsBasesAreas") :: BasePart
	local groundY = borderPart.Position.Y

	local restCFrame = CFrame.new(borderPart.Position.X, groundY + NestResetConfig.BARRIER_SIZE.Y / 2, borderPart.Position.Z)
	local hiddenCFrame = restCFrame - Vector3.new(0, NestResetConfig.BARRIER_SIZE.Y, 0)

	-- Purely cosmetic - the "rise from underground" tween players see. Never
	-- collides itself; sealCollider (below) is what actually blocks passage,
	-- so this can rise on its own unhurried schedule without leaving a gap.
	local barrier = Instance.new("Part")
	barrier.Name = "NightBarrier"
	barrier.Anchored = true
	barrier.CanCollide = false
	barrier.CanQuery = false
	barrier.Material = Enum.Material.Neon
	barrier.Color = Color3.fromRGB(20, 20, 45)
	barrier.Size = NestResetConfig.BARRIER_SIZE
	barrier.CFrame = hiddenCFrame
	barrier.Parent = Workspace.Functional

	-- Invisible, always sitting at full height - toggling CanCollide is instant,
	-- so the border is sealed the moment the event starts, before anyone can
	-- react and sprint through the still-rising (or not-yet-visible) barrier.
	local sealCollider = Instance.new("Part")
	sealCollider.Name = "NightBarrierSeal"
	sealCollider.Anchored = true
	sealCollider.CanCollide = false
	sealCollider.CanQuery = false
	sealCollider.Transparency = 1
	sealCollider.Size = NestResetConfig.BARRIER_SIZE
	sealCollider.CFrame = restCFrame
	sealCollider.Parent = Workspace.Functional

	resetState = Instance.new("Configuration")
	resetState.Name = "NestResetState"
	resetState:SetAttribute("NextResetAt", 0)
	resetState:SetAttribute("EventEndsAt", 0)
	resetState.Parent = ReplicatedStorage

	task.spawn(function()
		while true do
			resetState:SetAttribute("NextResetAt", Workspace:GetServerTimeNow() + NestResetConfig.RESET_INTERVAL)
			task.wait(NestResetConfig.RESET_INTERVAL)

			local originalClockTime = Lighting.ClockTime
			local eventEndsAt = Workspace:GetServerTimeNow()
				+ NestResetConfig.BARRIER_RISE_TIME
				+ NestResetConfig.BARRIER_HOLD_TIME
				+ NestResetConfig.BARRIER_FALL_TIME
			resetState:SetAttribute("EventEndsAt", eventEndsAt)
			nightGrowthEndsAt = eventEndsAt

			-- Seal first, teleport second: closing this instantly (a direct
			-- CanCollide flip, not a tween) before anyone gets pulled back means
			-- there's no window where the border sits open and unsealed for a
			-- fast player to sprint through ahead of the cosmetic barrier.
			sealCollider.CanCollide = true
			PullPlayersBack(borderPart, groundY)

			barrier.CFrame = hiddenCFrame -- defensive: guarantees the rise always starts from hidden
			TweenService:Create(Lighting, TweenInfo.new(NestResetConfig.BARRIER_RISE_TIME), { ClockTime = 0 }):Play()
			ReplicatedTween.Tween(barrier, TweenInfo.new(NestResetConfig.BARRIER_RISE_TIME), { CFrame = restCFrame })

			task.wait(NestResetConfig.BARRIER_RISE_TIME)
			AreaEggsService.ResetAllNests()
			AreaEggsService.ClearDroppedEggs()

			task.wait(NestResetConfig.BARRIER_HOLD_TIME)

			sealCollider.CanCollide = false
			TweenService:Create(Lighting, TweenInfo.new(NestResetConfig.BARRIER_FALL_TIME), { ClockTime = originalClockTime }):Play()
			ReplicatedTween.Tween(barrier, TweenInfo.new(NestResetConfig.BARRIER_FALL_TIME), { CFrame = hiddenCFrame })

			task.wait(NestResetConfig.BARRIER_FALL_TIME)
			resetState:SetAttribute("EventEndsAt", 0)
			nightGrowthEndsAt = 0
		end
	end)
end

return NestResetService
