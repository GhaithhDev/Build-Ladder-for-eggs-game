--[[
	EventsController

	Client mirror of EventsService. ReplicatedStorage.ActiveEvents holds one
	NumberValue per running event (name = event id, value = server-time it
	ends at), and that folder is the only thing this watches:

	  - each active event gets an icon in Main.Frames.ActiveEvents, cloned
	    from its Template with Assets.EventIcons.<Id> dropped in, a ticking
	    countdown label and a hover tooltip carrying the event's name;
	  - the event's own controller (<Id>EventController next to this one) is
	    driven through StartEvent(eventData) / UpdateEvent(secondsLeft) /
	    StopEvent(), the same lifecycle EventsService gives the server side;
	  - Main.Frames.Night/Morning slides between its TopPosition and
	    DownPosition attributes so the event icons have room underneath it.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local EventsConfig = require(ReplicatedStorage.Shared.Configs.Events.EventsConfig)

local LocalPlayer = Players.LocalPlayer

local NIGHT_MORNING_TWEEN_INFO = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local EventsController = {}

type ActiveEvent = {
	Id: string,
	EndsAt: number,
	Config: any,
	Button: ImageButton,
	Controller: any?,
	Connection: RBXScriptConnection,
}

local activeEvents: { [string]: ActiveEvent } = {}
local eventControllers: { [string]: any } = {}

local function FormatCountdown(remainingSeconds: number): string
	local minutes = math.floor(remainingSeconds / 60)
	local seconds = remainingSeconds % 60
	return string.format("%d:%02d", minutes, seconds)
end

local function GetEventController(id: string)
	local controller = eventControllers[id]
	if controller then
		return controller
	end
	local moduleScript = script.Parent:FindFirstChild(id .. "EventController")
	if not moduleScript then
		return nil
	end
	controller = require(moduleScript)
	eventControllers[id] = controller
	return controller
end

local function CallController(controller, methodName: string, ...)
	local method = controller and controller[methodName]
	if typeof(method) ~= "function" then
		return
	end
	local ok, err = pcall(method, ...)
	if not ok then
		warn(`EventsController: {methodName} failed - {err}`)
	end
end

function EventsController.Start()
	local activeEventsFolder = ReplicatedStorage:WaitForChild("ActiveEvents")
	local frames = LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("Main"):WaitForChild("Frames")
	local container = frames:WaitForChild("ActiveEvents")
	local template = container:WaitForChild("Template") :: ImageButton
	local nightMorningFrame = frames:WaitForChild("Night/Morning") :: Frame
	local eventIcons = ReplicatedStorage.Shared.Assets:WaitForChild("EventIcons")

	-- Anything else laid out in Studio is a mockup of what this builds.
	for _, child in container:GetChildren() do
		if child:IsA("ImageButton") and child ~= template then
			child:Destroy()
		end
	end

	local function UpdateNightMorningPosition()
		local attributeName = next(activeEvents) and "TopPosition" or "DownPosition"
		local position = nightMorningFrame:GetAttribute(attributeName)
		if position then
			TweenService:Create(nightMorningFrame, NIGHT_MORNING_TWEEN_INFO, { Position = position }):Play()
		end
	end

	local function BuildButton(id: string, config): ImageButton
		local button = template:Clone()
		button.Name = id
		button.Visible = true

		local icon = eventIcons:FindFirstChild(id)
		if icon then
			icon:Clone().Parent = button
		end

		local hoverFrame = button:FindFirstChild("HoverFrame")
		if hoverFrame then
			local hoverLabel = hoverFrame:FindFirstChild("Textlabel")
			if hoverLabel and hoverLabel:IsA("TextLabel") then
				hoverLabel.Text = config and config.Name or id
			end
			button.MouseEnter:Connect(function()
				hoverFrame.Visible = true
			end)
			button.MouseLeave:Connect(function()
				hoverFrame.Visible = false
			end)
		end

		button.Parent = container
		return button
	end

	local function OnEventAdded(value: Instance)
		if not value:IsA("NumberValue") or activeEvents[value.Name] then
			return
		end
		local id = value.Name
		local config = EventsConfig.Events[id]

		local activeEvent: ActiveEvent = {
			Id = id,
			EndsAt = value.Value,
			Config = config,
			Button = BuildButton(id, config),
			Controller = GetEventController(id),
			Connection = value.Changed:Connect(function(newEndsAt)
				local current = activeEvents[id]
				if current then
					current.EndsAt = newEndsAt
				end
			end),
		}
		activeEvents[id] = activeEvent
		UpdateNightMorningPosition()

		CallController(activeEvent.Controller, "StartEvent", {
			Id = id,
			EndsAt = activeEvent.EndsAt,
			Config = config,
		})
	end

	local function OnEventRemoved(value: Instance)
		local activeEvent = activeEvents[value.Name]
		if not activeEvent then
			return
		end
		activeEvents[value.Name] = nil

		activeEvent.Connection:Disconnect()
		activeEvent.Button:Destroy()
		UpdateNightMorningPosition()

		CallController(activeEvent.Controller, "StopEvent")
	end

	for _, value in activeEventsFolder:GetChildren() do
		OnEventAdded(value)
	end
	activeEventsFolder.ChildAdded:Connect(OnEventAdded)
	activeEventsFolder.ChildRemoved:Connect(OnEventRemoved)
	UpdateNightMorningPosition()

	task.spawn(function()
		while true do
			local now = Workspace:GetServerTimeNow()
			for _, activeEvent in activeEvents do
				local secondsLeft = math.max(0, math.ceil(activeEvent.EndsAt - now))

				local label = activeEvent.Button:FindFirstChild("Textlabel")
				if label and label:IsA("TextLabel") then
					label.Text = FormatCountdown(secondsLeft)
				end

				CallController(activeEvent.Controller, "UpdateEvent", secondsLeft)
			end
			task.wait(EventsConfig.SECONDS_BETWEEN_TICKS)
		end
	end)
end

return EventsController
