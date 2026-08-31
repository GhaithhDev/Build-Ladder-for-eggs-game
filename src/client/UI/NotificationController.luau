--[[
	NotificationController

	Listens for the server's Notify remote (RemoteConfig.Notifications.Notify,
	fired e.g. by GroupRewardsService) and shows a toast for it. Each toast is
	its own Template clone stamped into Main.Notifications.NotificationsFrame
	(a UIListLayout container), so multiple toasts stack and animate
	independently without needing to queue or interrupt each other.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local GuiFadeUtils = require(ReplicatedStorage.Shared.Packages.GuiFadeUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local SoundUtils = require(ReplicatedStorage.Shared.Packages.SoundUtils)

local localPlayer = Players.LocalPlayer

local ENTER_TIME = 0.5
local HOLD_TIME = 3
local EXIT_TIME = 0.3
local SHRUNK_SCALE = 0.6

local MODE_NAMES = { error = "Error", success = "Success", info = "Info" }

local NotiifcationGradientsContainer = nil
local NotificationController = {}

local function EnsureUIScale(instance: GuiObject): UIScale
	local uiScale = instance:FindFirstChildOfClass("UIScale")
	if not uiScale then
		uiScale = Instance.new("UIScale")
		uiScale.Parent = instance
	end
	return uiScale
end

local function SetGradient(textLabel: TextLabel, modeName: string)
	NotiifcationGradientsContainer[modeName]:Clone().Parent = textLabel
end

function NotificationController.Start()
	local notificationsFrame = localPlayer:WaitForChild("PlayerGui"):WaitForChild("Main")
		:WaitForChild("Notifications"):WaitForChild("NotificationsFrame")
	local template = notificationsFrame:WaitForChild("Template") :: Frame
	NotiifcationGradientsContainer = notificationsFrame:WaitForChild("NotificationGradients")
	template.Visible = false

	local function ShowNotification(mode: string, message: string)
		local modeName = MODE_NAMES[mode] or "Info"

		local notif = template:Clone()
		local textLabel = notif:WaitForChild("NotificationText") :: TextLabel
		textLabel.Text = message
		SetGradient(textLabel, modeName)

		local fadableProps = GuiFadeUtils.CollectFadableProperties(notif)
		local uiScale = EnsureUIScale(notif)

		uiScale.Scale = SHRUNK_SCALE
		GuiFadeUtils.SnapFadableProperties(fadableProps, 1)
		notif.Visible = true
		notif.Parent = notificationsFrame

		local sound = SoundService.SFX:FindFirstChild(modeName)
		SoundUtils.PlayLocalSound(sound)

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

	Net:Connect(RemoteConfig.Notifications.Notify.Name, function(mode: string, message: string)
		task.spawn(ShowNotification, mode, message)
	end)
end

return NotificationController
