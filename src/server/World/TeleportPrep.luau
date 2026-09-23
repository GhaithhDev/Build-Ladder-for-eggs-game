--[[
	TeleportPrep

	One step, shared by everything on the server that repositions a player's
	character: detach whatever else is currently driving that character, so the
	PivotTo actually sticks.

	Two things drive it today, and both would win against a plain PivotTo:

	- TreadmillService holds a locked player's network ownership and re-pins them
	  to the treadmill anchor every Heartbeat, so an unreleased lock snaps them
	  straight back.
	- Climbing is client-authoritative. ClimbMovement builds an AlignPosition
	  (MaxForce 1e7, Responsiveness 200) on the client's own HumanoidRootPart and
	  re-aims it every frame at a CFrame the server has never heard of. The server
	  can't touch that constraint - only the client can - so the best it can do is
	  ask, and then give the round trip a moment. EndClimb is also what restores
	  the character's CanCollide, which matters before it lands anywhere.

	Prepare returns that moment rather than yielding itself, so each caller decides
	whether it can afford it. Callers that skip it aren't broken: ClimbLoop carries
	its own displacement guard and lets go a frame after the move instead.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TeleportConfig = require(ReplicatedStorage.Shared.Configs.TeleportConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Services
local TreadmillService = require(ServerScriptService.Server.Plot.TreadmillService)

local TeleportPrep = {}

-- Call before moving player's character. Returns how long to yield before the
-- move so the client's climb teardown lands first - yielding is the caller's
-- choice, see the header.
function TeleportPrep.Prepare(player: Player): number
	-- No-op unless they're on the treadmill; its own release cooldown keeps the
	-- proximity check from grabbing them again before they've moved.
	TreadmillService.ReleaseLock(player)

	Net:RemoteEvent(RemoteConfig.Climb.ForceStop.Name):FireClient(player)

	return TeleportConfig.CLIENT_PREP_GRACE
end

return TeleportPrep
