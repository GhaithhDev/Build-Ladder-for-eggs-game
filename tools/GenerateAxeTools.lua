--[[
	One-time generator for the axe Tools the Axe Shop hands out.

	HOW TO USE
	1. Have `rojo serve` running (this reads ReplicatedStorage.Shared.Configs.AxesConfig) and
	   make sure Studio is in EDIT mode (not Play mode) - instances created here only stick
	   around permanently if built in Edit mode and then saved.
	2. Open the Command Bar (View tab > Command Bar).
	3. Paste this entire script in and press Enter.
	4. Save the place (Ctrl+S / Publish). This now exists as real, editable instances:
	     ReplicatedStorage.Shared.Assets.Axes     one Tool per AxesConfig.Items id
	5. Re-running this script is safe - it replaces whatever it created last time. Any hand
	   styling you've done ON TOP of these Tools will be lost on a re-run - treat it as a
	   starting point, not something to re-run casually once the models have been styled.

	The Tools are copies of the one StarterPack Axe with the head recoloured per axe (see
	AXE_LOOKS - give any axe you add to AxesConfig an entry there). The StarterPack copy is
	REMOVED once the copies exist: AxesService hands each player their equipped axe on spawn,
	and leaving it in StarterPack would give everyone two.

	The shop UI itself is hand-authored - Main.Frames.AxesFrame, opened by walking into
	Workspace.Functional.OpenFrames.AxesFrame - and is not generated here. See
	src/client/UI/AxesController.luau and src/server/Trees/AxesService.luau for the code
	that drives all of this.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPack = game:GetService("StarterPack")

local AxesConfig = require(ReplicatedStorage.Shared.Configs.AxesConfig)
local TreesConfig = require(ReplicatedStorage.Shared.Configs.TreesConfig)

-- The colour/material the two head parts of each Tool copy get. Anything not
-- listed here keeps the look of whatever it was copied from.
local AXE_LOOKS = {
	Wooden = { Head = Color3.fromRGB(126, 90, 46), Material = Enum.Material.Wood },
	Stone = { Head = Color3.fromRGB(110, 110, 115), Material = Enum.Material.Slate },
	Iron = { Head = Color3.fromRGB(72, 101, 111), Material = Enum.Material.Metal },
	Gold = { Head = Color3.fromRGB(230, 180, 40), Material = Enum.Material.Metal },
	Diamond = { Head = Color3.fromRGB(80, 215, 240), Material = Enum.Material.Glass },
}

-- The two MeshParts of the StarterPack Axe that make up the head (the other two
-- are the wooden shaft).
local HEAD_PART_NAMES = { "Handle", "Meshes/modelenakrainemine_Cube.003" }

--============================================================
-- ReplicatedStorage.Shared.Assets.Axes
--============================================================

local Assets = ReplicatedStorage.Shared.Assets
local existingAxes = Assets:FindFirstChild("Axes")

-- StarterPack still has the original on the first run; afterwards the default
-- axe's copy is the source, so re-running never needs the StarterPack one back.
local sourceTool = StarterPack:FindFirstChild(TreesConfig.Axe.ToolName)
	or (existingAxes and existingAxes:FindFirstChild(AxesConfig.DEFAULT_AXE))
if not (sourceTool and sourceTool:IsA("Tool")) then
	error(`GenerateAxeTools: no "{TreesConfig.Axe.ToolName}" Tool in StarterPack and no "{AxesConfig.DEFAULT_AXE}" under Assets.Axes to copy from.`)
end
-- Detach a pristine copy before the old folder goes, since the source may live in it.
local pristineTool = sourceTool:Clone()
pristineTool.Name = TreesConfig.Axe.ToolName
pristineTool:SetAttribute("AxeId", nil)
pristineTool:SetAttribute("Rarity", nil)

if existingAxes then
	existingAxes:Destroy()
end
local AxesFolder = Instance.new("Folder")
AxesFolder.Name = "Axes"
AxesFolder.Parent = Assets

for _, axeId in AxesConfig.SortedIds() do
	local tool = pristineTool:Clone()
	tool.Name = axeId
	tool.TextureId = AxesConfig.Items[axeId].Image

	local look = AXE_LOOKS[axeId]
	if look then
		for _, partName in HEAD_PART_NAMES do
			local part = tool:FindFirstChild(partName)
			if part and part:IsA("BasePart") then
				part.Color = look.Head
				part.Material = look.Material
			end
		end
	end
	tool.Parent = AxesFolder
end
pristineTool:Destroy()

local starterPackAxe = StarterPack:FindFirstChild(TreesConfig.Axe.ToolName)
if starterPackAxe then
	starterPackAxe:Destroy()
end

print("GenerateAxeTools: done. Assets.Axes is ready"
	.. (starterPackAxe and " (StarterPack.Axe moved into Assets.Axes)" or "") .. ". Save the place to keep it.")
