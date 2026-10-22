--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ClimbConfig = require(ReplicatedStorage.Shared.Configs.ClimbConfig)
local WorldConfig = require(ReplicatedStorage.Shared.Configs.WorldConfig)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local AnimationController = require(script.Parent.Parent.Animation.AnimationController)

local ClimbMovement = {}

local CLIMB_ANIMATION = "Climb"

--//Cache
local localPlayer: Player
local character: Model?
local humanoid: Humanoid?
local rootPart: BasePart?

local isClimbing = false
local climbConnection: RBXScriptConnection?
local attachment: Attachment?
local alignPosition: AlignPosition?
local alignOrientation: AlignOrientation?
local climbTrack: AnimationTrack?
local wallFrame: CFrame = CFrame.identity
local targetCFrame: CFrame = CFrame.identity
local startedClimbAt = 0
local suppressedUntil = 0
local climbContainerBottom = nil

local MAX_FORCE = 1e7
local RESPONSIVENESS = 20
local POSITION_RESPONSIVENESS = 200

local DISABLED_STATES = {
	Enum.HumanoidStateType.Running,
	Enum.HumanoidStateType.RunningNoPhysics,
	Enum.HumanoidStateType.Climbing,
	Enum.HumanoidStateType.Jumping,
	Enum.HumanoidStateType.Freefall,
	Enum.HumanoidStateType.FallingDown,
	Enum.HumanoidStateType.GettingUp,
	Enum.HumanoidStateType.Ragdoll,
	Enum.HumanoidStateType.Seated,
	Enum.HumanoidStateType.Landed,
	Enum.HumanoidStateType.Swimming,
}

local function DestroyConstraints()
	if alignPosition then
		alignPosition:Destroy()
		alignPosition = nil
	end
	if alignOrientation then
		alignOrientation:Destroy()
		alignOrientation = nil
	end
	if attachment then
		attachment:Destroy()
		attachment = nil
	end
end

local function SetStatesEnabled(enabled: boolean)
	if not humanoid then
		return
	end
	for _, state in DISABLED_STATES do
		humanoid:SetStateEnabled(state, enabled)
	end
end

local function ToggleCharaterCollisions(state)
	if not character then return end
	for _, descendant in character:GetDescendants() do
		if not descendant:IsA("BasePart") then continue end
		if not descendant:GetAttribute("OriginalCollide") then
			descendant:SetAttribute("OriginalCollide",descendant.CanCollide)
		end
		descendant.CanCollide = state and descendant:GetAttribute("OriginalCollide") or false
	end
end

local function GetClimbPartsContainerAncesstor(climbPart: Model)
	return climbPart.Parent.Parent.Parent
end

