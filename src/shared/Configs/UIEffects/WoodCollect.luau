-- "+1 [wood]" collect effect (see client UIEffects/WoodCollect). When a tree grants
-- Wood, one small frame per Wood point bursts out around the tree on screen, hops
-- up, then flies along a curve into HUD.Stats.Wood, which pops and shakes as each
-- one lands while the counter ticks up. Sounds are SoundService.SFX child names;
-- "" or a missing child is skipped, so these are safe placeholders until real SFX
-- exist. Every number is a tunable placeholder, not final polish.
return {
	MaxFrames = 30, -- a 25-Wood tree makes 25 frames; anything bigger is capped here
	SpawnStagger = 0.03, -- seconds between one frame appearing and the next
	-- Every px value below is tuned for a viewport this many px tall and scaled to the
	-- real one at play time, so the effect takes the same share of a phone's screen.
	ReferenceViewportHeight = 1000,
	ScatterRadius = 200, -- px (at the reference height) around the origin the frames scatter into
	FrameHeight = 80, -- px (at the reference height) of a "+1 [icon]" frame (width follows the text)
	-- Hop: each frame scales in with a Back ease while rising this many px (at the reference height) and settling back.
	HopHeight = 50,
	HopTime = 0.35,

	-- Flight: a quadratic bezier from where the hop ended to the Stats.Wood frame,
	-- with the control point pushed sideways by up to CurveBend px (at the reference height) so paths fan out.
	FlyTime = 0.55,
	FlyTimeVariance = 0.15, -- +/- seconds, per frame, so they don't all land at once
	CurveBend = 160,
	FlyEasingStyle = Enum.EasingStyle.Quad,
	FlyEasingDirection = Enum.EasingDirection.In, -- slow start, fast arrival
	EndScale = 0.6, -- frames shrink to this by the time they arrive

	-- Trail: ghost copies of the icon dropped behind a flying frame, fading and shrinking away.
	TrailInterval = 0.035, -- seconds between ghosts
	TrailLifetime = 0.3,
	TrailScale = 0.8, -- ghost size relative to the frame's icon

	-- Landing feedback on HUD.Stats.Wood.
	PopScale = 1.25, -- the frame jumps to this scale then eases back to 1
	PopTime = 0.25,
	ShakePixels = 4, -- max px (at the reference height) the frame jitters from its resting position
	ShakeTime = 0.15, -- seconds of jitter per landing (re-triggers extend it)

	Sounds = {
		Burst = "WoodUIBurst", -- once per grant, as the frames appear
		Land = "WoodUILand", -- each time a frame reaches the counter
		LandMinInterval = 0.05, -- seconds between Land plays so 25 landings don't pile into noise
	},
}
