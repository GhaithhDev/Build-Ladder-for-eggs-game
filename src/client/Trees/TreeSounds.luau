--!strict
--[[
	TreeSounds

	Chopping sounds on this device. Port of the mining system's Sounds module, minus
	the positional half: every sound is a plain local cue through
	SoundController.PlayLocalSound (same path as the UI sounds), so it plays at full
	volume wherever the camera is, obeys the Settings SFX slider, and nothing is
	distance-gated. Only the local player's own chopping makes sound - other players'
	relayed swings show the arm animation only (TreeSwingRelayController).

	TreeSounds.Start() makes one template Sound per id in TreesConfig.Sounds inside a
	TreeSounds SoundGroup in SoundService (so the whole lot has one volume). Playing
	hands a template to PlayLocalSound, which clones it so the same sound can overlap
	itself and cleans the clone up when it finishes.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

--//Configs
local TreesConfig = require(ReplicatedStorage.Shared.Configs.TreesConfig)

--//Controllers
local SoundController = require(script.Parent.Parent.Sound.SoundController)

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

local function varies(name: SoundName): boolean
	return name == "Hit" or name == "Swing" or name == "StageSwap"
end

-- Play a sound locally (no position, no distance gate).
function TreeSounds.Play(name: SoundName)
	if not TreesConfig.Sounds.Enabled or not group then
		return
	end
	local list = templates[name]
	if not list or #list == 0 then
		return
	end
	local template = list[random:NextInteger(1, #list)]

	-- PlayLocalSound clones whatever it's handed, so a pitch-varied play goes through
	-- a throwaway copy of the template rather than nudging the template itself.
	local source = template
	if varies(name) then
		local variation = math.max(TreesConfig.Sounds.PitchVariation, 0)
		source = template:Clone()
		source.PlaybackSpeed = template.PlaybackSpeed * (1 + random:NextNumber(-variation, variation))
	end

	local playing = SoundController.PlayLocalSound(source)
	if source ~= template then
		source:Destroy()
	end
	if playing then
		task.delay(CLEANUP_AFTER, function()
			if playing.Parent then
				playing:Destroy()
			end
		end)
	end
end

return TreeSounds
