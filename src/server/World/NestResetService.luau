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
	the visible one players actually see rise/fall. Both are cloned from
	ReplicatedStorage.Shared.Assets.NightBarrier/NightBarrierSeal (same
	convention as NestModel/Eggs) - their Size there is the source of truth
	for how tall the seal/rise is.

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
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local ReplicatedTween = require(ReplicatedStorage.Shared.Modules.ReplicatedTween)

--//Services
local AreaEggsService = require(ServerScriptService.Server.Eggs.AreaEggsService)
local CarryEggsService = require(ServerScriptService.Server.Eggs.CarryEggsService)
local ZoneTrackerService = require(ServerScriptService.Server.Zones.ZoneTrackerService)

local NestResetService = {}

local resetState: Configuration
local nightGrowthEndsAt = 0

-- Built once in Start, but read by RunNightEvent, which the scheduled loop and
-- the admin panel's Instant Night command both call.
local barrier: BasePart
local sealCollider: BasePart
local activeBarrierCFrame: CFrame
local barrierHiddenCFrame: CFrame


local function PullPlayersBack(borderPart: BasePart, groundY: number)
	local targetZ = borderPart.Position.Z + NestResetConfig.TELEPORT_BUFFER

	for _, player in ZoneTrackerService.GetPlayersInZone(ZoneConfig.Zones.Animals) do
		local character = player.Character
		local rootPart = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not character or not rootPart then
			continue
		end

		-- Being yanked across the map mid-steal is otherwise unexplained, and
		-- the egg they were carrying is gone with it - name it when there was
		-- one so the loss reads as the event rather than a bug.
		local droppedEggName = CarryEggsService.ForceDropEgg(character)
		if droppedEggName then
			Notify.Send(player, "info", `Night fell - you dropped your {droppedEggName}!`)
		else
			Notify.Send(player, "info", "Night fell - you got pulled back!")
		end

		local lookVector = character:GetPivot().LookVector
		local targetPosition = Vector3.new(rootPart.Position.X, groundY + 3, targetZ)

		-- Briefly take network ownership so the teleport lands cleanly instead
		-- of racing the client's own physics simulation, then hand it straight
		-- back - leaving it server-owned is what made movement feel delayed
		-- after being pulled back.
		--rootPart:SetNetworkOwner()
		rootPart.AssemblyLinearVelocity = Vector3.zero
		rootPart.AssemblyAngularVelocity = Vector3.zero
		character:PivotTo(CFrame.lookAt(targetPosition, targetPosition + lookVector))
		--rootPart:SetNetworkOwner(player)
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

-- One full night cycle: seal -> rise -> reset nests -> hold -> fall. Called by
-- the scheduled loop below and directly by the admin panel's Instant Night
-- command, so it yields for the whole event duration and refuses to start a
-- second one on top of a running one (two overlapping barrier tweens would
-- fight over the same Part and leave the border in whichever state finished
-- last). Returns false if an event was already in progress.
function NestResetService.RunNightEvent(): boolean
	if nightGrowthEndsAt > Workspace:GetServerTimeNow() then
		return false
	end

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
	PullPlayersBack(sealCollider, sealCollider.Position.Y)

	barrier.CFrame = barrierHiddenCFrame -- defensive: guarantees the rise always starts from hidden
	TweenService:Create(Lighting, TweenInfo.new(NestResetConfig.BARRIER_RISE_TIME), { ClockTime = 0 }):Play()
	ReplicatedTween.Tween(barrier, TweenInfo.new(NestResetConfig.BARRIER_RISE_TIME), { CFrame = activeBarrierCFrame })

	task.wait(NestResetConfig.BARRIER_RISE_TIME)
	print("starting to reset the nests at ")
	AreaEggsService.ResetAllNests()
	print("done resetting the nests at ")
	task.wait()
	AreaEggsService.ClearDroppedEggs()

	task.wait(NestResetConfig.BARRIER_HOLD_TIME)

	sealCollider.CanCollide = false
	TweenService:Create(Lighting, TweenInfo.new(NestResetConfig.BARRIER_FALL_TIME), { ClockTime = originalClockTime }):Play()
	ReplicatedTween.Tween(barrier, TweenInfo.new(NestResetConfig.BARRIER_FALL_TIME), { CFrame = barrierHiddenCFrame })
	Notify.All("info", "All Eggs have been Reset!")

	task.wait(NestResetConfig.BARRIER_FALL_TIME)
	resetState:SetAttribute("EventEndsAt", 0)
	nightGrowthEndsAt = 0
	return true
end

function NestResetService.Start()
	local sealColliderCframe = workspace.Functional.ZoneBorders.AnimalsBasesAreas.CFrame :: CFrame
	local Assets = ReplicatedStorage.Shared.Assets
	barrier = (Assets.NightBarrier :: BasePart):Clone()

	activeBarrierCFrame = barrier.CFrame
	barrierHiddenCFrame = activeBarrierCFrame - Vector3.new(0, barrier.Size.Y + 2, 0)
	barrier.CFrame = barrierHiddenCFrame
	barrier.Parent = Workspace.Functional

	-- Invisible, always sitting at full height - toggling CanCollide is instant,
	-- so the border is sealed the moment the event starts, before anyone can
	-- react and sprint through the still-rising (or not-yet-visible) barrier.
	sealCollider = (Assets.NightBarrierSeal :: BasePart):Clone()
	sealCollider.CFrame = sealColliderCframe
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
			NestResetService.RunNightEvent()
		end
	end)
end

return NestResetService