local function ClimbLoop(dt: number)
	if not (humanoid and rootPart and rootPart.Parent and humanoid.Health > 0) then
		ClimbMovement.EndClimb()
		return
	end

	-- Anything outside this module that moves the character (the night pull-back,
	-- PlayerTeleportService, the tutorial) lands as a jump the constraints know
	-- nothing about, and AlignPosition would haul it straight back to the ladder.
	-- A drift this big can't come from our own input, so treat it as "someone else
	-- moved me" and let go. The ForceStop remote is the primary path and normally
	-- gets here first; this is the safety net for a slow round trip.
	if (rootPart.Position - targetCFrame.Position).Magnitude > ClimbConfig.ExternalMoveThreshold then
		ClimbMovement.ForceStop()
		return
	end

	ToggleCharaterCollisions(false)

	-- Project input onto the wall's axes (wall LookVector points out toward the player)
	local move = humanoid.MoveDirection
	local horizontal = move:Dot(wallFrame.RightVector)
	local vertical = -move:Dot(wallFrame.LookVector) -- pushing "into" the wall = up

	local moveDirection = wallFrame.RightVector * horizontal + wallFrame.UpVector * vertical
	local climbSpeed = math.min(humanoid.WalkSpeed * ClimbConfig.ClimbSpeedModifier, ClimbConfig.MaxClimbSpeed)
	local delta = moveDirection * climbSpeed * dt
	targetCFrame += delta
	alignPosition.Position = targetCFrame.Position

	local rightAngle = moveDirection:Dot(wallFrame.RightVector)
	local upAngle = moveDirection:Dot(wallFrame.UpVector)
	local isMovingRight
	local isMovingUp = upAngle > 0.1
	local isMovingDown = upAngle < -.05
	if isMovingDown and ModelUtils.GetModelBottom(character) < climbContainerBottom then
		ClimbMovement.EndClimb(false,true)
		return
	end
	local leanDegrees
	if rightAngle > 0.2 and rightAngle <= 1 then
		isMovingRight = false
	elseif rightAngle < -0.2 and rightAngle >= -1 then
		isMovingRight = true
	end

	if isMovingRight then
		leanDegrees = 45
		--print("is moving right")
	elseif isMovingRight == false then
		leanDegrees = -45
		--print("is moving left")
	elseif isMovingRight == nil then
		leanDegrees = 0
		--print("is moving straight")
	end

	if isMovingUp then
		leanDegrees *= -1
	end

	alignOrientation.CFrame = targetCFrame * CFrame.Angles(0, 0, math.rad(leanDegrees))

	-- Only animate while actually moving along the wall; hold the pose when idle
	if climbTrack then
		local isMoving = horizontal ~= 0 or vertical ~= 0
		climbTrack:AdjustSpeed(isMoving and ClimbConfig.ClimbAnimationSpeed or 0)
	end
end

function ClimbMovement.StartClimb(wallTarget: Model)
	if isClimbing then
		return
	end
	if not (humanoid and rootPart and humanoid.Health > 0) then
		warn("Can't start climb, no humanoid")
		return
	end
	if workspace:GetServerTimeNow() - startedClimbAt < ClimbConfig.ToggleClimbCooldown then
		return
	end
	-- Something is moving this character right now - CheckHitbox is still standing
	-- next to the ladder and would re-grab it before the teleport even lands.
	if os.clock() < suppressedUntil then
		return
	end
	startedClimbAt = workspace:GetServerTimeNow()
	isClimbing = true

	ToggleCharaterCollisions(false)

	local container = GetClimbPartsContainerAncesstor(wallTarget)
	climbContainerBottom = container.Position.Y + 2 - container.Size.Y / 2
	if climbContainerBottom < WorldConfig.GroundHeight + 1 then
		climbContainerBottom = WorldConfig.GroundHeight + 1 
	end

	wallFrame = wallTarget:GetPivot() * CFrame.Angles(0, math.pi, 0)
	targetCFrame = CFrame.new(
		Vector3.new(rootPart.Position.X, rootPart.Position.Y, ModelUtils.GetModelBack(wallTarget).Z)
		--[[- (wallTarget.PrimaryPart.CFrame.LookVector * (ModelUtils.GetModelLength(character) / 3.5) )]]
	) * wallTarget:GetPivot().Rotation * CFrame.Angles(0, 2 * math.pi, 0)
	-- Stop the Humanoid from driving the body
	humanoid.AutoRotate = false
	SetStatesEnabled(false)
	humanoid:ChangeState(Enum.HumanoidStateType.Physics)

	rootPart.CFrame = targetCFrame
	rootPart.AssemblyLinearVelocity = Vector3.zero
	rootPart.AssemblyAngularVelocity = Vector3.zero

	-- Constraints hold the character in place (cancel gravity) and move it
	attachment = Instance.new("Attachment")
	attachment.Name = "ClimbAttachment"
	attachment.Parent = rootPart

	alignPosition = Instance.new("AlignPosition")
	alignPosition.Mode = Enum.PositionAlignmentMode.OneAttachment
	alignPosition.Attachment0 = attachment
	alignPosition.MaxForce = MAX_FORCE
	alignPosition.Responsiveness = POSITION_RESPONSIVENESS
	alignPosition.Position = targetCFrame.Position
	alignPosition.Parent = rootPart

	alignOrientation = Instance.new("AlignOrientation")
	alignOrientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
	alignOrientation.Attachment0 = attachment
	alignOrientation.MaxTorque = MAX_FORCE
	alignOrientation.Responsiveness = RESPONSIVENESS
	alignOrientation.CFrame = targetCFrame
	alignOrientation.Parent = rootPart

	-- Action priority so it overrides the default Animate script's idle/fall poses
	climbTrack = AnimationController.Play(
		character,
		CLIMB_ANIMATION,
		true,
		Enum.AnimationPriority.Action,
		0.1,
		1,
		ClimbConfig.ClimbAnimationSpeed
	)

	climbConnection = RunService.PreSimulation:Connect(ClimbLoop)

