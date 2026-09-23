--!strict
--[[
	VIPService

	The VIP pass (MonetizationConfig.GamePasses.Passes.VIP), which unlocks the VIP
	trees - TreesConfig.Levels.VIP, one standing in each area. Selling and granting
	it need no code: ShopService's RequestGamePassPurchase already prompts any
	category/passId, and ProcessReceipt's generic GamePass path grants it.

	All this service does is mirror ownership into PlayerData.VIP, because the
	client has to know before a swing lands whether the tree in front of it can be
	chopped (TreeController -> VIPController) and OwnedPasses is a table, which
	Manager.SyncToClient never replicates.

	Hooked rather than polled - unlike SpeedPassService's multiplier loop -
	because RegisterPassGrantedHandler fires out of grantPassAndConfirmSave, once
	the grant is confirmed durably saved. So the bool can never tell the client
	"owned" while the server would still refuse the wood.
]]

--//Services
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)

-- MonetizationConfig.GamePasses category and key. Also what TreesConfig.Levels.VIP
-- names in its PassCategory / PassId, which is what TreesService checks against.
local PASS_CATEGORY = "Passes"
local PASS_ID = "VIP"

-- PlayerData key the client reads (VIPController). Never saved - it's derived
-- from OwnedPasses, same as PlaytimeSessionStartedAt or SpeedPassMultiplier.
local DATA_KEY = "VIP"

local VIPService = {}

function VIPService.Owns(player: Player): boolean
	return MonetizationService.OwnsPass(player, PASS_CATEGORY, PASS_ID)
end

local function Sync(player: Player)
	DataManager.SyncToClient(player, DATA_KEY, VIPService.Owns(player))
end

-- Pushed for everyone, owned or not, so PlayerData.VIP exists on every client
-- within a moment of joining and VIPController can tell "not owned" from
-- "hasn't arrived yet".
local function OnPlayerAdded(player: Player)
	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end
	Sync(player)
end

function VIPService.Start()
	MonetizationService.RegisterPassGrantedHandler(PASS_CATEGORY, PASS_ID, Sync)

	for _, player in Players:GetPlayers() do
		task.spawn(OnPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(OnPlayerAdded)
end

return VIPService
