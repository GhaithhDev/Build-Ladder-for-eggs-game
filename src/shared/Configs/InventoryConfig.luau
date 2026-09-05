local InventoryConfig = {}

InventoryConfig.CATEGORY_ATTRIBUTE = "Category"
InventoryConfig.ACTIVE_CATEGORY_ATTRIBUTE = "ActiveCategory"

-- Set on every Tool the server hands out, so a client asking to equip one can
-- name it unambiguously - Tool.Name isn't unique ("Dog (12 Kg)" repeats across
-- two identically-scaled dogs).
InventoryConfig.TOOL_ID_ATTRIBUTE = "ToolId"
-- Set on the Player by EquipService: the ToolId currently equipped, or nil.
-- Under Server Authority the client can no longer reparent a Tool onto its own
-- character, so tool.Parent == Character is a client-local guess; this attribute
-- is the only thing both sides agree on.
InventoryConfig.EQUIPPED_TOOL_ATTRIBUTE = "EquippedTool"

InventoryConfig.Categories = {
	Pets = "Pets",
	Eggs = "Eggs",
}

InventoryConfig.DEFAULT_CATEGORY = InventoryConfig.Categories.Pets

return InventoryConfig
