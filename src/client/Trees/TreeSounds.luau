--!strict
--[[
	TreeSounds

	Chopping sounds on this device. Port of the mining system's Sounds module.

	TreeSounds.Start() makes one template Sound per id in TreesConfig.Sounds inside a
	TreeSounds SoundGroup in SoundService (so the whole lot has one volume). Playing clones
	a template, so the same sound can overlap itself, and each clone cleans up when it
	finishes.

	PlayAt plays in the world at a point (a tree); PlayOn follows a part (a character).
	Sounds further than TreesConfig.Sounds.HearingDistance from the camera aren't made at all.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

--//Configs
local TreesConfig = require(ReplicatedStorage.Shared.Configs.TreesConfig)

export type SoundName = "Swing" | "Hit" | "StageSwap" | "LastHit" | "Break" | "Respawn" | "Equip" | "Unequip"

local NAMES: { SoundName } = { "Swing", "Hit", "StageSwap", "LastHit", "Break", "Respawn", "Equip", "Unequip" }
local CLEANUP_AFTER = 10 -- seconds: a sound that never reports finishing (failed to load) is removed anyway

local TreeSounds = {}

--//Cache
local group: SoundGroup? = nil
local templates: { [string]: { Sound } } = {}
local random = Random.new()

-- "123", 123 or "rbxassetid://123" -> "rbxassetid://123"; anything else unchanged.
local function toContentId(id: any): string?
	if typeof(id) == "number" then
		return "rbxassetid://" .. tostring(math.floor(id))
	elseif typeof(id) == "string" and id ~= "" then
		return if string.match(id, "^%d+$") then "rbxassetid://" .. id else id
	end
	return nil
end

local function settingsFor(name: string): { [string]: any }?
	local entry = (TreesConfig.Sounds :: any)[name]
	return if typeof(entry) == "table" then entry else nil
end

local function makeTemplate(name: string, settings: { [string]: any }, contentId: string, into: SoundGroup): Sound
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = contentId
	sound.Volume = if typeof(settings.Volume) == "number" then settings.Volume else 0.5
	sound.PlaybackSpeed = if typeof(settings.Speed) == "number" then settings.Speed else 1
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 10
	sound.RollOffMaxDistance = math.max(TreesConfig.Sounds.HearingDistance, 10)
	sound.SoundGroup = into
	if settings.Muffle then
		local muffle = Instance.new("EqualizerSoundEffect") -- duller, like it's being tucked away
		muffle.LowGain = 0
		muffle.MidGain = -4
		muffle.HighGain = -12
		muffle.Parent = sound
	end
	sound.Parent = into
	return sound
end

function TreeSounds.Start()
	if group then
		return
	end
	local soundGroup = Instance.new("SoundGroup")
	soundGroup.Name = "TreeSounds"
	soundGroup.Volume = TreesConfig.Sounds.Volume
	soundGroup.Parent = SoundService
	group = soundGroup

	for _, name in NAMES do
		local settings = settingsFor(name)
		if not settings then
			continue
		end
		local ids: { any } = if typeof(settings.Ids) == "table" then settings.Ids else { settings.Id }
		local list: { Sound } = {}
		for _, id in ids do
			local contentId = toContentId(id)
			if contentId then
				table.insert(list, makeTemplate(name, settings, contentId, soundGroup))
			end
		end
		templates[name] = list
	end
end

-- Every template Sound, with the TreesConfig.Sounds name it belongs to (for preloading).
function TreeSounds.Templates(): { [Sound]: string }
	local all: { [Sound]: string } = {}
	for name, list in templates do
		for _, sound in list do
			all[sound] = name
		end
	end
	return all
end

local function canHear(position: Vector3): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - position).Magnitude <= TreesConfig.Sounds.HearingDistance
end

local function play(name: SoundName, parent: Instance, varyPitch: boolean, cleanup: Instance)
	local list = templates[name]
	if not list or #list == 0 then
		return
	end
	local template = list[random:NextInteger(1, #list)]
	local sound = template:Clone()
	if varyPitch then
		local variation = math.max(TreesConfig.Sounds.PitchVariation, 0)
		sound.PlaybackSpeed = template.PlaybackSpeed * (1 + random:NextNumber(-variation, variation))
	end
	sound.Parent = parent
	sound:Play()

	local done = false
	local function finish()
		if not done then
			done = true
			cleanup:Destroy()
		end
	end
	sound.Ended:Once(finish)
	task.delay(CLEANUP_AFTER, finish)
end

local function varies(name: SoundName): boolean
	return name == "Hit" or name == "Swing" or name == "StageSwap"
end

local function hasSound(name: SoundName): boolean
	local list = templates[name]
	return list ~= nil and #list > 0
end

-- Play a sound in the world at a point.
function TreeSounds.PlayAt(name: SoundName, position: Vector3)
	if not TreesConfig.Sounds.Enabled or not group or not hasSound(name) or not canHear(position) then
		return
	end
	local holder = Instance.new("Attachment")
	holder.Name = "TreeSound"
	holder.Position = position -- Terrain sits at the origin, so this is the world position
	holder.Parent = workspace.Terrain
	play(name, holder, varies(name), holder)
end

-- Play a sound that follows a part (a character's root).
function TreeSounds.PlayOn(name: SoundName, part: BasePart)
	if not TreesConfig.Sounds.Enabled or not group or not hasSound(name) or not part.Parent or not canHear(part.Position) then
		return
	end
	local holder = Instance.new("Attachment")
	holder.Name = "TreeSound"
	holder.Parent = part
	play(name, holder, varies(name), holder)
end

return TreeSounds
