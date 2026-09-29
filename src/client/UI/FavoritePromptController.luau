--[[
	FavoritePromptController

	Asks the player to favourite the game, at most once per session, from one of two
	moments:
	  - finishing the tutorial (TutorialController calls Request), and
	  - FavoritePromptConfig.SessionMinutes into a session, for a player who has
	    already finished the tutorial.

	Whichever comes first wins; the other is skipped. A request waits until the
	player is free to see it - no panel open, no egg carried, not mid UFO
	abduction - rather than interrupting.

	There's no "already favourited" check: AvatarEditorService.GetFavorite needs
	its own inventory-access permission prompt first, which would be a second
	prompt to get to the first. A player who has already favourited just sees
	the prompt showing it as favourited.
]]

--//Services
local AvatarEditorService = game:GetService("AvatarEditorService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local FavoritePromptConfig = require(ReplicatedStorage.Shared.Configs.FavoritePromptConfig)

--//Controllers
local CarryEggsController = require(script.Parent.Parent.Eggs.CarryEggsController)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local PopupController = require(script.Parent.PopupController)
local UFOEventController = require(script.Parent.Parent.Events.UFOEventController)

local FavoritePromptController = {}

--//Cache
local claimed = false -- a request has taken this session's one prompt

local function IsBusy(): boolean
	return PopupController.IsAnyOpen() or CarryEggsController.IsCarrying() or UFOEventController.IsAbducting()
end

-- Shows the favourite prompt once per session, `delay` seconds from now and then
-- as soon as the player isn't busy. `reason` is only for the output log.
function FavoritePromptController.Request(reason: string, delay: number?)
	if claimed then
		return
	end
	claimed = true

	task.spawn(function()
		task.wait(delay or 0)
		while IsBusy() do
			task.wait(FavoritePromptConfig.BusyRetryInterval)
		end
		local ok, err = pcall(AvatarEditorService.PromptSetFavorite, AvatarEditorService, game.PlaceId, Enum.AvatarItemType.Asset, true)
		if not ok then
			warn(`[FavoritePrompt] prompt for "{reason}" failed: {err}`)
		end
	end)
end

function FavoritePromptController.Start()
	task.delay(FavoritePromptConfig.SessionMinutes * 60, function()
		-- Mid-tutorial it would interrupt a step; finishing the tutorial asks instead.
		if PlayerDataClient.Get("TutorialCompleted") == true then
			FavoritePromptController.Request("SessionTime")
		end
	end)
end

return FavoritePromptController
