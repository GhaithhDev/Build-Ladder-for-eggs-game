local EggGuardsConfig = {}

-- Cadences
EggGuardsConfig.THINK_INTERVAL_MIN = 0.08 -- target selection / state decision (randomized - staggers the guards)
EggGuardsConfig.THINK_INTERVAL_MAX = 0.15
EggGuardsConfig.LOCOMOTION_STEP = 0.1 -- steer / repath-staleness check

-- Movement
EggGuardsConfig.REPATH_DISTANCE = 6 -- only recompute a path once the target has drifted this far (studs)
EggGuardsConfig.ARRIVE_EPSILON = 1 -- treated as "arrived back at spawn"

-- Chase steering: the aim point handed to the Humanoid is pushed PAST the
-- target, never at it. MoveTo is arrive-and-stop - the Humanoid tapers its
-- MoveDirection off and halts once the root reaches WalkToPoint - so aiming at
-- the target's exact position keeps a closing guard permanently inside that
-- arrival taper: full speed while far, then stutter and near-zero speed right
-- as it closes. The lead cancels the tick + replication lag that otherwise
-- leaves the aim point trailing a running player by several studs.
EggGuardsConfig.CHASE_AIM_OVERSHOOT = 12 -- studs to extend the aim point beyond the target
EggGuardsConfig.CHASE_LEAD_TIME = 0.2 -- seconds of target velocity to lead by (locomote tick + replication lag)
EggGuardsConfig.CHASE_MAX_LEAD = 8 -- clamp, so a sprinting target doesn't fling the aim point wide on a sharp turn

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
