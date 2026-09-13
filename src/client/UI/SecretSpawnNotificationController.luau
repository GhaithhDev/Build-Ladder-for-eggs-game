--[[
	SecretSpawnNotificationController

	Listens for the server's SecretEggSpawned remote (fired by AreaEggsService
	whenever a fresh nest roll lands a Secret-rarity egg) and, for every player,
	stamps a clone of Main.Notifications.NotificationsFrame.SecretSpawnTemplate
	into the shared toast stack and posts a system chat message naming the egg
	and area.

	Each spawn gets its own clone, so several Secrets landing at once (a night
	reset re-rolls every nest together) stack alongside the generic toasts and
	animate independently instead of queueing.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TextChatService = game:GetService("TextChatService")
local TweenService = game:GetService("TweenService")

--//Configs
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local GuiFadeUtils = require(ReplicatedStorage.Shared.Packages.GuiFadeUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local SoundController = require(script.Parent.Parent.Sound.SoundController)

local localPlayer = Players.LocalPlayer

local ENTER_TIME = 0.5
local HOLD_TIME = 4
local EXIT_TIME = 0.3
local SHRUNK_SCALE = 0.6

-- The template has two labels named "Text" ("A" and "Egg spawned in"), so the
-- one that takes the egg name is picked by its slot in the UIListLayout.
local SPAWNED_IN_LAYOUT_ORDER = 3

local SecretSpawnNotificationController = {}

local notificationsFrame: Frame
local template: Frame
local areasGradientFolder: Folder
local generalChannel: TextChannel

-- AreasGradient's children don't all spell their area the way
-- EggsConfig.AreaOrder does ("Green Fields" / "Wetlands"), so compare with
-- case and spaces stripped from both sides.
local function NormalizeName(name: string): string
	return string.lower((string.gsub(name, "%s", "")))
end

local function FindAreaGradient(areaName: string): UIGradient?
	local wanted = NormalizeName(areaName)
	for _, gradient in areasGradientFolder:GetChildren() do
		if gradient:IsA("UIGradient") and NormalizeName(gradient.Name) == wanted then
			return gradient
		end
	end
	return nil
end

local function ApplyAreaGradient(areaNameLabel: TextLabel, areaName: string)
	for _, child in areaNameLabel:GetChildren() do
		if child:IsA("UIGradient") then
			child:Destroy()
		end
	end

	local gradient = FindAreaGradient(areaName)
	if gradient then
		gradient:Clone().Parent = areaNameLabel
	end
end

local function FindSpawnedInLabel(notif: Frame): TextLabel?
	for _, child in notif:GetChildren() do
		if child:IsA("TextLabel") and child.LayoutOrder == SPAWNED_IN_LAYOUT_ORDER then
			return child
		end
	end
	return nil
end

local function EnsureUIScale(instance: GuiObject): UIScale
	local uiScale = instance:FindFirstChildOfClass("UIScale")
	if not uiScale then
		uiScale = Instance.new("UIScale")
		uiScale.Parent = instance
	end
	return uiScale
end

local function ShowToast(eggName: string, areaName: string)
	local notif = template:Clone()

	local spawnedInLabel = FindSpawnedInLabel(notif)
	if spawnedInLabel then
		spawnedInLabel.Text = `{eggName} spawned in`
	end

	local areaNameLabel = notif:WaitForChild("AreaName") :: TextLabel
	areaNameLabel.Text = areaName
	ApplyAreaGradient(areaNameLabel, areaName)

	local fadableProps = GuiFadeUtils.CollectFadableProperties(notif)
	local uiScale = EnsureUIScale(notif)

	uiScale.Scale = SHRUNK_SCALE
	GuiFadeUtils.SnapFadableProperties(fadableProps, 1)
	notif.Visible = true
	notif.Parent = notificationsFrame

	SoundController.PlayLocalSound(SoundService.SFX:FindFirstChild("Success"))

	local enterTween = TweenService:Create(
		uiScale,
		TweenInfo.new(ENTER_TIME, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out),
		{ Scale = 1 }
	)
	enterTween:Play()
	GuiFadeUtils.TweenFadableProperties(fadableProps, function(entry)
		return entry.original
	end, ENTER_TIME)

	task.wait(HOLD_TIME)

	local exitTween = TweenService:Create(
		uiScale,
		TweenInfo.new(EXIT_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Scale = SHRUNK_SCALE }
	)
	exitTween:Play()
	GuiFadeUtils.TweenFadableProperties(fadableProps, function()
		return 1
	end, EXIT_TIME)

	exitTween.Completed:Wait()
	notif:Destroy()
end

-- Chat has no gradients, so the area name takes the gradient's first keypoint.
local function ColorTag(text: string, color: Color3): string
	return `<font color="#{color:ToHex()}">{text}</font>`
end

local function OnSecretEggSpawned(eggName: string, areaName: string)
	local gradient = FindAreaGradient(areaName)
	local areaText = gradient and ColorTag(areaName, gradient.Color.Keypoints[1].Value) or areaName
	local secretText = ColorTag("Secret", EggsConfig.SECRET_HIGHLIGHT_COLOR)
	generalChannel:DisplaySystemMessage(`A {secretText} {eggName} spawned in {areaText}!`)

	task.spawn(ShowToast, eggName, areaName)
end

function SecretSpawnNotificationController.Start()
	local mainGui = localPlayer:WaitForChild("PlayerGui"):WaitForChild("Main")
	notificationsFrame = mainGui:WaitForChild("Notifications"):WaitForChild("NotificationsFrame") :: Frame
	template = notificationsFrame:WaitForChild("SecretSpawnTemplate") :: Frame
	areasGradientFolder = mainGui:WaitForChild("AreasGradient") :: Folder
	generalChannel = TextChatService:WaitForChild("TextChannels"):WaitForChild("RBXGeneral") :: TextChannel

	template.Visible = false

	Net:Connect(RemoteConfig.Notifications.SecretEggSpawned.Name, OnSecretEggSpawned)
end

return SecretSpawnNotificationController
