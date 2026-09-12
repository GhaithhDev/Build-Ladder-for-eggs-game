--[[
	SoundController

	Single entry point for every non-positional local sound (UI/feedback cues).
	Each call clones sourceSound into SoundService so overlapping triggers layer
	instead of retriggering one shared instance, and the clone's Volume is scaled
	by the multiplier that the Settings SFX slider drives through SetVolume.
]]

local SoundService = game:GetService("SoundService")

local SoundController = {}

local volumeMultiplier = 1

function SoundController.SetVolume(multiplier: number)
	volumeMultiplier = math.clamp(multiplier, 0, 2)
end

function SoundController.GetVolume(): number
	return volumeMultiplier
end

function SoundController.PlayLocalSound(sourceSound: Sound?)
	if not sourceSound then
		return
	end

	local sound = sourceSound:Clone()
	sound.Volume = sound.Volume * volumeMultiplier
	sound.Parent = SoundService
	sound:Play()

	sound.Ended:Once(function()
		sound:Destroy()
	end)
end

return SoundController
