--[[
	TutorialService

	Owns each player's tutorial progress: one flag per TutorialConfig.Sections entry,
	held in memory for the session (only the final TutorialCompleted is saved). Gameplay
	services call CompleteSection when a step is achieved; the client is told the whole
	table over TutorialInfoUpdated and shows the first section that isn't done.

	The "active" section is that first unfinished one. Whenever it changes, the
	section's activation hook runs once: the shop steps hand the player exactly the cash
	their next purchase costs, and a step with nothing left to do (every axe owned,
	capacity maxed, reward on cooldown) completes itself so the tutorial can't stall.
	Hooks that need other services take them from the Services table in Start rather
	than require()ing them - most of those services require this one for CompleteSection.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")
local Manager = require(ServerScriptService.Server.Data.Manager)
local FunnelAnalytics = require(ServerScriptService.Server.Analytics.FunnelAnalytics)

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)
local WoodCapacityConfig = require(ReplicatedStorage.Shared.Configs.WoodCapacityConfig)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

-- Injected in Start() from the Services table (see header).
local AxesService
local CurrencyService
local DailyRewardsService
local PlayerTeleportService
local TrailsAndAurasService

-- One false per section in TutorialConfig.Sections, so the server and the client's
-- order can't drift apart.
local tutorialSectionsTemplate = {}
for _, sectionName in TutorialConfig.Sections do
	tutorialSectionsTemplate[sectionName] = false
end

-- Onboarding funnel (Creator Hub > Analytics > Funnels): step 1 is reaching the
-- tutorial, then each section is its index + 1. Roblox counts a step once per
-- user, so re-logging after a rejoin (progress lives in memory) is harmless.
local FUNNEL_START_STEP = "TutorialStarted"
local funnelStepBySection = {}
for index, sectionName in TutorialConfig.Sections do
	funnelStepBySection[sectionName] = index + 1
end

local PlayersTutorialProgress = {}
local PlayersActiveSection = {} -- userId -> the section whose activation hook last ran
local PendingAxeShopTeleport = {} -- userId -> true from BuyAxe starting until their first jump off the treadmill
local TutorialService = {}

local function GetPlayerTutorialProgress(player: Player)
	local playerProgress = PlayersTutorialProgress[player.UserId]
	if playerProgress then
		return playerProgress
	end
    playerProgress = table.clone(tutorialSectionsTemplate)
    PlayersTutorialProgress[player.UserId] = playerProgress

    return playerProgress
end

local function ClearPlayerTutorialProgress(player: Player)
    PlayersTutorialProgress[player.UserId] = nil
    PlayersActiveSection[player.UserId] = nil
    PendingAxeShopTeleport[player.UserId] = nil
end

local function IsAllCompleted(tutorialProgress)
    for key , value in pairs(tutorialProgress) do
        if not value then
            return false
        end
    end
    return true
end

local function FirstIncomplete(tutorialProgress): string?
	for _, sectionName in TutorialConfig.Sections do
		if not tutorialProgress[sectionName] then
			return sectionName
		end
	end
	return nil
end

------------------------------------------------------------------------
-- Activation hooks
------------------------------------------------------------------------

local function GrantCash(player: Player, cost: number?, purpose: string)
	if not cost or cost <= 0 then
		return
	end
	CurrencyService.Add(player, cost)
	Notify.Send(player, "success", `Here's ${NumberFormat.Format(cost)} for {purpose}!`)
end

local function TeleportToAxeShop(player: Player)
	local functional = Workspace:FindFirstChild("Functional")
	local marker = functional and functional:FindFirstChild(TutorialConfig.AxeShopTeleportMarker)
	if not (marker and marker:IsA("BasePart")) then
		warn(`TutorialService: no Workspace.Functional.{TutorialConfig.AxeShopTeleportMarker} part - BuyAxe teleport skipped`)
		return
	end
	PlayerTeleportService.TeleportToCFrame(player, marker.CFrame)
end

-- Runs once when the section becomes the player's active one. A hook may complete
-- its own section when there is nothing to do, which moves activation on again.
local sectionActivated: { [string]: (Player) -> () } = {
	ChopTrees = function(player)
		-- "Chop a tree to get wood!" with the axe still in the backpack reads as
		-- a broken step, so hand it to them. AxesService.giveAxe makes the same
		-- check itself, for the respawn case and for the boot ordering where the
		-- axe is created after this hook has already run. Both hold the equip until
		-- the avatar has loaded - equipped any earlier, the axe can fall out of the hand.
		AxesService.EquipToHand(player)
	end,
	BuyAxe = function(player)
		local axeId, cost = AxesService.GetCheapestUnowned(player)
		if not axeId then
			TutorialService.CompleteSection(player, "BuyAxe")
			return
		end
		GrantCash(player, cost, "a new axe")
		-- BuyAxe starts inside TreadmillService's lock, so the teleport waits for
		-- them to jump off (OnJumpedOffTreadmill).
		PendingAxeShopTeleport[player.UserId] = true
	end,
	UpgradeCapacity = function(player)
		local capacity = Manager.Get(player, "WoodCapacity")
		local cost = capacity and WoodCapacityConfig.UpgradeCost(capacity)
		if not cost then
			TutorialService.CompleteSection(player, "UpgradeCapacity")
			return
		end
		GrantCash(player, cost, "a capacity upgrade")
	end,
	BuyTrail = function(player)
		local trailId, cost = TrailsAndAurasService.GetCheapestUnowned(player, "Trail")
		if not trailId then
			TutorialService.CompleteSection(player, "BuyTrail")
			return
		end
		GrantCash(player, cost, "a new trail")
	end,
	DailyReward = function(player)
		if not DailyRewardsService.CanClaim(player) then
			TutorialService.CompleteSection(player, "DailyReward")
		end
	end,
}

local function RefreshActiveSection(player: Player)
	local tutorialProgress = PlayersTutorialProgress[player.UserId]
	if not tutorialProgress then
		return
	end
	local active = FirstIncomplete(tutorialProgress)
	if active == PlayersActiveSection[player.UserId] then
		return
	end
	PlayersActiveSection[player.UserId] = active
	local hook = active and sectionActivated[active]
	if hook then
		hook(player)
	end
end

------------------------------------------------------------------------

-- The section whose activation hook last ran, or nil before the client has
-- asked for its tutorial data (and for anyone who has finished the tutorial).
-- Read by AxesService.giveAxe, which keeps the axe in hand while ChopTrees is
-- the active step.
function TutorialService.GetActiveSection(player: Player): string?
	return PlayersActiveSection[player.UserId]
end

-- Called by TreadmillService when a jump releases the player from their treadmill.
-- The first jump off during BuyAxe drops them at the Axe Shop. Only jumping counts,
-- not other releases like a HUD teleport, so a player heading somewhere else on
-- purpose isn't redirected.
function TutorialService.OnJumpedOffTreadmill(player: Player)
	if not PendingAxeShopTeleport[player.UserId] or PlayersActiveSection[player.UserId] ~= "BuyAxe" then
		return
	end
	PendingAxeShopTeleport[player.UserId] = nil
	TeleportToAxeShop(player)
end

function GiveTutorialData(player: Player)
	Manager.YieldUntilLoadedOrReleased(player)
	if not player or player.Parent ~= Players then
		return
	end
	local didCompleteTutorial = Manager.Get(player, "TutorialCompleted")
	if didCompleteTutorial then
		return "Completed"
	else
		FunnelAnalytics.LogOnboardingStep(player, 1, FUNNEL_START_STEP)
		local tutorialProgress = GetPlayerTutorialProgress(player)
		RefreshActiveSection(player)
		return tutorialProgress
	end
end

function TutorialService.CompleteSection(player, sectionName)
	if not Manager.GetData(player) or Manager.Get(player, "TutorialCompleted") then
		return
	end

    local tutorialProgress = GetPlayerTutorialProgress(player)
    if tutorialProgress[sectionName] == nil then
        warn(`TutorialService: "{tostring(sectionName)}" is not in TutorialConfig.Sections - ignored`)
        return
    end
    if tutorialProgress[sectionName] == true then
        return
    end
    tutorialProgress[sectionName] = true
    FunnelAnalytics.LogOnboardingStep(player, funnelStepBySection[sectionName], sectionName)
    if IsAllCompleted(tutorialProgress) then
        Manager.Set(player, "TutorialCompleted", true)
        ClearPlayerTutorialProgress(player)
        Net:RemoteEvent(RemoteConfig.Notifications.Confetti.Name):FireClient(player)
        Notify.Send(player, "success", "Tutorial is complete!")
    else
        RefreshActiveSection(player)
    end

	Net:RemoteEvent(RemoteConfig.Tutorial.TutorialInfoUpdated.Name):FireClient(player, tutorialProgress)
end

function TutorialService.Start(Services)
	AxesService = Services.AxesService
	CurrencyService = Services.CurrencyService
	DailyRewardsService = Services.DailyRewardsService
	PlayerTeleportService = Services.PlayerTeleportService
	TrailsAndAurasService = Services.TrailsAndAurasService

	Net:Handle(RemoteConfig.Tutorial.GetTutorialData.Name, GiveTutorialData)
    Players.PlayerRemoving:Connect(function(player: Player)
        ClearPlayerTutorialProgress(player)
    end)
end

return TutorialService
