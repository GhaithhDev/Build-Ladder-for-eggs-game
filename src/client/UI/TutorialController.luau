--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")

--//Rerfrences
local tutorialBeam = ReplicatedStorage.Shared.Assets.Tutorial.TutorialBeam

--//UI
local tutorialFrame = nil
local tutorialText = nil

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local GrowingEggGuiController = require(script.Parent.Parent.Eggs.GrowingEggGuiController)

local sectionsOrder = TutorialConfig.Sections
local WAIT_FOR_EGG_SECONDS = 3

--//Cache
local localPlayer = nil
local tutorialInfo = nil
local activeTutorial = nil
local character = nil
local renderConnection = nil
local closestEgg = nil
local playerBase = nil
local activeGrowingEgg = nil
local closestDistance = math.huge
local TutorialController = {}
local functionBySection = {}

--//Utils
local function UpdateClosestEgg()
	closestDistance = math.huge
	closestEgg = nil
	for _, nestModel in workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Eggs"):GetChildren() do
		if not nestModel or not nestModel.PrimaryPart then
			continue
		end
		local distance = (character:GetPivot().Position - nestModel:GetPivot().Position).Magnitude
		if distance < closestDistance or not closestEgg or not closestEgg.PrimaryPart then
			closestDistance = distance
			closestEgg = nestModel
		end
	end
end

local function GetPlayerBase()
	for _, base in workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots"):GetChildren() do
		if base:GetAttribute("Owner") == localPlayer.UserId and base:IsA("Folder") then
			return base
		end
	end
end

local function WaitUntilBase()
	while not playerBase do
		playerBase = GetPlayerBase()
		if not playerBase then
			task.wait()
		end
	end
end

local function ClearBeam()
	if character and character:FindFirstChild("TutorialBeam") then
		character:FindFirstChild("TutorialBeam"):Destroy()
	end
end

local function HookBeamTo(part)
	if not character then
		return
	end
	local beam = character:FindFirstChild("TutorialBeam") or tutorialBeam:Clone()
	beam.Parent = character
	beam.Attachment0 = character:FindFirstChild("HumanoidRootPart"):FindFirstChildWhichIsA("Attachment")
	beam.Attachment1 = part:FindFirstChildWhichIsA("Attachment") or Instance.new("Attachment", part)
end

local function UpdateStealSection()
	if not closestEgg or not closestEgg.PrimaryPart then
		return
	end
	HookBeamTo(closestEgg.PrimaryPart)
end

local function WaitUntilGrowingEgg(growingEggsFolder)
	local elapsedTime = 0
	while not activeGrowingEgg and elapsedTime < WAIT_FOR_EGG_SECONDS do
		activeGrowingEgg = growingEggsFolder:FindFirstChildWhichIsA("Model")
		if not activeGrowingEgg then
			task.wait(.1)
			elapsedTime += .1
		else 
			return true	
		end
	end
	return false 
end

local function FillFirstGrowingEgg()
	if not playerBase or not playerBase:WaitForChild("GrowingEggs") then 
		warn('player base is not found')
		return
	end
	local isFound = WaitUntilGrowingEgg(playerBase.GrowingEggs)
	if not isFound then 
		warn("An egg isn't found in player base")
		return
	end
end


functionBySection["Steal"] = function()
	tutorialText.Text = "Steal an Egg."
	tutorialFrame.Visible = true
	UpdateStealSection()
end

functionBySection["Escape"] = function()
    tutorialText.Text = "Escape with an egg."
    tutorialFrame.Visible = true
end

functionBySection["PlaceEgg"] = function()
	tutorialText.Text = "Place the Egg."
	tutorialFrame.Visible = true
	local targetPoint = playerBase:FindFirstChildWhichIsA("Model").PrimaryPart
	HookBeamTo(targetPoint)
end

functionBySection["WaitEgg"] = function()
    tutorialText.Text = "Wait for the egg to hatch"
    tutorialFrame.Visible = true
	FillFirstGrowingEgg()
end

functionBySection["HatchEgg"] = function()
    tutorialText.Text = "Hatch the Egg!"
    tutorialFrame.Visible = true
	HookBeamTo(activeGrowingEgg.PrimaryPart)
end

functionBySection["PlacePet"] = function()
	tutorialText.Text = "Place the Pet in your Pen."
	tutorialFrame.Visible = true
	local targetPoint = playerBase:FindFirstChildWhichIsA("Model").PrimaryPart
	HookBeamTo(targetPoint)
end

local function Update()
	if activeTutorial == "Steal" then
		UpdateClosestEgg()
		UpdateStealSection()
	elseif activeTutorial == "WaitEgg" then
		if not activeGrowingEgg or not activeGrowingEgg.Parent then
			return
		end
		local secondsLeft = GrowingEggGuiController.GetSecondsLeft(activeGrowingEgg)
		if not secondsLeft then
			return -- billboard hasn't rendered yet; keep the static section text
		end
		if secondsLeft <= 0 then
			tutorialText.Text = "Egg is ready!"
		else
			tutorialText.Text = `Wait for the egg to hatch {secondsLeft}s`
		end
	end
end

local function OnSectoinCompleted()
	activeTutorial = nil

	for _, sectionName in sectionsOrder do
		if not tutorialInfo[sectionName] then
			activeTutorial = sectionName
			break
		end
	end

	ClearBeam()

	if not activeTutorial then
		tutorialFrame.Visible = false
		if renderConnection then
			renderConnection:Disconnect()
		end
	end
end

function TutorialController.Starte(controllers)
	localPlayer = Players.LocalPlayer
	
	tutorialFrame = localPlayer:WaitForChild("PlayerGui")
	:WaitForChild("Main"):WaitForChild("Frames"):WaitForChild("Tutorial")	
	
	tutorialText = tutorialFrame:WaitForChild("TextLabel")

	tutorialInfo = Net:RemoteFunction(RemoteConfig.Tutorial.GetTutorialData.Name):InvokeServer()
	if not tutorialInfo then
		warn("Tutorial data cannot be found")
		return
	end
	if tutorialInfo == "Completed" then
		print(`Player have completed the tutorial in previous sessions `)
		return
	end
	print(tutorialInfo)
	character = localPlayer.Character or localPlayer.CharacterAdded:Wait()
	localPlayer.CharacterAdded:Connect(function(char)
		character = char
	end)

	Net:RemoteEvent(RemoteConfig.Tutorial.TutorialInfoUpdated.Name).OnClientEvent:Connect(function(newTutorialInfo)
		SoundController.PlayLocalSound(SoundService.SFX.sparkles)
		tutorialInfo = newTutorialInfo
		OnSectoinCompleted()
		if activeTutorial then
			functionBySection[activeTutorial]()
		end
	end)

	OnSectoinCompleted()

	renderConnection = RunService.RenderStepped:Connect(Update)
	WaitUntilBase()

	if activeTutorial then
		functionBySection[activeTutorial]()
	end
end

return TutorialController
