--//Services
--[[local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

--//Configs
local EVENT_CONFIGS = require(ReplicatedStorage.Shared.Configs.EventsConfig)
local SPAWN_AMOUNT_BEFORE_YIELD = 50

--//Refrences
local EventAssets = ReplicatedStorage.Assets.Events

--//Util
local TimeUtils = require(ReplicatedStorage.Utils.TimeUtil)

--//Cache
local activeEvents = {}
local mapColorsManager = nil
local nextEventData = nil
local eventBillboardUI = nil
local mainTimedSpawnUI = nil
local activeEventsFolder = nil
local spawnBrainrotsManager = nil

local EventsManager = {}

local function GetRandomEvent()
	local totalWeight = 0
	for name , eventData in pairs(EVENT_CONFIGS.EVENTS) do
		totalWeight += eventData.chance
	end
	local randomWeight = math.random(1,totalWeight)
	local currentWeight = 0
	for name , eventData in pairs(EVENT_CONFIGS.EVENTS) do
		currentWeight += eventData.chance
		if randomWeight <= currentWeight then
			return name , eventData
		end
	end
end

local firstTime = true

local function GetNextEvent()
	local randomEvent = GetRandomEvent()
	if (nextEventData and nextEventData.eventName == randomEvent) or activeEventsFolder:FindFirstChild(randomEvent) then
		
		task.wait()
		GetNextEvent()
		return
	end
	
	nextEventData = {
		eventName = randomEvent,
		timeLeft = EVENT_CONFIGS.EVENTS[randomEvent].Duration,
	}

	local timeToSpawnEvent =  math.random(EVENT_CONFIGS.MIN_SECONDS_BETWEEN_EVENTS,EVENT_CONFIGS.MAX_SECONDS_BETWEEN_EVENTS)
	workspace:SetAttribute("TimeToSpawnEvent",timeToSpawnEvent)
	firstTime = false
	
end

local function SpawnEnviorment(eventData,eventEnvironment)
	eventData.toClear = eventData.toClear or {}
	local spawned = 0
	eventEnvironment = eventEnvironment:Clone()
	for _, descendant in eventEnvironment:GetChildren() do
		descendant.Parent = workspace
		table.insert(eventData.toClear,descendant)
		spawned += 1
		if spawned % SPAWN_AMOUNT_BEFORE_YIELD == 0 then
			task.wait()
		end
	end
	
end

local function SpawnNewLighting(eventData,lightFolder,clear)
	if game.Lighting:FindFirstChild("ActiveAtmosphere") then
		game.Lighting.ActiveAtmosphere:Destroy()
	end
	if game.Lighting:FindFirstChild("ActiveSky") then
		game.Lighting.ActiveSky:Destroy()
	end
	
	local newSky = lightFolder:FindFirstChild("Sky"):Clone()
	newSky.Name = "ActiveSky"
	newSky.Parent = game.Lighting
	
	local newAtmosphere = lightFolder:FindFirstChild("Atmosphere"):Clone()
	newAtmosphere.Name = "ActiveAtmosphere"
	newAtmosphere.Parent = game.Lighting
	
	if clear then
		eventData.toClear = eventData.toClear or {}
		table.insert(eventData.toClear,newSky)
		table.insert(eventData.toClear,newAtmosphere)
	end
end

local function GetFirstActiveEventWithColors()
	for _, eventData in activeEvents do
		if eventData.timeLeft <= 0 then
			continue
		end
		if MAP_COLOR_CONFIGS[eventData.eventName] and MAP_COLOR_CONFIGS[eventData.eventName] ~= "Normal" then
			return eventData
		end
	end
end

local function UpdateEventColors(eventData)
	local eventColors = MAP_COLOR_CONFIGS[eventData.eventName]
	if eventColors then
		mapColorsManager.UpdateColors(eventColors)
	end
end

local function SpawnEvent(eventData,skipNext)
	local eventData = eventData and eventData or nextEventData
	local eventEnvironment = EventAssets[eventData.eventName]:FindFirstChild("Environment")
	if eventEnvironment then
		SpawnEnviorment(eventData,eventEnvironment)
	end

	local eventLighting = EventAssets[eventData.eventName]:FindFirstChild("Lighting")
	if eventLighting then
		SpawnNewLighting(eventData,eventLighting,true)
	end
	
	--only update the color if the event color is not default
	local eventColors = MAP_COLOR_CONFIGS[eventData.eventName]
	if eventColors and eventColors ~= "Normal" then
		UpdateEventColors(eventData)
	end
	
	table.insert(activeEvents,eventData)
	
	local sharedEventData = Instance.new("StringValue")
	sharedEventData.Name = eventData.eventName
	sharedEventData.Value = eventData.timeLeft
	sharedEventData.Parent = activeEventsFolder
	
	eventData.toClear = eventData.toClear or {}
	table.insert(eventData.toClear,sharedEventData)
	ReplicatedStorage.Remotes.Notifications.SendNotification:FireAllClients(eventData.eventName,eventData.eventName .. " event has spawned!")
	print(eventData)
	if not skipNext then
		GetNextEvent()
	end
	
end

local function clearEvent(eventData)
	print(eventData.toClear)
	for _, instance in eventData.toClear do
		instance:Destroy()
	end
	table.remove(activeEvents,table.find(activeEvents,eventData))
	
	--Note: not all evnets have custom map colors
	local firstEventWithColors = GetFirstActiveEventWithColors()
	if firstEventWithColors then
		mapColorsManager.UpdateColors(MAP_COLOR_CONFIGS[firstEventWithColors.eventName])
	else
		mapColorsManager.UpdateColors("Normal")
	end
	
	--Note: all events have lightings 
	local firstEvent = activeEvents[1]
	if firstEvent then
		local lightFolder = EventAssets[firstEvent.eventName]:FindFirstChild("Lighting")
		SpawnNewLighting(firstEvent,lightFolder,true)
	else
		SpawnNewLighting(nil,EventAssets.DefaultLight)
	end
end

local function DoTrait(eventData)
	
	local eventConfigs = EVENT_CONFIGS.EVENTS[eventData.eventName]
	local traitName = eventConfigs.traitName
	if not traitName then  return end
	if eventData.timeLeft < eventConfigs.timeToApplyTrait + EVENT_CONFIGS.MIN_SECONDS_TO_GRAB then
	
		return
	end
	local traitEvery = eventConfigs.traitEvery / ReplicatedStorage.ServerLuck.Value
	if eventData.lastTimeAppliedTrait and tick() - eventData.lastTimeAppliedTrait < traitEvery then return end 
	eventData.lastTimeAppliedTrait = tick()
	spawnBrainrotsManager.ApplyTrait(traitName,eventConfigs.timeToApplyTrait + EVENT_CONFIGS.MIN_SECONDS_TO_GRAB,eventConfigs.timeToApplyTrait)
end

local function DrainActiveEvents()
	for _, activeEvent in activeEvents do
		activeEvent.timeLeft -= 1
		task.spawn(function()
			DoTrait(activeEvent)
		end)
		local sharedEventData = activeEventsFolder[activeEvent.eventName]
		sharedEventData.Value = activeEvent.timeLeft
		if activeEvent.timeLeft <= 0 then
			clearEvent(activeEvent)
		end
	end
end

local function SpawnEvents()
	local timeToSpawnEvent = workspace:GetAttribute("TimeToSpawnEvent")
	timeToSpawnEvent -= 1
	workspace:SetAttribute("TimeToSpawnEvent",timeToSpawnEvent)
	if timeToSpawnEvent <= 0 then
		SpawnEvent()
	end
	return workspace:GetAttribute("TimeToSpawnEvent")
end

local function UpdateBillboardUI(timeLeft)
	for _, textLabel in eventBillboardUI.EvenTextLabels:GetChildren() do
		if nextEventData and nextEventData.eventName == textLabel.Name then
			textLabel.Visible = true
		else
			textLabel.Visible = false
		end
	end
	local formattedString = TimeUtils.FormatTime(timeLeft)
	eventBillboardUI.EventsTimer.Text = formattedString
	
end

local function Update()
	while task.wait(1) do
		DrainActiveEvents()
		local timeLeft = SpawnEvents()
		UpdateBillboardUI(timeLeft)
	end
end

local function GetActiveEventDataFromName(eventName)
	for _, activeEvent in activeEvents do
		if activeEvent.timeLeft <= 0 then
			continue
		end
		if activeEvent.eventName == eventName then
			return activeEvent
		end
	end
end

function EventsManager.ForceEventSpawn(eventName,duration)
	if typeof(eventName) ~= "string" then return end
	local eventConfigs = EVENT_CONFIGS.EVENTS[eventName]
	if not eventConfigs then return end
	local duration = duration or eventConfigs.Duration
	local activeEventData = GetActiveEventDataFromName(eventName)
	if activeEventData then
		activeEventData.timeLeft = duration
		--only update the color if the event color is not default
		local eventColors = MAP_COLOR_CONFIGS[activeEventData.eventName]
		if eventColors and eventColors ~= "Normal" then
			UpdateEventColors(activeEventData)
		end
		
	else
		local eventData = {
			eventName = eventName,
			timeLeft = duration,
		}
		SpawnEvent(eventData,true)
	end
end

function EventsManager.Start(managers)
	mapColorsManager = managers.MapColorsManager
	spawnBrainrotsManager = managers.BrainrotsManager.ChildrenManagers.SpawnBrainrotsManager
	
	eventBillboardUI = CollectionService:GetTagged("EventUI")[1]
	mainTimedSpawnUI = CollectionService:GetTagged("MainTimedSpawnUI")[1]
	if not eventBillboardUI then
		
	end
	
	ReplicatedStorage.Remotes.TestingSpawnEventCommand.OnServerEvent:Connect(function(player,eventName,duration)
		EventsManager.ForceEventSpawn(eventName,duration)
	end)
	
	activeEventsFolder = Instance.new("Folder",ReplicatedStorage)
	activeEventsFolder.Name = "ActiveEvents"
	
	task.spawn(function()
		GetNextEvent()
		Update()
	end)
		 
end

return EventsManager
]]

return {}