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

	The prompt hangs off an Attachment at the egg's bounding-box centre and its
	activation radius grows with the egg, because EggScale spans a wide range
	and most egg templates root on an off-centre shell fragment - a fixed radius
	measured from PrimaryPart leaves a large egg reachable from one side only.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")

--//Configs
local GrowingEggsConfig = require(ReplicatedStorage.Shared.Configs.GrowingEggsConfig)
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

local HatchPromptController = {}

local trackedPrompts: { [Model]: ProximityPrompt } = {}

-- Separate from trackedPrompts (which only holds eggs that currently show one)
-- so a model streaming back in isn't wired up a second time - with
-- workspace.StreamingEnabled on, DescendantAdded fires again for the same egg
-- every time the player returns to its base.
local trackedEggs: { [Model]: boolean } = {}

-- How long to wait before re-checking a prompt the player just triggered. Long
-- enough for the server's IsHatching to come back on a successful hatch, short
-- enough that a refused one is usable again almost immediately.
local RETRIGGER_RECHECK_DELAY = 1

local UpdatePrompt

local function DestroyPrompt(eggModel: Model)
	local prompt = trackedPrompts[eggModel]
	if prompt then
		-- Read before the Destroy nils it out: the Attachment CreatePrompt hung
		-- the prompt on is ours too, and goes with it.
		local attachment = prompt.Parent
		prompt:Destroy()
		if attachment and attachment:IsA("Attachment") then
			attachment:Destroy()
		end
		trackedPrompts[eggModel] = nil
	end
end

local function CreatePrompt(eggModel: Model, eggId: string)
	if trackedPrompts[eggModel] then
		return
	end

	local primaryPart = eggModel.PrimaryPart
	if not primaryPart then
		-- Streaming delivers a model's parts progressively, so PrimaryPart is
		-- routinely nil for a frame or two after the model shows up. Ready is
		-- usually already true by then (a restored, fully-grown egg), and it
		-- never changes again - so without this the prompt would never appear.
		eggModel:GetPropertyChangedSignal("PrimaryPart"):Once(function()
			UpdatePrompt(eggModel)
		end)
		return
	end

	-- Hung off the bounding-box centre rather than PrimaryPart itself: most egg
	-- templates root on an arbitrary shell fragment sitting well off centre, and
	-- EggScale multiplies that offset along with the whole model. The radius
	-- grows with the egg for the same reason - the config value is the clearance
	-- past the egg's edge, so a big egg stays reachable from every side rather
	-- than only from whichever side its root part happens to face.
	local boundingCFrame, size = eggModel:GetBoundingBox()
	local attachment = Instance.new("Attachment")
	attachment.Name = "HatchPromptAttachment"
	attachment.Position = primaryPart.CFrame:PointToObjectSpace(boundingCFrame.Position)
	attachment.Parent = primaryPart

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "HatchPrompt"
	prompt.ActionText = GrowingEggsConfig.HATCH_PROMPT_ACTION_TEXT
	prompt.ObjectText = eggModel.Name
	prompt.HoldDuration = GrowingEggsConfig.HATCH_PROMPT_HOLD_DURATION
	prompt.MaxActivationDistance = GrowingEggsConfig.HATCH_PROMPT_MAX_DISTANCE
		+ math.max(size.X, size.Z) / 2
	prompt.RequiresLineOfSight = false
	prompt.Parent = attachment

	prompt.Triggered:Connect(function()
		Net:RemoteEvent(RemoteConfig.Eggs.HatchEgg.Name):FireServer(eggId)
		-- Disabled rather than destroyed: it still can't be triggered twice,
		-- but the server is free to refuse (TryStartHatch's ownership and
		-- IsHatching guards), and a refusal changes no attribute - so the
		-- re-check below is the only thing that can bring the prompt back.
		prompt.Enabled = false
		task.delay(RETRIGGER_RECHECK_DELAY, function()
			if prompt.Parent then
				prompt.Enabled = true
				UpdatePrompt(eggModel)
			end
		end)
	end)

	trackedPrompts[eggModel] = prompt
end

function UpdatePrompt(eggModel: Model)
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
	if trackedEggs[eggModel] then
		return
	end
	trackedEggs[eggModel] = true

	eggModel:GetAttributeChangedSignal("Ready"):Connect(function()
		UpdatePrompt(eggModel)
	end)
	eggModel:GetAttributeChangedSignal("IsHatching"):Connect(function()
		UpdatePrompt(eggModel)
	end)
	eggModel.Destroying:Connect(function()
		trackedPrompts[eggModel] = nil
		trackedEggs[eggModel] = nil
	end)

	UpdatePrompt(eggModel)
end

-- Gated on the containing folder rather than on the EggId attribute: the
-- attribute is the thing that identifies the egg to the server, but reading it
-- here would mean rejecting - permanently, there's no retry - any model whose
-- attributes haven't landed yet. UpdatePrompt reads EggId at the point it's
-- actually needed instead.

local function IsOwner(base: Instance)
	local localPlayer = Players.LocalPlayer
	if not localPlayer then return end 
	return base:GetAttribute(PlotConfig.OWNER_ATTRIBUTE) == localPlayer.UserId
end

local function OnDescendantAdded(descendant: Instance)
	if not descendant:IsA("Model") then
		return
	end
	if not descendant.Parent or descendant.Parent.Name ~= "GrowingEggs" then
		return
	end
	if not descendant.Parent.Parent or not IsOwner(descendant.Parent.Parent) then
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
