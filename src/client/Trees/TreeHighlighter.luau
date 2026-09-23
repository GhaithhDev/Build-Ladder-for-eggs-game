--!strict
--[[
	TreeHighlighter

	The soft white outline on the tree you're close enough to hit, and the white flash
	when you hit it. One Highlight at a time, faded in and out, parented to the camera so
	the tree itself is never touched. Port of the mining system's Highlighter.

	A level that carries its own Outline (TreesConfig.Levels.VIP) is aimed at in that
	colour instead of white, and the permanent Highlight TreeController parented to
	the model is switched off for as long as it's the target: two Highlights sharing
	one adornee is undefined, and only one of them would render.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local TreesConfig = require(ReplicatedStorage.Shared.Configs.TreesConfig)

local TreeHighlighter = {}

--//Cache
local currentTree: Instance? = nil
local current: Highlight? = nil

local function tween(highlight: Highlight, time: number, goal: { [string]: any }): Tween
	local t = TweenService:Create(highlight, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
	t:Play()
	return t
end

-- The colour to aim at a tree in: its level's own Outline (a VIP tree stays gold
-- while it's targeted) or TreesConfig.Highlight's white. TreeController stamps the
-- level on every clone as the TreeLevel attribute.
local function ColorOf(tree: Instance): Color3
	local levelName = tree:GetAttribute("TreeLevel")
	local level = typeof(levelName) == "string" and TreesConfig.Levels[levelName]
	local outline = level and level.Outline
	return if outline then outline.Color else TreesConfig.Highlight.Color
end

-- The permanent Highlight TreeController hung on the model, if this level has one.
local function OwnOutlineOf(tree: Instance): Highlight?
	return tree:FindFirstChildOfClass("Highlight")
end

-- Outline this tree (or nothing). Cheap to call every frame.
function TreeHighlighter.SetTarget(tree: Instance?)
	if tree == currentTree then
		return
	end
	local cfg = TreesConfig.Highlight

	local old = current
	if old then
		tween(old, cfg.FadeTime, { OutlineTransparency = 1, FillTransparency = 1 }).Completed:Once(function()
			old:Destroy()
		end)
	end
	-- Hand the old target its own outline back (gone already if the model was
	-- destroyed - a break or a stage swap - which is fine, the new clone has one).
	local previous = currentTree and OwnOutlineOf(currentTree)
	if previous then
		previous.Enabled = true
	end
	currentTree = tree
	current = nil

	if tree and cfg.Enabled then
		local own = OwnOutlineOf(tree)
		if own then
			own.Enabled = false
		end

		local color = ColorOf(tree)
		local highlight = Instance.new("Highlight")
		highlight.Name = "TreeHighlight"
		highlight.Adornee = tree
		highlight.FillColor = color
		highlight.OutlineColor = color
		highlight.FillTransparency = 1
		highlight.OutlineTransparency = 1
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Parent = workspace.CurrentCamera
		tween(highlight, cfg.FadeTime, { OutlineTransparency = cfg.InRange })
		current = highlight
	end
end

local lastFlash = -math.huge
local lastFill = 1

-- Flash the outlined tree white, then settle back to the outline. fill: how solid the white
-- is (0 = solid); defaults to TreesConfig.Highlight.HitFill.
function TreeHighlighter.Flash(tree: Instance, fill: number?)
	local highlight = current
	if tree ~= currentTree or not highlight then
		return
	end
	local cfg = TreesConfig.Highlight
	local amount = fill or cfg.HitFill
	-- a hit and a stage swap land in the same moment: keep whichever flash is brighter
	local now = os.clock()
	if now - lastFlash < 0.05 and amount > lastFill then
		return
	end
	lastFlash, lastFill = now, amount

	highlight.FillTransparency = amount
	highlight.OutlineTransparency = 0
	tween(highlight, cfg.HitTime, { FillTransparency = 1, OutlineTransparency = cfg.InRange })
end

return TreeHighlighter