end

-- pushOff: when true (jump request), shove the character up and away from the wall so it doesn't stay glued
function ClimbMovement.EndClimb(pushOff: boolean?, skipJump: boolean?)
	if not isClimbing then
		return
	end
	isClimbing = false
	ToggleCharaterCollisions(true)
	if climbConnection then
		climbConnection:Disconnect()
		climbConnection = nil
	end
	DestroyConstraints()

	if climbTrack then
		AnimationController.Stop(character, CLIMB_ANIMATION, 0.1)
		climbTrack = nil
	end

	if humanoid then
		SetStatesEnabled(true)
		humanoid.AutoRotate = true
		if humanoid.Health > 0 then
			
			humanoid:ChangeState(skipJump and Enum.HumanoidStateType.Freefall or Enum.HumanoidStateType.Jumping)
		end
	end

	if pushOff and rootPart and rootPart.Parent then
		-- wallFrame.LookVector points out of the wall toward the player
		local jumpOff = ClimbConfig.JumpOffVelocity
		rootPart.AssemblyLinearVelocity = wallFrame.LookVector * jumpOff.Z + Vector3.new(0, jumpOff.Y, 0)
	end
end

-- "Let go, you are about to be moved." The one entry point for anything outside the
-- climb that needs the constraints gone before it repositions the character - the
-- ForceStop remote, and ClimbLoop's own displacement guard.
--
-- Suppression is set first, and unconditionally: the player may not be climbing yet
-- but standing right next to the ladder, in which case CheckHitbox would grab it
-- during the window we're supposed to be clearing.
function ClimbMovement.ForceStop()
	suppressedUntil = os.clock() + ClimbConfig.ForceStopSuppression

	local wasClimbing = isClimbing
	-- Freefall rather than Jumping, and no push-off: they're being moved, not jumping
	-- off the wall under their own power.
	ClimbMovement.EndClimb(false, true)

	-- AlignPosition may have had a frame to pull toward the ladder before it died
	-- (MaxForce 1e7 over a teleport-sized error is a big impulse) - don't let the
	-- character carry that velocity into wherever it's about to land.
	if wasClimbing and rootPart and rootPart.Parent then
		rootPart.AssemblyLinearVelocity = Vector3.zero
		rootPart.AssemblyAngularVelocity = Vector3.zero
	end
end

local function OnCharacterAdded(char: Model)
	ClimbMovement.EndClimb() -- clean up anything tied to the old character
	character = char
	humanoid = char:WaitForChild("Humanoid") :: Humanoid
	rootPart = char:WaitForChild("HumanoidRootPart") :: BasePart
end

function ClimbMovement.ToggleClimb(wallTarget: Model)
	if isClimbing then
		ClimbMovement.EndClimb()
	else
		ClimbMovement.StartClimb(wallTarget)
	end
end

function ClimbMovement.IsClimbing()
	return isClimbing
end

function ClimbMovement.Start()
	localPlayer = Players.LocalPlayer
	if not localPlayer then
		warn("Player isn't found, can't start climbmovement")
		return
	end

	if localPlayer.Character then
		task.spawn(OnCharacterAdded, localPlayer.Character)
	end
	localPlayer.CharacterAdded:Connect(OnCharacterAdded)
end

return ClimbMovement
