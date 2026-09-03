--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Pacakges 
local Trove = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Packages"):WaitForChild("Trove"))
local InstanceUtils = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Packages"):WaitForChild("InstanceUtils"))
local ModelUtils = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Packages"):WaitForChild("ModelUtils"))
local PartUtils = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Packages"):WaitForChild("PartUtils"))

--//CONSTS
local MOVE_AMOUNT = 6

--//Cache
local SleepingGuiTemplate = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Assets")
    :WaitForChild("BillBoards"):WaitForChild("SleepingGui")
local eggGuardsFolder = nil
local activeGuards = {}

local SleepingOverHeadController = {}

local function RunSleepingGuiAnimaitonForGuard(guard: Model)
    local trove = Trove.new()

    local topPosition = ModelUtils.GetModelTop(guard)
    local newPart = PartUtils.createInvisiblePart()
    trove:Add(newPart)
    newPart.Position = topPosition

    local newGui = SleepingGuiTemplate:Clone()
    trove:Add(newGui)
    newGui.Adornee = newPart
    newGui.Parent = newPart

    --movingAnimation
    local movingDirection = Vector3.new(math.random(-1,1),1,math.random(-1,1)).Unit
    TweenService:Create(
        newPart,
        TweenInfo.new(3, Enum.EasingStyle.Linear, Enum.EasingDirection.In),
        {Position = topPosition + movingDirection * MOVE_AMOUNT * 3}
    ):Play()

    --fadingAnimation
    TweenService:Create(
        newGui.SleepingIcon,
        TweenInfo.new(3, Enum.EasingStyle.Linear, Enum.EasingDirection.In),
        {ImageTransparency = 1}
    ):Play()

    task.delay(3, function()
        trove:Destroy()
    end)
end

local function RunSleepingGuiAnimatinsForGuards()
    while task.wait(1) do
        for _, guard in ipairs(activeGuards) do
           local isRendered = guard:FindFirstChild("HumanoidRootPart") and guard.PrimaryPart
           if not isRendered then
                continue
           end
           local isSleeping = guard:GetAttribute("Mode") == "Idle"
           if not isSleeping then
                continue
           end
           RunSleepingGuiAnimaitonForGuard(guard)
        end
    end

end

local function SetupEggGuard(guard: Model)
    table.insert(activeGuards,guard)
end

local function SetupEggGuardsFolder(folder: Folder)
    eggGuardsFolder = folder
    for _, child in ipairs(folder:GetChildren()) do
       SetupEggGuard(child)
    end
    folder.ChildAdded:Connect(SetupEggGuard)
end

local function GetEggGuardsFolder()
    InstanceUtils.ObserveChild(workspace.Functional.Spawns, "EggGuards", function(folder)
        SetupEggGuardsFolder(folder)
    end)
end

function SleepingOverHeadController.Start()
    
    GetEggGuardsFolder()
    task.spawn(RunSleepingGuiAnimatinsForGuards)
end

return SleepingOverHeadController