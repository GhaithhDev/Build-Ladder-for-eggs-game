--[[
	TutorialController

	Walks a new player through TutorialConfig.Sections, in order, showing the banner
	(Main.Frames.Tutorial) and guiding them to each step's target with both the 3D
	TutorialBeam (character -> target) and an ObjectiveIndicator arrow with the focus
	overlay. The server (TutorialService) owns progress: it tells us which sections are
	done over TutorialInfoUpdated and we show the first one that isn't.

	Targets that can change under the player (nearest choppable tree, nearest egg, the
	egg that's ready) are re-picked every TutorialConfig.TargetRefreshInterval seconds
	from one RenderStepped loop, which also ticks the WaitEgg countdown.
]]

--//Services
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

--//References
local tutorialBeam = ReplicatedStorage.Shared.Assets.Tutorial.TutorialBeam

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Controllers
local GrowingEggGuiController = require(script.Parent.Parent.Eggs.GrowingEggGuiController)
local HideHUDController = require(script.Parent.HideHUDController)
local ObjectiveIndicatorController = require(script.Parent.ObjectiveIndicatorController)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local TreadmillController = require(script.Parent.Parent.Plot.TreadmillController)
local TreeController = require(script.Parent.Parent.Trees.TreeController)

local localPlayer = Players.LocalPlayer
local sectionsOrder = TutorialConfig.Sections

local TutorialController = {}

--//UI
local tutorialFrame: Frame
local tutorialText: TextLabel

--//Cache
local tutorialInfo = nil
local activeTutorial: string? = nil
local character: Model? = nil
local renderConnection: RBXScriptConnection? = nil
local playerBase: Instance? = nil
local currentTarget: Instance? = nil -- what the beam and the indicator point at right now
local nextTargetRefresh = 0

------------------------------------------------------------------------
-- Lookups
------------------------------------------------------------------------

local function CharacterPosition(): Vector3?
	return if character then character:GetPivot().Position else nil
end

local function GetPlayerBase(): Instance?
	for _, base in Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots"):GetChildren() do
		if base:GetAttribute("Owner") == localPlayer.UserId and base:IsA("Folder") then
			return base
		end
	end
	return nil
end

local function WaitUntilBase()
	while not playerBase do
		playerBase = GetPlayerBase()
		if not playerBase then
			task.wait()
		end
	end
end

-- The PlotLevelN model (the pen itself), not the UpgradeSign that sits next to it.
local function GetBaseModel(): Model?
	if not playerBase then
		return nil
	end
	for _, child in playerBase:GetChildren() do
		if child:IsA("Model") and child.Name:match("^PlotLevel") then
			return child
		end
	end
	return playerBase:FindFirstChildWhichIsA("Model")
end

local function NearestTree(): Model?
	local origin = CharacterPosition()
	if not origin then
		return nil
	end
	local best: Model? = nil
	local bestDistance = math.huge
	for _, tree in CollectionService:GetTagged(Tags.Tree) do
		if tree:IsA("Model") and TreeController.IsChoppable(tree) then
			local distance = (tree:GetPivot().Position - origin).Magnitude
			if distance < bestDistance then
				best, bestDistance = tree, distance
			end
		end
	end
	return best
end

-- Eggs sit inside nest models under Spawns.Eggs (dropped ones directly in the folder);
-- the egg model is the one carrying the EggName attribute.
local function NearestEgg(): Model?
	local origin = CharacterPosition()
	local functional = Workspace:FindFirstChild("Functional")
	local spawns = functional and functional:FindFirstChild("Spawns")
	local eggsFolder = spawns and spawns:FindFirstChild("Eggs")
	if not origin or not eggsFolder then
		return nil
	end
	local best: Model? = nil
	local bestDistance = math.huge
	for _, descendant in eggsFolder:GetDescendants() do
		if descendant:IsA("Model") and descendant:GetAttribute("EggName") ~= nil then
			local distance = (descendant:GetPivot().Position - origin).Magnitude
			if distance < bestDistance then
				best, bestDistance = descendant, distance
			end
		end
	end
	return best
end

-- The egg growing in our base: a Ready one if there is one, else the first.
local function GrowingEgg(): Model?
	local folder = playerBase and playerBase:FindFirstChild("GrowingEggs")
	if not folder then
		return nil
	end
	local first: Model? = nil
	for _, egg in folder:GetChildren() do
		if egg:IsA("Model") then
			if egg:GetAttribute("Ready") then
				return egg
			end
			first = first or egg
		end
	end
	return first
end

-- The client-spawned treadmill model, or its marker part before it exists.
local function TreadmillTarget(): Instance?
	local model = TreadmillController.GetTreadmillModel()
	if model then
		return model
	end
	local plotNumber = playerBase and playerBase.Name:match("%d+")
	local functional = Workspace:FindFirstChild("Functional")
	local markersFolder = functional and functional:FindFirstChild("BaseItemsSpawnCFrames")
	local markers = plotNumber and markersFolder and markersFolder:FindFirstChild(plotNumber)
	return markers and markers:FindFirstChild("TreadmillCFrame")
end

------------------------------------------------------------------------
-- Beam + indicator
------------------------------------------------------------------------

local function ClearBeam()
	local beam = character and character:FindFirstChild("TutorialBeam")
	if beam then
		beam:Destroy()
	end
end

local function HookBeamTo(part: BasePart)
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	local rootAttachment = rootPart and rootPart:FindFirstChildWhichIsA("Attachment")
	if not character or not rootAttachment then
		return
	end
	local beam = character:FindFirstChild("TutorialBeam") or tutorialBeam:Clone()
	beam.Parent = character
	beam.Attachment0 = rootAttachment
	beam.Attachment1 = part:FindFirstChildWhichIsA("Attachment") or Instance.new("Attachment", part)
end

local function PartOf(target: Instance): BasePart?
	if target:IsA("BasePart") then
		return target
	elseif target:IsA("Model") then
		return target.PrimaryPart or target:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local function ClearTarget()
	if currentTarget then
		ObjectiveIndicatorController.Stop(currentTarget)
		currentTarget = nil
	end
	ClearBeam()
end

local function SetTarget(target: Instance?, sectionName: string, showBox: boolean)
	if target == currentTarget then
		return
	end
	ClearTarget()
	if not target then
		return
	end
	currentTarget = target
	ObjectiveIndicatorController.Point(target, {
		Label = TutorialConfig.IndicatorLabel[sectionName],
		ShowBox = showBox,
		Focus = true,
	})
	local part = PartOf(target)
	if part then
		HookBeamTo(part)
	end
end

-- What each section points at, and whether the indicator should box it (the base is
-- the whole floor, so no box there).
local sectionTargets: { [string]: () -> (Instance?, boolean) } = {
	ChopTrees = function()
		return NearestTree(), true
	end,
	Steal = function()
		return NearestEgg(), true
	end,
	PlaceEgg = function()
		return GetBaseModel().PrimaryPart, false
	end,
	HatchEgg = function()
		return GrowingEgg(), true
	end,
	PlacePet = function()
		return GetBaseModel().PrimaryPart, false
	end,
	Treadmill = function()
		return TreadmillTarget(), true
	end,
}

local function RefreshTarget()
	local pick = activeTutorial and sectionTargets[activeTutorial]
	if not pick then
		ClearTarget()
		return
	end
	local target, showBox = pick()
	SetTarget(target, activeTutorial :: string, showBox)
end

-- Drops the player at Functional.StartTutorialCFrame and turns the camera toward the
-- nearest tree, so the first thing a new player sees is what the arrow points at.
local function TeleportToTutorialStart()
	local functional = Workspace:FindFirstChild("Functional")
	local marker = functional and functional:FindFirstChild("StartTutorialCFrame")
	local root = character and character:WaitForChild("HumanoidRootPart", 5)
	if not (marker and marker:IsA("BasePart") and character and root and root:IsA("BasePart")) then
		return
	end
	character:PivotTo(marker.CFrame)
	root.AssemblyLinearVelocity = Vector3.zero

	-- trees are client-spawned as their spawn parts stream in; give them a moment
	local tree = NearestTree()
	local waited = 0
	while not tree and waited < 2 do
		waited += task.wait(0.1)
		tree = NearestTree()
	end
	local camera = Workspace.CurrentCamera
	if not tree or not camera then
		return
	end

	-- the default camera reads its look direction back from Camera.CFrame each frame, so
	-- one write (after it has followed the teleport) is enough to face the tree; it keeps
	-- its own zoom and re-places itself behind the character from there
	task.wait()
	local focus = root.Position + Vector3.new(0, 2, 0)
	local toTree = (tree:GetPivot().Position - focus) * Vector3.new(1, 0, 1)
	if toTree.Magnitude < 1e-3 then
		return
	end
	local look = toTree.Unit
	camera.CFrame = CFrame.lookAt(focus - look * 12 + Vector3.new(0, 4, 0), focus + look * 30)
end

-- Runs once, when a section becomes the active one.
local sectionEnter: { [string]: () -> () } = {
	ChopTrees = TeleportToTutorialStart,
}

------------------------------------------------------------------------
-- Sections
------------------------------------------------------------------------

local function ShowSection(sectionName: string)
	tutorialText.Text = TutorialConfig.Text[sectionName] or sectionName
	tutorialFrame.Visible = true
	nextTargetRefresh = 0
	local onEnter = sectionEnter[sectionName]
	if onEnter then
		task.spawn(onEnter) -- may yield (waits for trees / a frame); don't hold up the section swap
	end
	RefreshTarget()
end

local function Update()
	local now = os.clock()
	if now >= nextTargetRefresh then
		nextTargetRefresh = now + TutorialConfig.TargetRefreshInterval
		RefreshTarget()
	end

	if activeTutorial == "WaitEgg" then
		local egg = GrowingEgg()
		local secondsLeft = egg and GrowingEggGuiController.GetSecondsLeft(egg)
		if not secondsLeft then
			return -- no egg yet / billboard hasn't rendered; keep the static section text
		end
		if secondsLeft <= 0 then
			tutorialText.Text = "Egg is ready!"
		else
			tutorialText.Text = `{TutorialConfig.Text.WaitEgg} {secondsLeft}s`
		end
	end
end

local function OnSectionCompleted()
	activeTutorial = nil
	for _, sectionName in sectionsOrder do
		if not tutorialInfo[sectionName] then
			activeTutorial = sectionName
			break
		end
	end

	ClearTarget()

	-- The HUD stays out of the way for the whole tutorial (and Tab can't bring it
	-- back); it comes back with the last section.
	HideHUDController.SetForcedHidden(activeTutorial ~= nil)

	if not activeTutorial then
		tutorialFrame.Visible = false
		if renderConnection then
			renderConnection:Disconnect()
			renderConnection = nil
		end
	end
end

function TutorialController.Start()
	tutorialFrame = localPlayer:WaitForChild("PlayerGui"):WaitForChild("Main"):WaitForChild("Frames"):WaitForChild("Tutorial")
	tutorialText = tutorialFrame:WaitForChild("TextLabel")

	tutorialInfo = Net:RemoteFunction(RemoteConfig.Tutorial.GetTutorialData.Name):InvokeServer()
	if not tutorialInfo then
		warn("Tutorial data cannot be found")
		return
	end
	if tutorialInfo == "Completed" then
		return
	end

	character = localPlayer.Character or localPlayer.CharacterAdded:Wait()
	localPlayer.CharacterAdded:Connect(function(newCharacter)
		character = newCharacter
		-- the beam died with the old character; re-pick on the next tick
		ClearTarget()
		nextTargetRefresh = 0
	end)

	Net:RemoteEvent(RemoteConfig.Tutorial.TutorialInfoUpdated.Name).OnClientEvent:Connect(function(newTutorialInfo)
		SoundController.PlayLocalSound(SoundService.SFX.sparkles)
		tutorialInfo = newTutorialInfo
		OnSectionCompleted()
		if activeTutorial then
			ShowSection(activeTutorial)
		end
	end)

	OnSectionCompleted()
	if not activeTutorial then
		return
	end

	renderConnection = RunService.RenderStepped:Connect(Update)
	WaitUntilBase()
	if activeTutorial then
		ShowSection(activeTutorial)
	end
end

return TutorialController
