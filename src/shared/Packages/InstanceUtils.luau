local InstanceUtils = {}

-- Runs `callback` with `parent`'s child named `childName` as soon as it exists -
-- immediately if it's already there, otherwise once ChildAdded delivers it - then
-- stops listening. Use this instead of WaitForChild when the caller can't yield
-- (module Start functions, event handlers) and instead of a hand-rolled
-- FindFirstChild/ChildAdded pair. Returns the connection when it had to wait, so
-- the caller can cancel; returns nil when the child was already present.
function InstanceUtils.ObserveChild(
	parent: Instance,
	childName: string,
	callback: (child: Instance) -> ()
): RBXScriptConnection?
	local existing = parent:FindFirstChild(childName)
	if existing then
		callback(existing)
		return nil
	end

	local connection: RBXScriptConnection
	connection = parent.ChildAdded:Connect(function(child: Instance)
		if child.Name == childName then
			connection:Disconnect()
			callback(child)
		end
	end)
	return connection
end

-- Same as ObserveChild but keeps listening, so `callback` runs again every time a
-- child with that name is (re)parented in - for folders the server clears and
-- re-clones rather than reusing. Returns the connection so the caller can stop.
function InstanceUtils.ObserveChildPersistent(
	parent: Instance,
	childName: string,
	callback: (child: Instance) -> ()
): RBXScriptConnection
	local existing = parent:FindFirstChild(childName)
	if existing then
		callback(existing)
	end

	return parent.ChildAdded:Connect(function(child: Instance)
		if child.Name == childName then
			callback(child)
		end
	end)
end

-- Runs `callback` for every current child of `parent` and for every child added
-- afterwards. Returns the connection so the caller can stop listening.
function InstanceUtils.ObserveChildren(
	parent: Instance,
	callback: (child: Instance) -> ()
): RBXScriptConnection
	for _, child in parent:GetChildren() do
		callback(child)
	end
	return parent.ChildAdded:Connect(callback)
end

return InstanceUtils
