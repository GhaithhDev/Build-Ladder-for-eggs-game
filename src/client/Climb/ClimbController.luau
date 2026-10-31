--//Services
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

--//Configs
local ClimbConfig = require(ReplicatedStorage.Shared.Configs.ClimbConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Controllers
local MountController = require(script.Parent.Parent.Mount.MountController)

-- How long to wait on one dismount request before sending another, while a
-- mounted player keeps touching a climbable part.
local DISMOUNT_RETRY = 0.5

--//Cache
local ClimbMovement = nil
local localPlayer: Player
local character: Model?
local lastDismountRequest = 0
local ClimbController = {}

local function OnCharacterAdded(char: Model)
	ClimbMovement.EndClimb() -- clean up anything tied to the old character
	character = char
	humanoid = char:WaitForChild("Humanoid") :: Humanoid
	rootPart = char:WaitForChild("HumanoidRootPart") :: BasePart
end

-- The climb box sits on top of the character's centre: its bottom face is the
-- root's height, so nothing below the character (the ladder you're standing
-- on, the tiles you just climbed past) can grab it. Yaw-only, because the
-- root rolls up to 45° while climbing sideways and a rolled box would dip
-- back below the centre.
local function GetHitboxCFrame(pivot: CFrame): CFrame
    local look = pivot.LookVector * Vector3.new(1, 0, 1)
    if look.Magnitude < 1e-3 then
        look = Vector3.zAxis
    end
    local centre = pivot.Position + Vector3.yAxis * (ClimbConfig.ClimbHitbox.Y / 2)
    return CFrame.lookAlong(centre, look.Unit)
end

local function CheckHitbox()
    if not character then return end
    local parts = workspace:GetPartBoundsInBox(GetHitboxCFrame(character:GetPivot()), ClimbConfig.ClimbHitbox)
    
    local foundClimbPart = false
    local climbPart = nil
    for _, part in parts do
        -- Unbuilt tiles carry the tag too but sit at Climbable = false until
        -- BuildLadderController builds them, so the attribute is the real gate.
        if CollectionService:HasTag(part, Tags.ClimbPart)
            and part:GetAttribute(ClimbConfig.ClimbableAttribute) == true then
            foundClimbPart = true
            climbPart = part
            break
        end
    end
    -- A rider gets off before climbing: the mount is welded under the root
    -- with the HipHeight raised to match, so the climb waits for the server to
    -- take it away and starts on the first check after.
    if foundClimbPart and not ClimbMovement.IsClimbing() and MountController.IsMounted() then
        if os.clock() - lastDismountRequest > DISMOUNT_RETRY then
            lastDismountRequest = os.clock()
            MountController.RequestDismount()
        end
        return
    end
    if ClimbMovement.IsClimbing() ~= foundClimbPart then 
        ClimbMovement.ToggleClimb(climbPart and climbPart.Parent)
    end
end

function ClimbController.Start(controllers)
    ClimbMovement = controllers.ClimbMovement
    localPlayer = Players.LocalPlayer
	if not localPlayer then
		warn("Player isn't found, can't start climbmovement")
		return
	end

    if localPlayer.Character then
		task.spawn(OnCharacterAdded, localPlayer.Character)
	end
	localPlayer.CharacterAdded:Connect(OnCharacterAdded)

    RunService.PostSimulation:Connect(CheckHitbox)

    -- Jump (space / mobile button / gamepad A) forces the player off the wall
    UserInputService.JumpRequest:Connect(function()
        if ClimbMovement.IsClimbing() then
            ClimbMovement.EndClimb(true)
        end
    end)

    -- The server is about to PivotTo this character (the night pull-back, a HUD
    -- teleport). The climb constraints live on our own root part, so only we can get
    -- them out of the way - and EndClimb is also what restores CanCollide, which the
    -- character needs before it lands anywhere.
    Net:Connect(RemoteConfig.Climb.ForceStop.Name, function()
        ClimbMovement.ForceStop()
    end)

end

return ClimbController