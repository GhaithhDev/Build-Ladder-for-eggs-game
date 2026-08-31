--[[
	HatchPromptController

	Owns the world "Hatch" ProximityPrompt for every growing egg, across every
	base (not just the local player's own - same everyone-sees-every-base's-
	eggs scope GrowingEggScaleController already uses for growth animation).
	The server only replicates readiness via the Ready/IsHatching attributes
	(see GrowingEggsService.UpdateGrowingEgg/TryStartHatch) - the prompt itself
	is created, shown, and torn down entirely here. Triggering it just fires
	the same HatchEgg remote the UI hatch button already uses
	(GrowingEggsController.luau); the server remains the sole authority over
	whether the hatch actually starts (ownership + IsHatching checks in
	GrowingEggsService.TryStartHatch).
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local GrowingEggsConfig = require(ReplicatedStorage.Shared.Configs.GrowingEggsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

local HatchPromptController = {}

local trackedPrompts: { [Model]: ProximityPrompt } = {}

local function DestroyPrompt(eggModel: Model)
	local prompt = trackedPrompts[eggModel]
	if prompt then
		prompt:Destroy()
		trackedPrompts[eggModel] = nil
	end
end

local function CreatePrompt(eggModel: Model, eggId: string)
	local primaryPart = eggModel.PrimaryPart
	if not primaryPart or trackedPrompts[eggModel] then
		return
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "HatchPrompt"
	prompt.ActionText = GrowingEggsConfig.HATCH_PROMPT_ACTION_TEXT
	prompt.ObjectText = eggModel.Name
	prompt.HoldDuration = GrowingEggsConfig.HATCH_PROMPT_HOLD_DURATION
	prompt.MaxActivationDistance = GrowingEggsConfig.HATCH_PROMPT_MAX_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = primaryPart

	prompt.Triggered:Connect(function()
		Net:RemoteEvent(RemoteConfig.Eggs.HatchEgg.Name):FireServer(eggId)
		DestroyPrompt(eggModel)
	end)

	trackedPrompts[eggModel] = prompt
end

local function UpdatePrompt(eggModel: Model)
	local eggId = eggModel:GetAttribute("EggId")
	local isReady = eggModel:GetAttribute("Ready") == true
	local isHatching = eggModel:GetAttribute("IsHatching") == true

	if isReady and not isHatching and typeof(eggId) == "string" then
		CreatePrompt(eggModel, eggId)
	else
		DestroyPrompt(eggModel)
	end
end

local function TrackEgg(eggModel: Model)
	eggModel:GetAttributeChangedSignal("Ready"):Connect(function()
		UpdatePrompt(eggModel)
	end)
	eggModel:GetAttributeChangedSignal("IsHatching"):Connect(function()
		UpdatePrompt(eggModel)
	end)
	eggModel.Destroying:Connect(function()
		trackedPrompts[eggModel] = nil
	end)

	UpdatePrompt(eggModel)
end

local function OnDescendantAdded(descendant: Instance)
	if not descendant:IsA("Model") then
		return
	end
	if typeof(descendant:GetAttribute("EggId")) ~= "string" then
		return
	end
	TrackEgg(descendant)
end

function HatchPromptController.Start()
	local plotsFolder = Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots")

	for _, descendant in plotsFolder:GetDescendants() do
		OnDescendantAdded(descendant)
	end
	plotsFolder.DescendantAdded:Connect(OnDescendantAdded)
end

return HatchPromptController
