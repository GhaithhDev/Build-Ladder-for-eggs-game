local PartUtils = {}

-- Creates an invisible, anchored part that nothing can collide with, query, or
-- touch. Use it as an attachment point / positional marker rather than building
-- the same set of property assignments at every call site.
function PartUtils.createInvisiblePart(): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Parent = workspace
	return part
end

return PartUtils
