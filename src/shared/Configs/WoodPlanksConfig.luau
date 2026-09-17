-- Tuning for the pile of planks WoodPlanksService welds to a player's back:
-- one clone of the WoodPlank model per point of the Wood stat (exact 1:1, no
-- cap), laid out on a grid that fills across the back, then outward, then
-- stacks upward row by row for as long as the stat keeps climbing.
--
-- The plank's footprint is never authored here: the service reads the model's
-- bounding box at startup, turns it through PlankRotation and multiplies by
-- Scale, so re-modelling the plank or changing either number below is the
-- only edit needed.
local WoodPlanksConfig = {}

-- Path under ReplicatedStorage.Shared.Assets to the plank Model. It needs a
-- PrimaryPart (that's what gets welded to the torso).
WoodPlanksConfig.AssetPath = { "ClimbAssets", "WoodPlank" }

-- Planks shown = floor(Wood / WoodPerPlank). 1 = exactly one plank per wood.
WoodPlanksConfig.WoodPerPlank = 1

-- Model:ScaleTo applied to every clone. The authored plank is a full-size
-- ladder rung (~7.3 studs long), far too big to carry as-is.
WoodPlanksConfig.Scale = 0.4

-- Rotation applied to each plank inside its slot. The authored pivot stands the
-- rung on end; a quarter turn about Z lays it flat across the shoulders with
-- its thin side facing out from the back.
WoodPlanksConfig.PlankRotation = CFrame.Angles(0, 0, math.rad(90))

-- Footprint of one row: planks side by side across the back (X) and layered
-- outward from it (Z). Once a row is full the next one goes on top (Y), with
-- no limit on how tall the stack can get.
WoodPlanksConfig.Columns = 1
WoodPlanksConfig.Depth = 2

-- From the torso's centre to the point the bottom row's inner face and
-- underside rest against. +Z is behind the character; Y is where the stack
-- starts (-1 = the bottom edge of an R15 UpperTorso).
WoodPlanksConfig.BackOffset = CFrame.new(0, -1, 0.55)

-- Studs of air between neighbouring planks in every direction.
WoodPlanksConfig.Gap = 0.02

-- Max degrees each plank is tilted off its slot (seeded by slot index, so the
-- same pile looks the same after a respawn). 0 = perfectly machined.
WoodPlanksConfig.JitterDegrees = 2

-- Clones created per frame while a pile grows. A player joining with 500 wood
-- gets their pile over ~13 frames instead of one hitch. Shrinking is instant.
WoodPlanksConfig.PlanksPerBatch = 40

return WoodPlanksConfig
