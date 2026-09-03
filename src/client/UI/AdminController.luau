--[[
	AdminController

	Drives Main.Frames.AdminPanel. The panel ships in every player's StarterGui,
	so this only wires itself up when the server confirms the local player is an
	admin - and every command is re-validated server-side regardless, since
	hiding a frame proves nothing.

	Layout it expects (built from the donor rows in the place):
		Header / TargetBar / Tabs / Player / Give / Server / Events / Picker

	Rows are self-describing: a row with a "Picker" attribute names the config
	list its primary box chooses from, and a row carrying a DurationInput has a
	second value. So the wiring below is generic over all 15 rows - adding one
	is a Studio change plus a PLAYER_COMMANDS entry on the server, not an edit
	here.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

--//Configs
local AdminConfig = require(ReplicatedStorage.Shared.Configs.AdminConfig)
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local AurasConfig = require(ReplicatedStorage.Shared.Configs.AurasConfig)
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)
local EventsConfig = require(ReplicatedStorage.Shared.Configs.EventsConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TrailsConfig = require(ReplicatedStorage.Shared.Configs.TrailsConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

local LocalPlayer = Players.LocalPlayer

local AdminController = {}

local TAB_NAMES = { "Player", "Give", "Server", "Events" }
-- Server-wide tabs ignore the target, so the bar is hidden rather than greyed:
-- a visible target next to a global action reads as if it were scoped.
local TARGETED_TABS = { Player = true, Give = true }

local ACTIVE_TAB_COLOR = Color3.fromRGB(206, 21, 46)
local INACTIVE_TAB_COLOR = Color3.fromRGB(74, 74, 78)
local DISABLED_TRANSPARENCY = 0.6

-- Irreversible or all-server actions take two presses.
local CONFIRM_COMMANDS = { SetCash = true, InstantNight = true, GrowAllEggs = true }
local CONFIRM_WINDOW = 3

-- No gameplay behaviour exists for any event yet, so this row stays inert
-- rather than firing a command the server has no handler for.
local UNWIRED_COMMANDS = { SpawnEvent = true }

local STATUS_TEXT = {
	ThisServer = "online - this server",
	Queued = "queued - applies when online",
	NotFound = "no such Roblox user",
}

local function sortedByTitle(list)
	table.sort(list, function(a, b) return a.Title < b.Title end)
	return list
end

-- Every picker list is a shared config the client can read directly, so
-- choosing an item needs no remote at all.
local PICKER_SOURCES: { [string]: () -> { { Id: string, Title: string, Hint: string } } } = {
	Eggs = function()
		local list = {}
		for name, egg in EggsConfig.Eggs do
			table.insert(list, { Id = name, Title = name, Hint = egg.Rarity or "" })
		end
		return sortedByTitle(list)
	end,
	Animals = function()
		local list = {}
		for name, pet in AnimalsConfig.Pets do
			table.insert(list, { Id = name, Title = name, Hint = `${pet.MoneyPerSecond}/s` })
		end
		return sortedByTitle(list)
	end,
	Passes = function()
		-- Flattened to "Category/PassId" because ownership is namespaced by
		-- category (MonetizationService.buildOwnedKey) - the bare pass name
		-- isn't enough to grant with.
		local list = {}
		for category, passes in MonetizationConfig.GamePasses do
			for passId in passes do
				table.insert(list, { Id = `{category}/{passId}`, Title = passId, Hint = category })
			end
		end
		return sortedByTitle(list)
	end,
	Trails = function()
		local list = {}
		for id, item in TrailsConfig.Items do
			table.insert(list, { Id = id, Title = item.Name, Hint = `x{item.Multiplier} Speed` })
		end
		return sortedByTitle(list)
	end,
	Auras = function()
		local list = {}
		for id, item in AurasConfig.Items do
			table.insert(list, { Id = id, Title = item.Name, Hint = `x{item.Multiplier} Speed` })
		end
		return sortedByTitle(list)
	end,
	Events = function()
		local list = {}
		for id, event in EventsConfig.Events do
			table.insert(list, { Id = id, Title = event.Name or id, Hint = event.Description or "" })
		end
		return sortedByTitle(list)
	end,
}

function AdminController.Start(Controllers)
	local isAdmin = Net:Invoke(RemoteConfig.Admin.GetStatus.Name)
	if not isAdmin then
		return
	end

	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	local panel = playerGui:WaitForChild("Main"):WaitForChild("Frames"):WaitForChild("AdminPanel")
	local popupController = Controllers.PopupController

	local targetBar = panel:WaitForChild("TargetBar")
	local nameBox = targetBar.NameInput.TextBox
	local statusLabel = targetBar.Status
	local picker = panel:WaitForChild("Picker")
	local entryTemplate = picker:WaitForChild("Entry")

	local currentTarget: { UserId: number, Name: string, State: string }? = nil
	local actionButtons: { { Button: TextButton, NeedsTarget: boolean } } = {}

	------------------------------------------------------------------
	-- Picker
	------------------------------------------------------------------

	local function closePicker()
		picker.Visible = false
		for _, child in picker:GetChildren() do
			if child ~= entryTemplate then
				child:Destroy()
			end
		end
	end

	local function openPicker(sourceName: string, onPicked: ({ Id: string, Title: string }) -> ())
		local source = PICKER_SOURCES[sourceName]
		if not source then
			warn(`AdminController: no picker source named "{sourceName}"`)
			return
		end

		closePicker()
		for index, item in source() do
			local entry = entryTemplate:Clone()
			entry.Name = item.Id
			entry.Visible = true
			-- Same first-row offset and spacing the donor rows use, so picker
			-- entries sit on the identical rhythm as the command rows.
			entry.Position = UDim2.fromScale(0.5, 0.062 + (index - 1) * 0.0917)
			entry.Title.Text = item.Title
			entry.Hint.Text = item.Hint
			entry.SpawnFrame.Toggle.Activated:Connect(function()
				onPicked(item)
				closePicker()
			end)
			entry.Parent = picker
		end
		picker.Visible = true
	end

	------------------------------------------------------------------
	-- Target bar
	------------------------------------------------------------------

	local function refreshActionButtons()
		local enabled = currentTarget ~= nil and currentTarget.State ~= "NotFound"
		for _, entry in actionButtons do
			local usable = not entry.NeedsTarget or enabled
			entry.Button.Interactable = usable
			entry.Button.BackgroundTransparency = usable and 0 or DISABLED_TRANSPARENCY
		end
	end

	local function resolveTarget()
		local text = nameBox.Text
		if text == "" then
			currentTarget = nil
			statusLabel.Text = "no target set"
			refreshActionButtons()
			return
		end

		statusLabel.Text = "checking..."
		local result = Net:Invoke(RemoteConfig.Admin.ResolveTarget.Name, text)
		if not result or result.State == "NotFound" then
			currentTarget = nil
			statusLabel.Text = STATUS_TEXT.NotFound
		else
			currentTarget = result
			nameBox.Text = result.Name
			statusLabel.Text = STATUS_TEXT[result.State] or result.State
		end
		refreshActionButtons()
	end

	nameBox.FocusLost:Connect(resolveTarget)

	------------------------------------------------------------------
	-- Rows
	------------------------------------------------------------------

	local function wireRow(row: Frame, needsTarget: boolean)
		local commandName = row.Name
		local button = row.SpawnFrame.Toggle
		local buttonLabel = button.TextLabel
		local defaultText = buttonLabel.Text
		local primaryBox = row.InputFrame.TextBox
		local secondaryFrame = row:FindFirstChild("DurationInput")
		local secondaryBox = secondaryFrame and secondaryFrame.TextBox

		if UNWIRED_COMMANDS[commandName] then
			button.Interactable = false
			button.BackgroundTransparency = DISABLED_TRANSPARENCY
			row.Hint.Text = "not implemented yet"
			return
		end

		local pickerName = row:GetAttribute("Picker")
		if pickerName then
			-- The box is TextEditable = false, so a click just focuses it;
			-- hand that off to the picker and release focus immediately.
			primaryBox.Focused:Connect(function()
				primaryBox:ReleaseFocus()
				openPicker(pickerName, function(item)
					primaryBox.Text = item.Title
					row:SetAttribute("PickedId", item.Id)
				end)
			end)
		end

		local awaitingConfirm = false
		local confirmToken = 0

		local function resetConfirm()
			awaitingConfirm = false
			buttonLabel.Text = defaultText
		end

		button.Activated:Connect(function()
			if needsTarget and not currentTarget then
				return
			end

			if CONFIRM_COMMANDS[commandName] and not awaitingConfirm then
				awaitingConfirm = true
				buttonLabel.Text = "CONFIRM?"
				confirmToken += 1
				local token = confirmToken
				task.delay(CONFIRM_WINDOW, function()
					if awaitingConfirm and confirmToken == token then
						resetConfirm()
					end
				end)
				return
			end
			resetConfirm()

			Net:Invoke(RemoteConfig.Admin.RunCommand.Name, commandName, {
				UserId = currentTarget and currentTarget.UserId,
				A = row:GetAttribute("PickedId") or primaryBox.Text,
				B = secondaryBox and secondaryBox.Text or nil,
			})
		end)

		table.insert(actionButtons, { Button = button, NeedsTarget = needsTarget })
	end

	for _, tabName in TAB_NAMES do
		local needsTarget = TARGETED_TABS[tabName] == true
		for _, row in panel[tabName]:GetChildren() do
			if row:IsA("Frame") then
				wireRow(row, needsTarget)
			end
		end
	end

	------------------------------------------------------------------
	-- Tabs
	------------------------------------------------------------------

	local function showTab(activeName: string)
		closePicker()
		for _, tabName in TAB_NAMES do
			panel[tabName].Visible = (tabName == activeName)
			panel.Tabs[tabName].Toggle.BackgroundColor3 =
				(tabName == activeName) and ACTIVE_TAB_COLOR or INACTIVE_TAB_COLOR
		end
		targetBar.Visible = TARGETED_TABS[activeName] == true
	end

	for _, tabName in TAB_NAMES do
		panel.Tabs[tabName].Toggle.Activated:Connect(function()
			showTab(tabName)
		end)
	end

	------------------------------------------------------------------
	-- Open / close
	------------------------------------------------------------------

	-- AdminPanel has a valid CloseButton but a deliberately unset
	-- ToggleButton, so PopupController registered it and wired its close
	-- button but gave it no topbar icon - this keybind is the only way in.
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or input.KeyCode ~= AdminConfig.OPEN_KEYBIND then
			return
		end
		if panel.Visible then
			popupController.Close(panel)
		else
			popupController.Open(panel)
		end
	end)

	showTab("Player")
	closePicker()
	refreshActionButtons()
end

return AdminController
