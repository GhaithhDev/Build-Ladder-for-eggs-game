--!strict
--[[
	TreeHighlighter

	The soft white outline on the tree you're close enough to hit, and the white flash
	when you hit it. One Highlight at a time, faded in and out, parented to the camera so
	the tree itself is never touched. Port of the mining system's Highlighter.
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
	currentTree = tree
	current = nil

	if tree and cfg.Enabled then
		local highlight = Instance.new("Highlight")
		highlight.Name = "TreeHighlight"
		highlight.Adornee = tree
		highlight.FillColor = cfg.Color
		highlight.OutlineColor = cfg.Color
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
