--[[
	GlobalLeaderboardService

	Populates the two world signboards under Workspace.Functional.GlobalLeaderboards
	directly (they're Workspace instances, not per-player StarterGui, so normal
	replication shows the result to everyone - no remotes/client controller needed).

	Cross-server ranking uses DataStoreService:GetOrderedDataStore, one store per
	stat. Writes are rate-limit-safe: a periodic sync loop pushes each connected
	player's current stat only when it changed since the last push (bounded by
	player count / interval, not by how often the stat actually changes), and a
	separate, longer-interval loop re-fetches top N and repopulates the boards.

	Stats are stored as BigNumber ordered keys (BigNumber.ToOrderedKey), since an
	OrderedDataStore only takes integers and Cash is a BigNumber table - the board
	rows decode the key back with BigNumber.FromOrderedKey for display.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local DataStoreService = game:GetService("DataStoreService")

local LeaderboardConfig = require(ReplicatedStorage.Shared.Configs.LeaderboardConfig)
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local DataManager = require(ServerScriptService.Server.Data.Manager)

local GlobalLeaderboardService = {}

-- Resolved in Start() rather than at require time: init.server.luau requires
-- every service unprotected, so a missing board model here would take the whole
-- server bootstrap down with it.
local BOARD_DEFINITIONS = {
	{
		StoreName = "GlobalCashLeaderboard",
		BoardPath = { "Functional", "LeaderBoards", "Cash", "BoardPart" },
		DataKey = "Cash",
	},
}

local boards = {}

local lastSyncedValue: { [Player]: { [string]: number } } = {}
local nameCache: { [number]: string } = {}

local function getPlayerName(userId: number): string
	local connectedPlayer = Players:GetPlayerByUserId(userId)
	if connectedPlayer then
		return connectedPlayer.Name
	end

	local cached = nameCache[userId]
	if cached then
		return cached
	end

	local ok, name = pcall(Players.GetNameFromUserIdAsync, Players, userId)
	local resolved = ok and name or `Player{userId}`
	nameCache[userId] = resolved
	return resolved
end

local function syncPlayerStats()
	for _, player in Players:GetPlayers() do
		lastSyncedValue[player] = lastSyncedValue[player] or {}

		for _, board in boards do
			local synced = lastSyncedValue[player]
			local stat = DataManager.Get(player, board.DataKey)
			-- FromAny accepts both a BigNumber and a plain number, so a future
			-- board stat that never became a BigNumber still encodes correctly.
			local value = stat and BigNumber.ToOrderedKey(BigNumber.FromAny(stat))
			if value and synced[board.DataKey] ~= value then
				local ok, err = pcall(function()
					board.Store:SetAsync(tostring(player.UserId), value)
				end)
				if ok then
					-- player may have disconnected while SetAsync was yielding,
					-- clearing lastSyncedValue[player] via PlayerRemoving
					if lastSyncedValue[player] then
						lastSyncedValue[player][board.DataKey] = value
					end
				else
					warn(`GlobalLeaderboardService: failed to sync {board.DataKey} for {player.Name}:`, err)
				end
			end
		end
	end
end

local function clearRows(scrollingFrame: ScrollingFrame, template: Frame)
	for _, child in scrollingFrame:GetChildren() do
		if child:IsA("Frame") and child ~= template then
			child:Destroy()
		end
	end
end

local function refreshBoard(board)
	local ok, pages = pcall(function()
		return board.Store:GetSortedAsync(false, LeaderboardConfig.TopCount)
	end)
	if not ok then
		warn(`GlobalLeaderboardService: failed to fetch {board.DataKey} leaderboard:`, pages)
		return
	end

	local entries = pages:GetCurrentPage()
	local scrollingFrame = board.BoardPart.SurfaceGui.ScrollingFrame
	local template = scrollingFrame.UIGridLayout.Template
	clearRows(scrollingFrame, template)

	for rank, entry in entries do
		local userId = tonumber(entry.key)
		if not userId then continue end

		local row = template:Clone()
		row.Name = entry.key
		row.Visible = true

		local rankLabel = row:FindFirstChild("TextLabel")
		local nameLabel = row:FindFirstChild("PlayerName")
		local valueLabel = row:FindFirstChild("AmountofCash")

		if rankLabel then rankLabel.Text = tostring(rank) end
		if nameLabel then nameLabel.Text = getPlayerName(userId) end
		if valueLabel then valueLabel.Text = BigNumber.Format(BigNumber.FromOrderedKey(entry.value)) end

		row.Parent = scrollingFrame
	end
end

local function resolveBoards()
	for _, definition in BOARD_DEFINITIONS do
		local instance: Instance = workspace
		for _, segment in definition.BoardPath do
			instance = instance and instance:FindFirstChild(segment)
		end

		if not instance then
			warn(`GlobalLeaderboardService: no board part at workspace.{table.concat(definition.BoardPath, ".")} - skipping {definition.DataKey}`)
			continue
		end

		table.insert(boards, {
			Store = DataStoreService:GetOrderedDataStore(definition.StoreName),
			BoardPart = instance,
			DataKey = definition.DataKey,
		})
	end
end

function GlobalLeaderboardService.Start()
	resolveBoards()

	syncPlayerStats()
	for _, board in boards do
		refreshBoard(board)
	end

	Players.PlayerRemoving:Connect(function(player)
		lastSyncedValue[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(LeaderboardConfig.StatSyncInterval)
			syncPlayerStats()
		end
	end)

	task.spawn(function()
		while true do
			task.wait(LeaderboardConfig.DisplayRefreshInterval)
			for _, board in boards do
				refreshBoard(board)
			end
		end
	end)
end

return GlobalLeaderboardService
