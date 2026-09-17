--!strict
--[[
	TreeSwingRelayController

	Tells the server about your axe swings so everyone nearby sees your arm swing too,
	and plays other players' swings on this device. Port of the mining system's Network
	module over the project's Net RemoteEvents.

	Trees are client-only, so there is no tree to bounce on the receiving end - only the
	arm swing and its sound. Your own swings never wait on this: AxeController plays
	them straight away.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Controllers
local AxeSwing = require(script.Parent.AxeSwing)
local TreeSounds = require(script.Parent.TreeSounds)

--//Cache
local swingEvent: RemoteEvent? = nil

local TreeSwingRelayController = {}

local function OnOtherSwing(swingerUserId: any)
	if typeof(swingerUserId) ~= "number" then
		return
	end
	local swinger = Players:GetPlayerByUserId(swingerUserId)
	if not swinger or swinger == Players.LocalPlayer then
		return
	end
	-- their character might not be loaded here (far away, streaming): nothing to show then
	local character = swinger.Character
	if not character then
		return
	end
	AxeSwing.Play(character, false)
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		TreeSounds.PlayOn("Swing", root)
	end
end

function TreeSwingRelayController.SendSwing()
	if swingEvent then
		swingEvent:FireServer()
	end
end

function TreeSwingRelayController.Start()
	swingEvent = Net:RemoteEvent(RemoteConfig.Trees.Swing.Name)
	Net:Connect(RemoteConfig.Trees.Swing.Name, OnOtherSwing)
end

return TreeSwingRelayController
