--!strict
--[[
	WoodCollect

	The "+1 [wood]" collect effect: a Shared.Packages.CollectEffect aimed at
	HUD.Stats.Wood. When PlayerData.Wood goes up, one frame per Wood point bursts out
	around the tree that just broke (TreeController's LastBreakPosition; screen centre
	if there isn't one) and flies into the counter, which pops and shakes (its icon
	and number jittering inside it) every time one lands.

	The counter ticks up per landing rather than jumping: WoodDisplayController shows
	Wood minus InFlight(), and listens to Changed, which fires only after InFlight is
	updated - so the display never sees the raw jump. Numbers and sound names come from
	Configs/UIEffects/WoodCollect; the icon, font and stroke are copied off the real
	Stats.Wood children so the frames match however that's styled.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

--//Configs
local WoodCollectConfig = require(ReplicatedStorage.Shared.Configs.UIEffects.WoodCollect)

--//Packages
local CollectEffect = require(ReplicatedStorage.Shared.Packages.CollectEffect)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local TreeController = require(script.Parent.Parent.Trees.TreeController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local GUI_NAME = "WoodCollect"
local GUI_DISPLAY_ORDER = 150 -- above Main (0), below ConfettiController's 199

local WoodCollect = {}

-- Created at load, not in Start, so WoodDisplayController can connect to it whatever
-- order the bootstrap's task.spawn'd Starts happen to run in.
local changed = Instance.new("BindableEvent")
changed.Name = "WoodCollectChanged"
WoodCollect.Changed = changed.Event

--//Cache
local effect: any = nil

local function SfxSound(name: string?): Sound?
	if typeof(name) ~= "string" or name == "" then
		return nil
	end
	local sfx = SoundService:FindFirstChild("SFX")
	local sound = sfx and sfx:FindFirstChild(name)
	return if sound and sound:IsA("Sound") then sound else nil
end

function WoodCollect.InFlight(): number
	return if effect then effect:InFlight() else 0
end

-- Burst `count` "+1" frames out around `originWorld` (a world position, projected to
-- the screen) and fly them into the counter. Fires Changed once the in-flight count
-- includes them.
function WoodCollect.Play(count: number, originWorld: Vector3?)
	if effect then
		effect:Play(count, originWorld)
	end
end

function WoodCollect.Start()
	local woodFrame = UIRef.Await({ "HUD", "Stats", "Wood" }) :: Frame
	local woodIcon = woodFrame:WaitForChild("WoodIcon") :: ImageLabel
	local woodText = woodFrame:WaitForChild("TextBackground") :: TextLabel
	local amountLabel = woodText:WaitForChild("Amount") :: TextLabel

	local config = table.clone(WoodCollectConfig) :: any
	config.Name = GUI_NAME
	config.DisplayOrder = GUI_DISPLAY_ORDER
	config.LandSoundMinInterval = WoodCollectConfig.Sounds.LandMinInterval

	-- The icon and the number are shaken rather than the Stats.Wood frame around
	-- them: the frame belongs to HUDSlideController, which reads its Position to
	-- know where to slide it back to.
	effect = CollectEffect.new({
		Target = woodFrame,
		Icon = woodIcon,
		AmountLabel = amountLabel,
		ShakeTargets = { woodIcon, woodText },
		Config = config,
		BurstSound = SfxSound(WoodCollectConfig.Sounds.Burst),
		LandSound = SfxSound(WoodCollectConfig.Sounds.Land),
		-- through SoundController so the Settings SFX slider still scales them
		PlaySound = function(sound: Sound)
			SoundController.PlayLocalSound(sound)
		end,
	})
	effect.Changed:Connect(function()
		changed:Fire()
	end)

	local woodValue = PlayerDataClient.Await("Wood") :: NumberValue
	local lastWood = woodValue.Value
	woodValue:GetPropertyChangedSignal("Value"):Connect(function()
		local delta = woodValue.Value - lastWood
		lastWood = woodValue.Value
		if delta > 0 then
			WoodCollect.Play(delta, TreeController.LastBreakPosition())
		end
		-- always, so a spend (or a grant too small for a frame) still refreshes the display
		changed:Fire()
	end)
end

return WoodCollect
