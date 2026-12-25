## Plays a meteor fight like a person at a mouse: sees one rock at a time, needs a
## moment to react, moves the crosshair at a limited speed and misses a little.
## Used by simulate.gd; not part of the game.
extends RefCounted

const FRAME := 1.0 / 60.0
## Pixels per second the hand moves the crosshair.
const HAND_SPEED := 2400.0
## Seconds after which the hand has drifted to another small error.
const DRIFT := 0.3
## The trigger is held from this distance to the point it wants to hit.
const CLOSE := 140.0
## Seconds a rock is in the field before the eye has found it.
const NOTICE := 0.4
## `error`: standard deviation of the aim in pixels, on each axis.
## `reaction`: seconds between seeing a rock break and going for the next.
## `head_start`: seconds a big rock counts as closer than it is. The better the
## player, the better the order.
## `keep_parts`: a blast must leave this many parts in the stock.
## `spare_bolts`: with little energy left, how many bolts more than the rock needs
## may be on the way before the finger leaves the trigger. The average player just
## holds it.
const SKILLS := {
	&"average": {"error": 35.0, "reaction": [0.25, 0.4], "head_start": 0.8, "keep_parts": 4, "spare_bolts": 99},
	&"sharp": {"error": 18.0, "reaction": [0.2, 0.3], "head_start": 1.6, "keep_parts": 4, "spare_bolts": 1},
}

var _dice := RandomNumberGenerator.new()


func _init(run_seed: int) -> void:
	_dice.seed = run_seed ^ 0x3C0D


## Plays [param defence] to the end. [param aim] is a key of [constant SKILLS],
## or auto (the gun aims) or none (nobody touches it).
func play(defence: FullMeteorDefence, aim: StringName) -> void:
	if aim == &"auto":
		defence.finish()
		return
	var skill: Dictionary = SKILLS.get(aim, {})
	var target: FullMeteorDefence.Rock = null
	var wait := 0.0
	var drift_left := 0.0
	var error := Vector2.ZERO
	var hand := defence.aim_at
	while not defence.is_over():
		if skill.is_empty():
			defence.step(FRAME)
			continue
		if target != null and not target.alive:
			target = null
			wait = _dice.randf_range(skill["reaction"][0], skill["reaction"][1])
		wait -= FRAME
		if target == null and wait <= 0.0:
			target = _most_urgent(defence, skill["head_start"])
		drift_left -= FRAME
		if drift_left <= 0.0:
			drift_left = DRIFT
			error = Vector2(_dice.randfn(0.0, skill["error"]), _dice.randfn(0.0, skill["error"]))
		var ready := false
		if target != null:
			var point := defence.lead_point(target) + error
			hand = hand.move_toward(point, HAND_SPEED * FRAME)
			var enough: bool = defence.bolts.size() >= target.hits_left + int(skill["spare_bolts"])
			ready = hand.distance_to(point) < CLOSE and not (enough and defence.energy < defence.energy_max / 2.0)
		defence.aim(hand)
		defence.set_firing(ready)
		_maybe_blast(defence, int(skill["keep_parts"]))
		defence.step(FRAME)


# The one that lands first, with a head start for big rocks. The capsule is left
# alone, but a stray bolt can hit it.
func _most_urgent(defence: FullMeteorDefence, head_start: float) -> FullMeteorDefence.Rock:
	var best: FullMeteorDefence.Rock = null
	var least := INF
	for rock in defence.rocks:
		if rock.kind == FullMeteorDefence.CAPSULE or rock.age < NOTICE or rock.at.y < 0.0 or rock.at.x < 0.0 or rock.at.x > defence.field.x:
			continue
		var time := _seconds_left(rock)
		if rock.kind == FullMeteorDefence.BIG:
			time -= head_start
		elif rock.kind == FullMeteorDefence.GOLD:
			time += 1.0
		if time < least:
			least = time
			best = rock
	return best


# Two big rocks at once, or one about to hit that the gun will not finish.
func _maybe_blast(defence: FullMeteorDefence, keep_parts: int) -> void:
	if defence.blast_problem() != &"" or defence.parts - defence.blast_cost < keep_parts:
		return
	var big := defence.rocks.filter(func(rock: FullMeteorDefence.Rock) -> bool: return rock.kind == FullMeteorDefence.BIG and rock.at.y > 0.0)
	for rock: FullMeteorDefence.Rock in big:
		var near := big.filter(func(other: FullMeteorDefence.Rock) -> bool: return other.at.distance_to(rock.at) < defence.blast_radius)
		if near.size() >= 2 or (_seconds_left(rock) < 0.6 and rock.hits_left >= 2):
			defence.blast(rock.at + Vector2(_dice.randfn(0.0, 35.0), _dice.randfn(0.0, 35.0)))
			return


func _seconds_left(rock: FullMeteorDefence.Rock) -> float:
	return rock.at.distance_to(rock.target) / rock.velocity.length()
