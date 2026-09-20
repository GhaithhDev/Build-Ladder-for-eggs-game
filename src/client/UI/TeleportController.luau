--[[
	TeleportController

	Wires HUD.Teleport's Trees / Shops / Pen buttons to Teleport.Request. The
	move itself is the server's (PlayerTeleportService) - there's no client
	prediction, it just fires the button's name as the destination and plays
	the click.

	The whole frame hides while the character is carrying an egg: the server
	refuses those requests anyway (teleporting into the Bases zone would claim
	the egg), so the buttons shouldn't be offered. CarryEggsController drives
	that through SetCarrying, the same way it drives DangerCornersController.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TeleportConfig = require(ReplicatedStorage.Shared.Configs.TeleportConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Controllers
local SoundController = require(script.Parent.Parent.Sound.SoundController)

local localPlayer = Players.LocalPlayer

local TeleportController = {}

local teleportFrame: Frame
local isCarrying = false

-- exposed so CarryEggsController can hide the buttons while an egg is carried
function TeleportController.SetCarrying(carrying: boolean)
	if carrying == isCarrying then
		return
	end
	isCarrying = carrying
	teleportFrame.Visible = not isCarrying
end

-- runs during the synchronous Init phase (not Start) so teleportFrame is
-- guaranteed to be set before CarryEggsController's Start can call
-- SetCarrying - same reason DangerCornersController resolves its GUI in Init
function TeleportController.Init()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	teleportFrame = playerGui:WaitForChild("HUD"):WaitForChild("Teleport") :: Frame
	teleportFrame.Visible = true
end

function TeleportController.Start()
	local requestRemote = Net:RemoteEvent(RemoteConfig.Teleport.Request.Name)

	for destination in TeleportConfig.Destinations do
		local button = teleportFrame:WaitForChild(destination) :: GuiButton
		button.Activated:Connect(function()
			SoundController.PlayLocalSound(SoundService.SFX.Click)
			requestRemote:FireServer(destination)
		end)
	end
end

return TeleportController
