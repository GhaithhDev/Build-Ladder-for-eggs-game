return {
	-- Egg Guards: each guard species has its own pair, keyed as
	-- "<GuardName>Idle"/"<GuardName>Walk", where <GuardName> matches the
	-- template's name under ReplicatedStorage.Shared.Assets.EggGuard (and the
	-- spawn point's Name in workspace.Functional.EggGuardsSpawnPositions).
	-- Add one pair per guard species the same way. TODO: replace with real ids.
	ChickenSleep = "rbxassetid://100807402155680",
	ChickenRun = "rbxassetid://81361492031369",
	ChickenWalk = "rbxassetid://81361492031369",
	ChickenWakeup = "rbxassetid://137656111065541",

	GooseSleeping = "rbxassetid://111694751243514",
	GooseRun = "rbxassetid://88351647493051",
	GooseWalk = "rbxassetid://121129587448407",
	GooseWakeup = "rbxassetid://135852596595354",

	ScorpionSleep = "rbxassetid://76653541607925",
	ScorpionRun = "rbxassetid://127045807381593",
	ScorpionWalk = "rbxassetid://126679924517905",
	ScorpionWakeup = "rbxassetid://137100289381571",

	PlayerTreadmillRun = "rbxassetid://913376220"
}
