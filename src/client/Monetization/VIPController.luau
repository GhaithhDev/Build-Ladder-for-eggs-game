--!strict
--[[
	VIPController

	The local player's VIP pass, mirrored into PlayerData.VIP by VIPService. Read
	rather than asked for over a remote because the caller can't wait: a swing
	landing on a VIP tree (TreeController.Hit) has to decide right then whether
	the tree comes down or the axe bounces off.

	RequirePass is the upsell. Its server half is the generic
	Shop.RequestGamePassPurchase - ShopService resolves the ProductId, refuses
	while it's still a placeholder (toasting as much) and prompts the purchase
	with the loading overlay - so there is nothing VIP-specific over there.
	Throttled because holding the mouse down swings again every cooldown, and
	each of those swings would otherwise ask for the dialog.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

-- MonetizationConfig.GamePasses category and key of the one pass mirrored to the
-- client, and the PlayerData key it's mirrored into (both VIPService's).
local PASS_CATEGORY = "Passes"
local PASS_ID = "VIP"
local DATA_KEY = "VIP"

local PROMPT_COOLDOWN = 5 -- seconds before a refused swing asks for the dialog again

local LocalPlayer = Players.LocalPlayer

--//Cache
local owned = false
local resolved = false -- PlayerData.VIP has actually arrived
local lastPrompt = -math.huge

local VIPController = {}

-- Whether this level's pass is owned, prompting the purchase (at most once every
-- PROMPT_COOLDOWN) when it isn't. `category` / `passId` come from the level's
-- TreesConfig entry, which is also what the server checks - so the two halves
-- can't drift apart.
function VIPController.RequirePass(category: string, passId: string): boolean
	if category ~= PASS_CATEGORY or passId ~= PASS_ID then
		warn(`VIPController: nothing mirrors ownership of {category}/{passId} - treating it as not owned`)
		return false
	end
	if owned then
		return true
	end
	-- Not resolved yet: say no (the server would refuse too) but don't ask an
	-- owner to buy what they already have.
	local now = os.clock()
	if resolved and now - lastPrompt >= PROMPT_COOLDOWN then
		lastPrompt = now
		Net:RemoteEvent(RemoteConfig.Shop.RequestGamePassPurchase.Name):FireServer(PASS_CATEGORY, PASS_ID)
	end
	return false
end

function VIPController.Start()
	-- Untimed, like every other PlayerData read: the folder and the value land
	-- together, a moment after the profile loads.
	local playerData = LocalPlayer:WaitForChild("PlayerData")
	local value = playerData:WaitForChild(DATA_KEY) :: BoolValue

	owned = value.Value
	resolved = true
	value:GetPropertyChangedSignal("Value"):Connect(function()
		owned = value.Value
	end)
end

return VIPController
