local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Manager = require(ServerScriptService.Server.Data.Manager)

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local Net = require(ReplicatedStorage.Shared.Packages.Net)

-- One false per section in TutorialConfig.Sections, so the server and the client's
-- order can't drift apart.
local tutorialSectionsTemplate = {}
for _, sectionName in TutorialConfig.Sections do
	tutorialSectionsTemplate[sectionName] = false
end

local PlayersTutorialProgress = {}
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
        return GetPlayerTutorialProgress(player)
	end
end

local function IsAllCompleted(tutorialProgress)
    for key , value in pairs(tutorialProgress) do
        if not value then 
            return false 
        end
    end 
    return true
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
    if IsAllCompleted(tutorialProgress) then
        Manager.Set(player, "TutorialCompleted", true)
        ClearPlayerTutorialProgress(player)
        Net:RemoteEvent(RemoteConfig.Notifications.Confetti.Name):FireClient(player)
        Notify.Send(player, "success", "Tutorial is complete!")
    end

	Net:RemoteEvent(RemoteConfig.Tutorial.TutorialInfoUpdated.Name):FireClient(player, tutorialProgress)
end

function TutorialService.Start(Services)
	Net:Handle(RemoteConfig.Tutorial.GetTutorialData.Name, GiveTutorialData)
    Players.PlayerRemoving:Connect(function(player: Player) 
        ClearPlayerTutorialProgress(player)
    end)
end

return TutorialService
