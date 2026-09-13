local EggsConfig = require(script.Parent.EggsConfig)
local EggGuardsConfig = {}

-- Cadences
EggGuardsConfig.THINK_INTERVAL_MIN = 0.08 -- target selection / state decision (randomized - staggers the guards)
EggGuardsConfig.THINK_INTERVAL_MAX = 0.15
EggGuardsConfig.LOCOMOTION_STEP = 0.1 -- steer / repath-staleness check

-- Movement
EggGuardsConfig.REPATH_DISTANCE = 6 -- only recompute a path once the target has drifted this far (studs)
EggGuardsConfig.ARRIVE_EPSILON = 3 -- treated as "arrived back at spawn"
EggGuardsConfig.RECORD_Y_AFTER = 5 -- record the y position of the guard after 5 seconds of it's spawn
-- Chase movement: a Chasing guard is driven directly by CFrame every Heartbeat
-- (EggGuardsService.stepChase), not by the Humanoid or pathfinding.
EggGuardsConfig.CHASE_SPEED_MULTIPLIER = 1 -- scales each guard's own Humanoid.WalkSpeed
EggGuardsConfig.CHASE_TURN_SPEED = 12 -- max radians/sec the guard can rotate while chasing
EggGuardsConfig.NORMAL_SPEED_AT = 100
EggGuardsConfig.INCREASE_SPEED_EVERY = 1.5 --this means that the speed will increase a stud per second for every 3 stud of distance (only for chasing)

-- Target prediction: a player's character is network-owned by their client, so
-- the position the server reads is stale by roughly their ping. The chase aims
-- at where they're heading instead of where they were.
EggGuardsConfig.CHASE_HISTORY_SAMPLES = 8 -- frames of position history kept per tracked target
EggGuardsConfig.CHASE_PREDICTION_TIME = 0.15 -- seconds of predicted motion, on top of ping compensation
EggGuardsConfig.CHASE_MAX_PREDICTION = 12 -- studs; clamp so a sharp turn can't fling the aim point wide
EggGuardsConfig.CHASE_MAX_SAMPLE_GAP = 0.5 -- a longer gap between samples means a stall - reset the history
EggGuardsConfig.CHASE_TELEPORT_DISTANCE = 30 -- a single-frame jump this big is a teleport, not running - reset

-- Hysteresis: once Idle, a guard only leaves again after drifting past THIS
-- (wider) distance - not ARRIVE_EPSILON again. Without a gap between the two
-- thresholds, a guard that settles right at the edge of ARRIVE_EPSILON (e.g.
-- a fast one like the Goose, whose momentum carries it slightly past on
-- approach) flips Idle -> ReturningToSpawn -> Idle every think tick forever
-- instead of ever actually settling.
EggGuardsConfig.LEAVE_SPAWN_DISTANCE = 3

-- How long (seconds) an Idle guard takes to tween back to its spawn point's
-- original facing.
EggGuardsConfig.RETURN_FACING_TWEEN_TIME = 0.6

-- How long (seconds) a guard holds still playing its one-shot Wakeup
-- animation, from Idle, before it actually starts chasing. Matches the real
-- ChickenWakeup clip length (0.5s) - retune if other guard species' wake-up
-- clips run a different length.
EggGuardsConfig.WAKEUP_DURATION = 0.5

-- Seconds after a guard wakes up on a carrier before that player hears the
-- ChaseStart cue - skipped if the guard isn't still chasing them by then.
EggGuardsConfig.CHASE_START_SOUND_DELAY = .01

-- Retrieve: while RetrievingEgg, a guard within this distance (studs) of a
-- dropped egg in its own area picks it up and carries it home.
EggGuardsConfig.RETRIEVE_DISTANCE = 3

-- Catch: while Chasing, a guard within this distance (studs) of its target
-- force-drops the egg and ragdolls/knocks the player back.
EggGuardsConfig.CATCH_DISTANCE = 4
EggGuardsConfig.STUN_DURATION = .5
EggGuardsConfig.KNOCKBACK_FORCE = 145
EggGuardsConfig.KNOCKBACK_UPWARD_FORCE = 15

return EggGuardsConfig
