--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Pacakges
local Trove = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Packages"):WaitForChild("Trove"))
local ModelUtils = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Packages"):WaitForChild("ModelUtils"))
local PartUtils = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Packages"):WaitForChild("PartUtils"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Packages"):WaitForChild("NumberFormat"))

--//CONSTS
local MOVE_AMOUNT = 6
local ANIMATION_DURATION = 3

--//Cache
local SpeedIncreaseGuiTemplate = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Assets")
    :WaitForChild("BillBoards"):WaitForChild("SpeedIncreaseGui")
local localPlayer = Players.LocalPlayer

local SpeedIncreaseOverHeadController = {}

local function RunSpeedIncreaseAnimation(amount: number)
    local character = localPlayer.Character
    if not character or not character.PrimaryPart then
        return
    end

    local trove = Trove.new()

    local topPosition = ModelUtils.GetModelTop(character)
    local newPart = PartUtils.createInvisiblePart()
    trove:Add(newPart)
    newPart.Position = topPosition

    local newGui = SpeedIncreaseGuiTemplate:Clone()
    trove:Add(newGui)
    newGui.SpeedIncreaseAmount.Text = `+{NumberFormat.Format(amount)} Speed`
    newGui.Adornee = newPart
    newGui.Parent = newPart

    local tweenInfo = TweenInfo.new(ANIMATION_DURATION, Enum.EasingStyle.Linear, Enum.EasingDirection.In)

    --movingAnimation
    local movingDirection = Vector3.new(math.random(-1,1),1,math.random(-1,1)).Unit
    TweenService:Create(
        newPart,
        tweenInfo,
        {Position = topPosition + movingDirection * MOVE_AMOUNT * ANIMATION_DURATION}
    ):Play()

    --fadingAnimation
    TweenService:Create(newGui.SpeedIncreaseAmount, tweenInfo, {TextTransparency = 1}):Play()
    TweenService:Create(newGui.SpeedIncreaseAmount.UIStroke, tweenInfo, {Transparency = 1}):Play()
    TweenService:Create(newGui.ImageLabel, tweenInfo, {ImageTransparency = 1}):Play()

    task.delay(ANIMATION_DURATION, function()
        trove:Destroy()
    end)
end

function SpeedIncreaseOverHeadController.Start()
    local playerData = localPlayer:WaitForChild("PlayerData")
    local speedValue = playerData:WaitForChild("Speed") :: NumberValue

    -- Seeded before connecting so the initial data sync's value doesn't read as a gain.
    local lastSpeed = speedValue.Value

    speedValue:GetPropertyChangedSignal("Value"):Connect(function()
        local delta = speedValue.Value - lastSpeed
        lastSpeed = speedValue.Value
        if delta <= 0 then
            return
        end
        RunSpeedIncreaseAnimation(delta)
    end)
end

return SpeedIncreaseOverHeadController
