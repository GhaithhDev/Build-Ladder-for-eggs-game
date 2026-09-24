export type BoostScope = "Player" | "Server"

export type BoostEntry = {
	Id: string,
	DisplayName: string,
	Scope: BoostScope,
	-- Player scope: LocalPlayer.PlayerData[ValueName].Value
	-- Server scope: workspace:GetAttribute(ValueName)
	ValueName: string,
	-- Optional: read the same way as ValueName (per Scope) and appended as
	-- "{DisplayName} x{n}: {countdown}" instead of "{DisplayName}: {countdown}".
	MultiplierValueName: string?,
}

-- Each entry drives one row in the bottom-right ActiveBoosts widget (see
-- ActiveBoostsController) whenever its remaining-seconds source is > 0.
-- Adding a future boost (a server-wide event, a second per-player boost) is
-- just a new entry here - no controller changes needed either way.
return {
	{
		Id = "SpeedBoost",
		DisplayName = "2x Speed",
		Scope = "Player",
		ValueName = "SpeedBoostRemainingSeconds",
	},
	{
		Id = "MoneyBoost",
		DisplayName = "2x Money",
		Scope = "Player",
		ValueName = "MoneyBoostRemainingSeconds",
	},
	{
		Id = "ServerBoost",
		DisplayName = "Server Boost",
		Scope = "Server",
		ValueName = "ServerBoostRemainingSeconds",
		MultiplierValueName = "ServerBoostMultiplier",
	},
	{
		Id = "AdminXpBoost",
		DisplayName = "Admin Speed Boost",
		Scope = "Server",
		ValueName = "AdminXpRemainingSeconds",
		MultiplierValueName = "AdminXpMultiplier",
	},
	-- Not a multiplier, but the same "server-wide, timed" shape: the FreezeGuards
	-- dev product (FreezeGuardsService syncs the attribute).
	{
		Id = "GuardsFrozen",
		DisplayName = "Guards Frozen",
		Scope = "Server",
		ValueName = "GuardsFrozenRemainingSeconds",
	},
} :: { BoostEntry }
