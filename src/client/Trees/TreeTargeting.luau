--!strict
--[[
	TreeTargeting

	Finding trees in the world for the axe. Port of the mining system's Rocks module,
	with the name-matching dropped: a tree is any Model tagged Tags.Tree, which
	TreeController stamps on every clone it spawns.
]]

--//Services
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)

local TreeTargeting = {}

-- The tree a part belongs to, or nil: the nearest ancestor Model tagged Tags.Tree.
-- Anything inside a character or NPC (a Model with a Humanoid) or a Tool is never a tree.
function TreeTargeting.FromPart(part: Instance): Model?
	local current: Instance? = part
	while current and current ~= workspace do
		if current:IsA("Tool") or (current:IsA("Model") and current:FindFirstChildOfClass("Humanoid")) then
			return nil
		end
		if current:IsA("Model") and CollectionService:HasTag(current, Tags.Tree) then
			return current
		end
		current = current.Parent
	end
	return nil
end

-- Studs from a point to the surface of a part's box (0 when the point is inside it).
function TreeTargeting.DistanceToPart(part: BasePart, point: Vector3): number
	local half = part.Size / 2
	local p = part.CFrame:PointToObjectSpace(point)
	local clamped = Vector3.new(
		math.clamp(p.X, -half.X, half.X),
		math.clamp(p.Y, -half.Y, half.Y),
		math.clamp(p.Z, -half.Z, half.Z)
	)
	return (p - clamped).Magnitude
end

-- The closest tree within range of a point, and the part of it that is closest. accept
-- (optional) can turn trees down, e.g. ones that are breaking.
function TreeTargeting.FindNearest(
	origin: Vector3,
	range: number,
	ignore: { Instance },
	accept: ((Model) -> boolean)?
): (Model?, BasePart?)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore

	local bestTree: Model? = nil
	local bestPart: BasePart? = nil
	local bestDistance = range
	for _, part in workspace:GetPartBoundsInRadius(origin, range, params) do
		local distance = TreeTargeting.DistanceToPart(part, origin)
		if distance <= bestDistance then
			local tree = TreeTargeting.FromPart(part)
			if tree and (not accept or accept(tree)) then
				bestTree, bestPart, bestDistance = tree, part, distance
			end
		end
	end
	return bestTree, bestPart
end

return TreeTargeting
