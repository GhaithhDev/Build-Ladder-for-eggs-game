--[[
	TreadmillService

	Owns three things:
	  1. RequestTreadmillUpgrade: validates ownership + level cap + Cash cost,
	     increments PlayerData.TreadmillLevel (client reacts via the synced
	     NumberValue - no response remote needed). Also registers the next
	     level's cost with AffordabilityService, which fires the "You can now
	     upgrade your treadmill!" toast and drives the "!" over the sign.
	  2. Proximity lock: when a plot owner's character overlaps their current
	     TreadmillLevel model's own bounding box at the TreadmillCFrame
	     marker, they're teleported on top and held there (position
	     re-anchored every Heartbeat) until they jump, gaining
	     TreadmillConfig.Levels[TreadmillLevel].SpeedPerSecond into
	     PlayerData.Speed every SPEED_TICK_INTERVAL while locked.
	  3. WalkSpeed: independent of standing on a treadmill, every character's
	     Humanoid.WalkSpeed always reflects PlayerData.Speed via
	     WalkSpeedConfig.ComputeWalkSpeed, applied on CharacterAdded and
	     re-applied whenever Speed changes.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")
local SpeedPassService = require(ServerScriptService.Server.Monetization.SpeedPassService)
local ServerBoostService = require(ServerScriptService.Server.Monetization.ServerBoostService)
-- Injected in Start() from Services (see IndexService/PacksService) rather than
-- require()d here - it's only read from TickSpeedGain, which can't run before
-- Start has assigned it.
local TrailsAndAurasService
local AdminService
local SpeedBoostService
--//Configs
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TreadmillConfig = require(ReplicatedStorage.Shared.Configs.TreadmillConfig)
local WalkSpeedConfig = require(ReplicatedStorage.Shared.Configs.WalkSpeedConfig)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Services
local AffordabilityService = require(ServerScriptService.Server.Currency.AffordabilityService)
local AnimationService = require(ServerScriptService.Server.Animation.AnimationService)
local CurrencyService = require(ServerScriptService.Server.Currency.CurrencyService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local PlotBaseSpawner = require(ServerScriptService.Server.Plot.PlotBaseSpawner)
local TutorialService = require(ServerScriptService.Server.Tutorial.TutorialService)

local plotSpawns = Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots")
local baseItemsSpawnCFrames = Workspace:WaitForChild("Functional"):WaitForChild("BaseItemsSpawnCFrames")
local treadmillTemplates = ReplicatedStorage.Shared.Assets.BaseModels.Treadmills

local TreadmillService = {}

local lockedPlayers: { [Player]: { anchorCFrame: CFrame } } = {}
local cooldownUntil: { [Player]: number } = {}

-- Same "scan plotSpawns for my Owner attribute" idiom PlotAssignment.ReleasePlot
-- uses - no getter is exported from PlotAssignment to reuse directly.
local function GetOwnedPlotFolder(player: Player): Instance?
	for _, plotFolder in plotSpawns:GetChildren() do
		if plotFolder:GetAttribute(PlotConfig.OWNER_ATTRIBUTE) == player.UserId then
			return plotFolder
		end
	end
	return nil
end

local function GetTreadmillMarker(player: Player): BasePart?
	local plotFolder = GetOwnedPlotFolder(player)
	local plotNumber = plotFolder and PlotBaseSpawner.GetPlotNumber(plotFolder)
	local markers = plotNumber and baseItemsSpawnCFrames:FindFirstChild(plotNumber)
	return markers and (markers:FindFirstChild("TreadmillCFrame") :: BasePart?)
end

-- The proximity trigger zone is the treadmill model's own footprint, not a
-- fixed radius - read straight off the ReplicatedStorage template so it
-- automatically matches whatever level the player is currently on.
local function GetTreadmillBoundingSize(level: number): Vector3?
	local template = treadmillTemplates:FindFirstChild(tostring(level))
	if not template then
		return nil
	end
	local _, size = template:GetBoundingBox()
	return size
end

------------------------------------------------------------------------
-- WalkSpeed
------------------------------------------------------------------------

local function ApplyWalkSpeed(player: Player)
	if lockedPlayers[player] then
		return -- the lock loop owns WalkSpeed (forced to 0) while locked
	end
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = WalkSpeedConfig.ComputeWalkSpeed(DataManager.Get(player, "Speed") or 1)
	end
end

function TreadmillService.ApplySpeed(player: Player)
	ApplyWalkSpeed(player)
end

local function SetupPlayer(player: Player)
	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end

	local function OnCharacterAdded(character: Model)
		-- A lock belongs to the character that was standing on the treadmill.
		-- Dying while locked leaves it behind, and CheckProximity skips anyone
		-- already in lockedPlayers - so without this the new character can
		-- never lock on again, and never runs.
		lockedPlayers[player] = nil

		local humanoid = character:WaitForChild("Humanoid") :: Humanoid
		ApplyWalkSpeed(player)

		-- Warm up the run-in-place track once per spawn (loads it and caches
		-- it on every client, same idiom EggGuardsService uses for its own
		-- mode animations) so LockPlayer's later Resume has no load hitch.
		AnimationService.Play(character, TreadmillConfig.PLAYER_RUN_ANIMATION_NAME, true, Enum.AnimationPriority.Action)
		AnimationService.Stop(character, TreadmillConfig.PLAYER_RUN_ANIMATION_NAME)

		humanoid.StateChanged:Connect(function(_, newState)
			if newState == Enum.HumanoidStateType.Jumping and lockedPlayers[player] then
				TreadmillService.ReleaseLock(player)
			end
		end)
	end

	if player.Character then
		OnCharacterAdded(player.Character)
	end
	player.CharacterAdded:Connect(OnCharacterAdded)
end

------------------------------------------------------------------------
-- Lock / release
------------------------------------------------------------------------

function TreadmillService.ReleaseLock(player: Player)
	local lock = lockedPlayers[player]
	if not lock then
		return
	end
	lockedPlayers[player] = nil
	cooldownUntil[player] = os.clock() + TreadmillConfig.RELEASE_COOLDOWN
	ApplyWalkSpeed(player)

	local character = player.Character
	if character then
		local root = character.PrimaryPart
		if root then
			root:SetNetworkOwner(player)
		end
		AnimationService.Stop(character, TreadmillConfig.PLAYER_RUN_ANIMATION_NAME)
	end
end

local function LockPlayer(player: Player, marker: BasePart)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local rootPart = character and (character:FindFirstChild("HumanoidRootPart") :: BasePart?)
	if not humanoid or not rootPart or humanoid.Health <= 0 then
		return
	end

	rootPart:SetNetworkOwner()
	humanoid.WalkSpeed = 0
	rootPart.AssemblyLinearVelocity = Vector3.zero
	rootPart.AssemblyAngularVelocity = Vector3.zero
	local anchorCFrame = marker.CFrame * CFrame.new(0, TreadmillConfig.STAND_HEIGHT_OFFSET, 0) * CFrame.Angles(0, math.rad(180), 0)
	character:PivotTo(anchorCFrame)
	lockedPlayers[player] = { anchorCFrame = anchorCFrame }
	TutorialService.CompleteSection(player, "Treadmill")

	local level = DataManager.Get(player, "TreadmillLevel") or 1
	local animationSpeed = (TreadmillConfig.Levels[level] and TreadmillConfig.Levels[level].AnimationSpeed) or 1
	AnimationService.Resume(character, TreadmillConfig.PLAYER_RUN_ANIMATION_NAME, 0, 1, animationSpeed)
end

------------------------------------------------------------------------
-- Loops
------------------------------------------------------------------------

local proximityOverlapParams = OverlapParams.new()
proximityOverlapParams.FilterType = Enum.RaycastFilterType.Include

local function CheckProximity()
	for _, player in Players:GetPlayers() do
		if lockedPlayers[player] then
			continue
		end
		if (cooldownUntil[player] or 0) > os.clock() then
			continue
		end
		

		local character = player.Character
		local marker = character and GetTreadmillMarker(player)
		if not character or not marker then
			continue
		end

		local level = DataManager.Get(player, "TreadmillLevel") or 1
		local boundingSize = GetTreadmillBoundingSize(level)
		if not boundingSize then
			continue
		end

		proximityOverlapParams.FilterDescendantsInstances = { character }
		local overlappingParts = Workspace:GetPartBoundsInBox(marker.CFrame, boundingSize, proximityOverlapParams)
		if #overlappingParts > 0 then
			LockPlayer(player, marker)
		end
	end
end

-- Corrects horizontal drift back toward the anchor every frame - one shared
-- loop over a tracked set, not per-player connections, matching
-- CurrencyService.Tick's shape. Deliberately leaves Y alone (and never
-- touches AssemblyLinearVelocity): pinning the full CFrame every Heartbeat
-- fights the Humanoid's own ground/jump detection, since re-placing them at a
-- fixed height every frame reads as "always landing" and a real jump's
-- upward velocity gets erased before Jumping ever has a chance to fire -
-- leaving Y free lets gravity and jumping work exactly as normal.
local function HoldLockedPlayers()
	for player, lock in lockedPlayers do
		local character = player.Character
		local rootPart = character and (character:FindFirstChild("HumanoidRootPart") :: BasePart?)
		if not rootPart then
			lockedPlayers[player] = nil
			continue
		end

		local position = rootPart.Position
		local horizontalOffset = Vector3.new(position.X - lock.anchorCFrame.Position.X, 0, position.Z - lock.anchorCFrame.Position.Z)
		if horizontalOffset.Magnitude > 0.05 then
			character:PivotTo(lock.anchorCFrame)
		end
	end
end


local function Update(deltaTime: number)
	HoldLockedPlayers()

	CheckProximity()
end

local function TickSpeedGain()
	for player in lockedPlayers do
		local level = DataManager.Get(player, "TreadmillLevel") or 1
		local levelConfig = TreadmillConfig.Levels[level]
		if levelConfig then
			local amount = levelConfig.SpeedPerSecond
				* SpeedPassService.GetMultiplierForPlayer(player)
				* SpeedBoostService.GetMultiplierForPlayer(player)
				* ServerBoostService.GetMultiplier()
				* TrailsAndAurasService.GetSpeedMultiplier(player)
				* AdminService.GetXpMultiplier()
			DataManager.Add(player, "Speed", amount)
		end
	end
end

------------------------------------------------------------------------
-- Upgrade remote
------------------------------------------------------------------------

local function OnRequestUpgrade(player: Player)
	local plotFolder = GetOwnedPlotFolder(player)
	if not plotFolder then
		return
	end

	local currentLevel = DataManager.Get(player, "TreadmillLevel") or 1
	if currentLevel >= TreadmillConfig.MAX_LEVEL then
		return
	end

	local nextLevel = currentLevel + 1
	local levelConfig = TreadmillConfig.Levels[nextLevel]
	if not levelConfig or not levelConfig.UpgradeCost then
		return
	end

	if not CurrencyService.TrySpend(player, BigNumber.New(levelConfig.UpgradeCost)) then
		Notify.Send(player, "error", "Not Enough Money")
		return
	end
	
	Notify.Send(player, "success", "Successfully upgraded your treadmill!")
	DataManager.Set(player, "TreadmillLevel", nextLevel)
	AffordabilityService.Refresh(player, "TreadmillUpgrade")
end

-- The next level's cost, for the "You can now upgrade your treadmill!" cue -
-- nil at MAX_LEVEL so the "!" goes away for good.
local function GetNextUpgrade(player: Player): (string?, number?)
	local currentLevel = DataManager.Get(player, "TreadmillLevel") or 1
	if currentLevel >= TreadmillConfig.MAX_LEVEL then
		return nil
	end
	local nextLevel = currentLevel + 1
	local levelConfig = TreadmillConfig.Levels[nextLevel]
	return tostring(nextLevel), levelConfig and levelConfig.UpgradeCost
end

function TreadmillService.Start(Services)

	SpeedPassService = Services.SpeedPassService
	ServerBoostService = Services.ServerBoostService
	TrailsAndAurasService = Services.TrailsAndAurasService
	AdminService = Services.AdminService
	SpeedBoostService = Services.SpeedBoostService


	for _, player in Players:GetPlayers() do
		task.spawn(SetupPlayer, player)
	end
	Players.PlayerAdded:Connect(SetupPlayer)
	Players.PlayerRemoving:Connect(function(player)
		lockedPlayers[player] = nil
		cooldownUntil[player] = nil
	end)

	Net:Connect(RemoteConfig.Treadmill.RequestUpgrade.Name, OnRequestUpgrade)
	AffordabilityService.Register("TreadmillUpgrade", "You can now upgrade your treadmill!", GetNextUpgrade)

	RunService.Heartbeat:Connect(Update)
	task.spawn(function()
		while true do
			task.wait(TreadmillConfig.SPEED_TICK_INTERVAL)
			TickSpeedGain()
		end
	end)
end

return TreadmillService
