## One meteor fight, complete and without any node: rocks fall towards three
## rooms of the station, the player aims one gun at them, and [method result]
## says what got through. [FullColony] creates it, a view draws it and passes the
## mouse on; without a view the colony calls [method finish].
##
## Everything happens in the field of assets/data/full_mode/defence.json: 1920 x 1080, y
## down, the roof of the hull at [member hull_y]. Time only moves through
## [method step], in fixed substeps, so the same seed and the same inputs give
## the same fight at any frame rate.
## [codeblock]
## # In a view, connected to Colony.defence_requested(defence, wave):
## colony.accept_defence(self)     # inside the handler, or the colony settles it
## defence.aim(mouse)              # every frame
## defence.set_firing(held)
## defence.step(minf(real_delta, 0.1))
## for event in defence.take_events(): ...
## if defence.is_over(): ...       # result card, then on Continue:
## colony.settle_defence(defence.result())
## [/codeblock]
##
## [b]Events[/b], in the order they happened. All have `type` and `at` (Vector2):
## - go: the countdown is over.
## - incoming {id, kind, section}: a rock entered the field.
## - peak {count}: in [constant PEAK_WARNING] seconds `count` big rocks come at once.
## - shot {angle, bolts}: `at` is the muzzle.
## - empty: the trigger is held but there is no energy; at most twice a second.
## - hit {id, kind, hits_left}: a rock was hit and holds.
## - burst {id, kind, radius, parts, blast}: a rock is destroyed; `parts` is what
##   really went into the stock, `blast` whether the blast did it.
## - capsule_lost {id, blast}: the supply capsule was shot down.
## - blast {radius, rocks}: `rocks` is how many it reached.
## - refused {reason}: no blast; &"parts" = too few, &"wait" = still charging.
## - combo {count, parts}: ten more hits in a row.
## - combo_lost {count}: a bolt was wasted; `count` is what the row was.
## - leak {id, kind, section, room_id, breach, hull}: a rock hit the hull.
## - landed {id, section, room_id, food}: the capsule arrived.
## - over: nothing is left to shoot at.
class_name FullMeteorDefence
extends RefCounted

enum Phase { COUNTDOWN, FIGHT, OVER }

const CONFIG_PATH := "res://assets/data/full_mode/defence.json"
const SMALL := &"small"
const BIG := &"big"
const FAST := &"fast"
const GOLD := &"gold"
const CAPSULE := &"capsule"
## The hull is drawn and hit in this many equal sections, one for each room.
const SECTIONS := 3
const REFUSED_PARTS := &"parts"
const REFUSED_WAIT := &"wait"
# Nothing can take this long; a fight that does is a broken data file, and the
# colony must not wait for it for ever.
const _LONGEST := 90.0
# Seconds between two big rocks of one group that fall on the same room.
const _BEHIND := 0.7
## Seconds between the event `peak` and the largest group of big rocks.
const PEAK_WARNING := 1.0
# No small or fast rock enters this long before the peak: a rest to charge the gun.
const _PEAK_REST := 2.0
# Ways down that are drawn for the capsule, to find one clear of the big rocks.
const _CAPSULE_TRIES := 12


## Something falling. The view may keep a reference; [member alive] turns false.
class Rock extends RefCounted:
	var id: int
	## SMALL, BIG, FAST, GOLD or CAPSULE.
	var kind: StringName
	var at: Vector2
	## Pixels per second; constant, so a lead can be learnt.
	var velocity: Vector2
	var radius: float
	var hits_left: int
	var hits: int
	## Section of the hull it falls on, 0 to 2 from the left; -1 for a drifter.
	var section: int = -1
	## Point of the hull it falls on.
	var target: Vector2
	## Which picture to draw, from 0.
	var variant: int
	## Radians, and radians per second.
	var angle: float
	var spin: float
	## Seconds since it entered.
	var age: float = 0.0
	## Seconds after the countdown at which it enters; pieces have none.
	var enters_at: float = 0.0
	## True for the pieces of a big rock.
	var is_piece: bool = false
	var alive: bool = true
	# Whether auto-fire goes for this one.
	var tracked: bool = false
	# Fixed when it is planned, so the pieces do not depend on when it breaks.
	var pieces: Array[Dictionary] = []
	var _before: Vector2


## A bolt in flight.
class Bolt extends RefCounted:
	var id: int
	var at: Vector2
	var velocity: Vector2
	# The pull of the trigger it belongs to; twin bolts share one.
	var shot: int
	var target_id: int = -1
	var is_auto: bool = false


## Contents of [constant CONFIG_PATH].
var config: Dictionary
## The wave as [method FullColony.next_wave] describes it.
var wave: Dictionary
var phase: Phase = Phase.COUNTDOWN
var countdown_left: float = 0.0
## Seconds since the countdown ended.
var elapsed: float = 0.0
## Seconds simulated time lags behind the calls of [method step]. A view can draw
## at `at + velocity * lag` for smooth motion at any frame rate.
var lag: float = 0.0
## Everything in the field right now.
var rocks: Array[Rock] = []
var bolts: Array[Bolt] = []
## What happened since [method take_events]; see the top of this file.
var events: Array[Dictionary] = []

var field: Vector2
## Height of the roof.
var hull_y: float
## The point the barrel turns around.
var gun: Vector2
var barrel_length: float
## Where the gun points: the player's crosshair, or the gun's own with auto-fire.
var aim_at: Vector2

var energy: float = 0.0
var energy_max: float = 0.0
## Energy per second, fixed for the whole fight.
var recharge: float = 0.0
## Power the station had left when the wave came; below 0 is a deficit.
var spare_power: float = 0.0
## The gun aims and fires by itself. Can be changed at any time; it never makes a
## combo and never uses the blast.
var auto_fire: bool = false
## Bolts per shot.
var bolts_per_shot: int = 1

## Seconds until the next blast.
var blast_left: float = 0.0
var blast_radius: float = 0.0
## Parts one blast costs.
var blast_cost: int = 0
## Parts in the stock now, with what this fight took and gave.
var parts: int = 0
## Room for parts and food in the stock; Colony sets both.
var parts_room: int = 1 << 30
var food_room: int = 1 << 30

## Hits in a row without a wasted bolt.
var combo: int = 0
var best_combo: int = 0

var _dt: float
var _plan: Array = []
var _planned_hostile: int = 0
# The largest group of big rocks: when it enters, how many, and whether it was announced.
var _peak_at: float = INF
var _peak_size: int = 0
var _next_id: int = 1
var _next_shot: int = 1
# Shot -> {left, hit, spared}.
var _shots: Dictionary = {}
# The rock that broke last, and when; see _spare_late_bolts().
var _broken: Rock
var _broken_at: float = 0.0
var _firing: bool = false
var _fire_left: float = 0.0
var _empty_left: float = 0.0
# Dice for what depends on play; the plan has its own.
var _rng := RandomNumberGenerator.new()
var _auto_target: int = -1
var _auto_wait: float = 0.0
var _auto_error: Vector2
var _used_auto: bool = false

var _parts_gained: int = 0
var _parts_spent: int = 0
var _food_gained: int = 0
var _hull_lost: int = 0
var _hostile_total: int = 0
var _hostile_destroyed: int = 0
var _big_total: int = 0
var _big_stopped: int = 0
var _gold_total: int = 0
var _gold_destroyed: int = 0
var _capsule_total: int = 0
var _capsule_landed: int = 0
var _breaches: Array[StringName] = []
var _shots_fired: int = 0
var _shots_hit: int = 0


## Reads the data file; reports with push_error and returns {} when it is broken.
static func load_config(path: String = CONFIG_PATH) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		push_error("MeteorDefence: %s is missing or not a JSON object" % path)
		return {}
	return data


## Sets the fight up. [param p_wave] needs `rocks` (kind -> number), `seconds` and
## `rooms` (from the left); `pace` makes its rocks faster, `tough` makes its big ones
## take that many more hits, `peak` is how many of those come at once and `practice`
## is extra energy per second, for a first fight in which nobody saves energy yet.
## [param p_parts] is the stock the blast is paid from.
## [param upgrades] may hold `bolts` (bolts per shot) and `recharge` (a factor).
func configure(p_config: Dictionary, p_wave: Dictionary, p_seed: int, p_spare_power: float, p_parts: int, upgrades: Dictionary = {}) -> void:
	config = p_config
	wave = p_wave
	_rng.seed = p_seed ^ 0x2F6E2B1
	_dt = 1.0 / config["steps_per_second"]
	countdown_left = config["countdown"]
	var area: Dictionary = config["field"]
	field = Vector2(area["width"], area["height"])
	hull_y = area["hull_y"]
	gun = Vector2(area["gun"][0], area["gun"][1])
	barrel_length = area["barrel"]
	aim_at = Vector2(gun.x, field.y * 0.3)
	var rule: Dictionary = config["gun"]
	spare_power = p_spare_power
	energy_max = rule["energy"]
	energy = energy_max
	if spare_power < 0.0:
		recharge = rule["recharge_deficit"]
	else:
		recharge = rule["recharge"] + rule["recharge_per_spare"] * minf(spare_power, rule["spare_max"])
	recharge *= upgrades.get("recharge", 1.0)
	recharge += wave.get("practice", 0.0)
	bolts_per_shot = int(upgrades.get("bolts", 1))
	blast_radius = config["blast"]["radius"]
	blast_cost = int(config["blast"]["parts"])
	parts = p_parts
	var dice := RandomNumberGenerator.new()
	dice.seed = p_seed
	_make_plan(dice)


## Advances the fight by [param delta] real seconds.
func step(delta: float) -> void:
	lag += maxf(delta, 0.0)
	# The margin keeps 1/60 at exactly two steps of 1/120.
	while lag >= _dt - 0.000001:
		lag = maxf(0.0, lag - _dt)
		if phase == Phase.OVER:
			lag = 0.0
			return
		_advance()


## Points the gun at [param at], in field coordinates. Ignored with auto-fire.
func aim(at: Vector2) -> void:
	if not auto_fire:
		aim_at = at


## Presses or releases the trigger. It stays as it is until the next call.
func set_firing(on: bool) -> void:
	_firing = on


## Sets off a blast at [param at] and pays for it. False when it is refused; the
## `refused` event has the reason.
func blast(at: Vector2) -> bool:
	if phase != Phase.FIGHT:
		return false
	if blast_left > 0.0 or parts < blast_cost:
		_tell(&"refused", at, {"reason": REFUSED_WAIT if blast_left > 0.0 else REFUSED_PARTS})
		return false
	blast_left = config["blast"]["seconds"]
	parts -= blast_cost
	_parts_spent += blast_cost
	var reached := rocks.filter(func(rock: Rock) -> bool:
		return rock.alive and rock.at.distance_to(at) <= blast_radius + rock.radius)
	_tell(&"blast", at, {"radius": blast_radius, "rocks": reached.size()})
	for rock: Rock in reached:
		_damage(rock, int(config["blast"]["damage"]), rock.at, true)
	_sweep()
	return true


## Why a blast would be refused now: REFUSED_PARTS, REFUSED_WAIT or empty.
func blast_problem() -> StringName:
	if parts < blast_cost:
		return REFUSED_PARTS
	return REFUSED_WAIT if blast_left > 0.0 else &""


## True once the last rock is gone.
func is_over() -> bool:
	return phase == Phase.OVER


## Plays the rest of the fight at once with auto-fire.
func finish() -> void:
	auto_fire = true
	while phase != Phase.OVER:
		_advance()


## Unit vector the barrel points along. Never into the hull.
func direction() -> Vector2:
	var angle := (aim_at - gun).angle()
	var lowest := deg_to_rad(config["field"]["lowest_angle"])
	if angle > PI / 2.0:
		angle -= TAU  # Down left: nearest to the left limit.
	return Vector2.from_angle(clampf(angle, -PI + lowest, -lowest))


## Where to aim to hit [param rock] with a bolt fired now.
func lead_point(rock: Rock) -> Vector2:
	var speed: float = config["gun"]["bolt_speed"]
	var point := rock.at
	for i in 4:
		point = rock.at + rock.velocity * maxf(0.0, gun.distance_to(point) - barrel_length) / speed
	return point


## Rocks that can still do harm: those in the field and those to come. A big one
## counts with its pieces from the start, so the number only ever falls.
func rocks_left() -> int:
	var count := _planned_hostile
	for rock in rocks:
		count += _weight(rock)
	return count


## The section under [param x], 0 to 2.
func section_at(x: float) -> int:
	return clampi(int(x / field.x * SECTIONS), 0, SECTIONS - 1)


## Room of a section, or empty when the wave names none.
func room_of(section: int) -> StringName:
	var rooms: Array = wave.get("rooms", [])
	return StringName(rooms[section % rooms.size()]) if section >= 0 and not rooms.is_empty() else &""


## Breaches so far, as room ids in the order of the hits.
func breaches() -> Array[StringName]:
	return _breaches


## Hands the new events over and forgets them.
func take_events() -> Array[Dictionary]:
	var new_events := events
	events = []
	return new_events


## What the fight brought, up to now:
## - rocks_total, rocks_destroyed: everything that could hit the hull, the pieces
##   of big rocks included; gold_total, gold_destroyed;
## - big_total, big_stopped;
## - breaches: room ids in the order of the hits, one room can be there twice;
## - hull_lost: from the small and fast rocks;
## - parts_gained, parts_spent, food_gained; capsule_total, capsule_landed;
## - best_combo, shots, shots_hit, used_auto;
## - judgement: English name from the data file, for tr().
func result() -> Dictionary:
	return {
		"rocks_total": _hostile_total, "rocks_destroyed": _hostile_destroyed,
		"gold_total": _gold_total, "gold_destroyed": _gold_destroyed,
		"big_total": _big_total, "big_stopped": _big_stopped,
		"breaches": _breaches.duplicate(), "hull_lost": _hull_lost,
		"parts_gained": _parts_gained, "parts_spent": _parts_spent, "food_gained": _food_gained,
		"capsule_total": _capsule_total, "capsule_landed": _capsule_landed,
		"best_combo": best_combo, "shots": _shots_fired, "shots_hit": _shots_hit,
		"used_auto": _used_auto, "judgement": _judgement(),
	}


# --- the plan -----------------------------------------------------------------

# Everything that will fall, drawn before the first shot: a quiet opening with
# one big rock, a peak with several at once, a last burst of small ones.
func _make_plan(dice: RandomNumberGenerator) -> void:
	var counts: Dictionary = wave.get("rocks", {})
	var window: float = maxf(1.0, wave.get("seconds", 20.0) - config["last_spawn_before_end"])
	var sections := _deal_sections(int(counts.get("big", 0)), dice)
	var tracked := _deal_tracked(sections.size(), dice)
	var big_times := _big_times(sections.size(), dice)
	_find_peak(big_times, window)
	for i in sections.size():
		# Two of a group over the same room would be drawn on top of each other.
		var behind := 0
		for k in i:
			behind += int(big_times[k] == big_times[i] and sections[k] == sections[i])
		_plan_rock(big_times[i] * window + behind * _BEHIND, BIG, sections[i], tracked[i], dice)
	for i in int(counts.get("small", 0)):
		# A third each: opening, around the peak, last burst.
		var span: Array = [[0.02, 0.35], [0.46, 0.74], [0.8, 1.0]][i % 3]
		# The very last one closes the fight, so its length is what the data says.
		var share := 1.0 if i == 2 else dice.randf_range(span[0], span[1])
		_plan_rock(_after_rest(share * window), SMALL, dice.randi_range(0, SECTIONS - 1), _is_tracked(dice), dice)
	for i in int(counts.get("fast", 0)):
		_plan_rock(_after_rest(dice.randf_range(0.3, 0.92) * window), FAST, dice.randi_range(0, SECTIONS - 1), _is_tracked(dice), dice)
	for i in int(counts.get("gold", 0)):
		_plan_rock((0.22 + 0.42 * i + dice.randf_range(0.0, 0.1)) * window, GOLD, -1, _is_tracked(dice), dice)
	for i in int(counts.get("capsule", 0)):
		_plan_capsule(window, dice)
	for i in _plan.size():
		_plan[i].append(i)
	# The number decides ties, because sort_custom is not stable.
	_plan.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[2] < b[2]))


# Shares of the spawn window. The first is early and alone. The others come in
# groups with a rest between them to charge the gun: `peak` of them at once past the
# middle (2 when the wave does not say), the rest in groups of one less.
func _big_times(count: int, dice: RandomNumberGenerator) -> Array[float]:
	var times: Array[float] = []
	if count > 0:
		times.append(dice.randf_range(0.03, 0.08))
	if count < 2:
		return times
	var peak := clampi(int(wave.get("peak", 2)), 1, count - 1)
	var size := maxi(1, peak - 1)
	var others := ceili(float(count - 1 - peak) / size)
	var peak_place := (others + 1) / 2
	var left := count - 1
	for place in others + 1:
		var at := 0.2 + 0.75 * (place + 0.5) / (others + 1) + dice.randf_range(-0.03, 0.03)
		var here := peak if place == peak_place else mini(size, left - (peak if place < peak_place else 0))
		for i in here:
			times.append(at)
		left -= here
	return times


# The first of the largest groups.
func _find_peak(big_times: Array[float], window: float) -> void:
	for time in big_times:
		if big_times.count(time) > maxi(1, _peak_size):
			_peak_size = big_times.count(time)
			_peak_at = time * window


# Moves what would enter in the rest before the peak to just behind it.
func _after_rest(time: float) -> float:
	return time + _PEAK_REST if time > _peak_at - _PEAK_REST and time <= _peak_at else time


# Beside the gun and never behind it, and of a few ways down the one that stays
# furthest from the big rocks: whoever shoots at those must be able to spare it.
func _plan_capsule(window: float, dice: RandomNumberGenerator) -> void:
	var best: Rock = null
	var widest := -1.0
	for i in _CAPSULE_TRIES:
		var rock := _draw_rock(dice.randf_range(0.3, 0.7) * window, CAPSULE, 0 if dice.randf() < 0.5 else SECTIONS - 1, dice)
		var gap := INF
		for entry: Array in _plan:
			if entry[1].kind == BIG:
				gap = minf(gap, _nearest_pass(rock, entry[1]))
		if gap > widest:
			widest = gap
			best = rock
	_add_to_plan(best)


# The smallest distance between two planned rocks while both are in the field.
func _nearest_pass(one: Rock, other: Rock) -> float:
	var from := maxf(one.enters_at, other.enters_at)
	var to := minf(_lands_at(one), _lands_at(other))
	if to <= from:
		return INF
	var gap := func(time: float) -> Vector2:
		return one.at + one.velocity * (time - one.enters_at) - other.at - other.velocity * (time - other.enters_at)
	return Geometry2D.get_closest_point_to_segment(Vector2.ZERO, gap.call(from), gap.call(to)).length()


func _lands_at(rock: Rock) -> float:
	return rock.enters_at + rock.at.distance_to(rock.target) / rock.velocity.length()


# Spread evenly, and never the same section twice in a row: the pair at the peak
# comes from two sides.
func _deal_sections(count: int, dice: RandomNumberGenerator) -> Array[int]:
	var dealt: Array[int] = []
	var deck: Array[int] = []
	while dealt.size() < count:
		if deck.is_empty():
			for section in SECTIONS:
				deck.append(section)
		var pick := dice.randi_range(0, deck.size() - 1)
		if not dealt.is_empty() and deck[pick] == dealt[-1]:
			if deck.size() == 1:
				deck.clear()
				continue
			pick = (pick + 1) % deck.size()
		dealt.append(deck.pop_at(pick))
	return dealt


# Auto-fire keeps its share in every single wave, not only on average.
func _deal_tracked(count: int, dice: RandomNumberGenerator) -> Array[bool]:
	var share: float = config["auto"]["big_share"] * count
	var wanted := int(share) + int(dice.randf() < share - int(share))
	var dealt: Array[bool] = []
	for i in count:
		dealt.append(dice.randf() < float(wanted) / (count - i))
		wanted -= int(dealt[-1])
	return dealt


func _is_tracked(dice: RandomNumberGenerator) -> bool:
	return dice.randf() < config["auto"]["other_share"]


func _plan_rock(time: float, kind: StringName, section: int, tracked: bool, dice: RandomNumberGenerator) -> void:
	var rock := _draw_rock(time, kind, section, dice)
	rock.tracked = tracked
	_add_to_plan(rock)


func _draw_rock(time: float, kind: StringName, section: int, dice: RandomNumberGenerator) -> Rock:
	var def: Dictionary = config["rocks"][String(kind)]
	var rock := _new_rock(kind, dice)
	rock.enters_at = time
	rock.section = section
	if kind == BIG:
		rock.hits += int(wave.get("tough", 0))
		rock.hits_left = rock.hits
	var pace: float = wave.get("pace", 1.0)
	var speed := dice.randf_range(def["speed"][0], def["speed"][1]) * (1.0 if _is_friendly(kind) else pace)
	if def.get("drifts", false):
		var from_left := dice.randf() < 0.5
		rock.at = Vector2(-rock.radius if from_left else field.x + rock.radius, dice.randf_range(0.14, 0.32) * field.y)
		rock.target = Vector2(field.x - rock.at.x, rock.at.y + dice.randf_range(-60.0, 90.0))
	else:
		var width := field.x / SECTIONS
		var share := dice.randf_range(0.18, 0.82)
		var slant := dice.randf_range(-1.0, 1.0)
		if section == SECTIONS / 2:
			# The gun hides the middle of its own room, so there a rock falls to the
			# left or the right of it and never crosses the barrel on the way.
			var side := -1.0 if share < 0.5 else 1.0
			share = 0.5 + side * remap(absf(share - 0.5), 0.0, 0.32, 0.3, 0.39)
			slant = absf(slant) * side
		rock.target = Vector2(width * (section + share), hull_y)
		rock.at = Vector2(clampf(rock.target.x + slant * config["slant"], 60.0, field.x - 60.0), -rock.radius)
	rock.velocity = rock.at.direction_to(rock.target) * speed
	# Pieces start halfway down, so they never get the pace of the wave: whoever
	# breaks a big rock must have the time to go for them too.
	for i in int(def.get("split", 0)):
		var small: Dictionary = config["rocks"]["small"]
		var spread: Array = config["split_spread"]
		rock.pieces.append({
			# One to each side.
			"offset": dice.randf_range(spread[0], spread[1]) * (1.0 if i % 2 == 0 else -1.0),
			"speed": dice.randf_range(small["speed"][0], small["speed"][1]), "tracked": _is_tracked(dice),
			"variant": dice.randi_range(0, int(small["variants"]) - 1), "spin": dice.randf_range(-2.5, 2.5),
		})
	return rock


func _add_to_plan(rock: Rock) -> void:
	_plan.append([rock.enters_at, rock])
	_planned_hostile += _weight(rock)
	_hostile_total += int(_is_hostile(rock.kind))
	_big_total += int(rock.kind == BIG)
	_gold_total += int(rock.kind == GOLD)
	_capsule_total += int(rock.kind == CAPSULE)


func _new_rock(kind: StringName, dice: RandomNumberGenerator) -> Rock:
	var def: Dictionary = config["rocks"][String(kind)]
	var rock := Rock.new()
	rock.kind = kind
	rock.radius = def["radius"]
	rock.hits = int(def["hits"])
	rock.hits_left = rock.hits
	rock.variant = dice.randi_range(0, int(def.get("variants", 1)) - 1)
	rock.angle = dice.randf_range(0.0, TAU)
	rock.spin = dice.randf_range(-1.2, 1.2)
	if _is_friendly(kind):
		rock.angle = 0.0
		rock.spin = 0.0
	return rock


# --- one substep ----------------------------------------------------------------

func _advance() -> void:
	if phase == Phase.COUNTDOWN:
		countdown_left = maxf(0.0, countdown_left - _dt)
		if countdown_left > _dt / 2.0:
			return
		countdown_left = 0.0
		phase = Phase.FIGHT
		_tell(&"go", gun, {})
	elapsed += _dt
	if _peak_size > 0 and elapsed >= _peak_at - PEAK_WARNING:
		_tell(&"peak", Vector2(field.x / 2.0, 0.0), {"count": _peak_size})
		_peak_size = 0
	while not _plan.is_empty() and _plan[0][0] <= elapsed:
		var rock: Rock = _plan.pop_front()[1]
		_planned_hostile -= _weight(rock)
		_enter(rock)
	for rock in rocks:
		rock._before = rock.at
		rock.at += rock.velocity * _dt
		rock.angle += rock.spin * _dt
		rock.age += _dt
	_run_gun()
	_move_bolts()
	_land_rocks()
	_sweep()
	if (_plan.is_empty() and rocks.is_empty()) or elapsed > _LONGEST:
		phase = Phase.OVER
		_tell(&"over", gun, {})


func _enter(rock: Rock) -> void:
	rock.id = _next_id
	_next_id += 1
	rocks.append(rock)
	_tell(&"incoming", rock.at, {"id": rock.id, "kind": rock.kind, "section": rock.section})


func _run_gun() -> void:
	energy = minf(energy_max, energy + recharge * _dt)
	blast_left = maxf(0.0, blast_left - _dt)
	_fire_left = maxf(0.0, _fire_left - _dt)
	_empty_left = maxf(0.0, _empty_left - _dt)
	var wants := _aim_by_itself() if auto_fire else _firing
	if not wants or _fire_left > 0.0:
		return
	if energy < 1.0:
		# The gun's own computer waits; it does not click.
		if _empty_left <= 0.0 and not auto_fire:
			_empty_left = config["gun"]["empty_gap"]
			_tell(&"empty", _muzzle(), {})
		return
	_shoot()


func _muzzle() -> Vector2:
	return gun + direction() * barrel_length


func _shoot() -> void:
	var rule: Dictionary = config["gun"]
	energy -= 1.0
	_fire_left = 1.0 / rule["shots_per_second"]
	_shots_fired += 1
	var way := direction()
	for i in bolts_per_shot:
		var bolt := Bolt.new()
		bolt.id = _next_id
		_next_id += 1
		bolt.at = _muzzle() + way.orthogonal() * (i - (bolts_per_shot - 1) / 2.0) * rule["twin_gap"]
		bolt.velocity = way * rule["bolt_speed"]
		bolt.shot = _next_shot
		bolt.is_auto = auto_fire
		bolt.target_id = _auto_target if auto_fire else -1
		bolts.append(bolt)
	# Nobody lets go of the trigger in the moment the rock breaks.
	var late: bool = _broken != null and elapsed - _broken_at <= config["combo"]["grace"] and _is_in_line(_broken, gun, way)
	_shots[_next_shot] = {"left": bolts_per_shot, "hit": false, "spared": late}
	_next_shot += 1
	_tell(&"shot", _muzzle(), {"angle": way.angle(), "bolts": bolts_per_shot})


# Bolts are tested along the whole way of the substep, relative to the rock, so
# neither can jump through the other.
func _move_bolts() -> void:
	var size: float = config["gun"]["bolt_radius"]
	for bolt: Bolt in bolts.duplicate():
		var from := bolt.at
		bolt.at += bolt.velocity * _dt
		var struck: Rock = null
		var first := INF
		for rock in rocks:
			if not rock.alive:
				continue
			var start := from - rock._before
			var near := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, start, bolt.at - rock.at)
			if near.length() <= rock.radius + size and start.distance_to(near) < first:
				first = start.distance_to(near)
				struck = rock
		if struck != null:
			bolts.erase(bolt)
			_end_bolt(bolt, true)
			_damage(struck, 1, struck.at + (from - struck.at).limit_length(struck.radius), false)
		elif not Rect2(Vector2.ZERO, field).grow(20.0).has_point(bolt.at):
			bolts.erase(bolt)
			_end_bolt(bolt, false)


# One pull of the trigger counts once, however many bolts it sent.
func _end_bolt(bolt: Bolt, hit: bool) -> void:
	var shot: Dictionary = _shots[bolt.shot]
	shot["left"] -= 1
	if hit and not shot["hit"]:
		shot["hit"] = true
		_shots_hit += 1
		if not bolt.is_auto:
			_add_to_combo(bolt.at)
	if shot["left"] > 0:
		return
	_shots.erase(bolt.shot)
	if not shot["hit"] and not shot["spared"] and not bolt.is_auto and combo > 0:
		_tell(&"combo_lost", bolt.at, {"count": combo})
		combo = 0


func _add_to_combo(at: Vector2) -> void:
	combo += 1
	best_combo = maxi(best_combo, combo)
	if combo % int(config["combo"]["every"]) == 0:
		_tell(&"combo", at, {"count": combo, "parts": _gain_parts(int(config["combo"]["parts"]))})


func _damage(rock: Rock, hits: int, at: Vector2, by_blast: bool) -> void:
	rock.hits_left -= hits
	if rock.hits_left > 0:
		_tell(&"hit", at, {"id": rock.id, "kind": rock.kind, "hits_left": rock.hits_left})
		return
	rock.alive = false
	_spare_late_bolts(rock)
	if _is_friendly(rock.kind):
		_tell(&"capsule_lost", rock.at, {"id": rock.id, "blast": by_blast})
		return
	_hostile_destroyed += int(_is_hostile(rock.kind))
	_big_stopped += int(rock.kind == BIG)
	_gold_destroyed += int(rock.kind == GOLD)
	var gain := _gain_parts(int(config["rocks"][String(rock.kind)].get("parts", 0)))
	_tell(&"burst", rock.at, {"id": rock.id, "kind": rock.kind, "radius": rock.radius, "parts": gain, "blast": by_blast})
	# A blast grinds a big rock up; only bolts leave pieces.
	if not by_blast:
		for piece in rock.pieces:
			_add_piece(rock, piece)


func _add_piece(rock: Rock, piece: Dictionary) -> void:
	var small := _new_rock(SMALL, _rng)
	small.is_piece = true
	small.variant = piece["variant"]
	small.spin = piece["spin"]
	small.tracked = piece["tracked"]
	small.at = rock.at + Vector2(signf(piece["offset"]) * rock.radius * 0.5, 0.0)
	small._before = small.at
	small.target = Vector2(clampf(small.at.x + piece["offset"], 40.0, field.x - 40.0), hull_y)
	small.section = section_at(small.target.x)
	small.velocity = small.at.direction_to(small.target) * piece["speed"]
	_hostile_total += 1
	_enter(small)


# At 6 shots a second two or three bolts are on the way when a rock breaks. They
# were aimed well, so they do not end the combo.
func _spare_late_bolts(rock: Rock) -> void:
	for bolt in bolts:
		if _shots.has(bolt.shot) and _is_in_line(rock, bolt.at, bolt.velocity.normalized()):
			_shots[bolt.shot]["spared"] = true
	_broken = rock
	_broken_at = elapsed


func _is_in_line(rock: Rock, from: Vector2, way: Vector2) -> bool:
	var past := rock.at - from
	return past.dot(way) > 0.0 and absf(past.cross(way)) <= rock.radius * 1.6


func _gain_parts(amount: int) -> int:
	var gain := mini(mini(amount, int(config["parts_max"]) - _parts_gained), parts_room - parts)
	gain = maxi(0, gain)
	parts += gain
	_parts_gained += gain
	return gain


func _land_rocks() -> void:
	for rock in rocks:
		if not rock.alive:
			continue
		if rock.section < 0:
			# A drifter leaves on the other side and harms nobody.
			rock.alive = (rock.at.x - rock.target.x) * signf(rock.velocity.x) < 0.0
			continue
		if rock.at.y < hull_y - rock.radius * 0.5:
			continue
		rock.alive = false
		var room_id := room_of(rock.section)
		var def: Dictionary = config["rocks"][String(rock.kind)]
		if _is_friendly(rock.kind):
			var food := clampi(int(def["food"]), 0, food_room - _food_gained)
			_food_gained += food
			_capsule_landed += 1
			_tell(&"landed", rock.at, {"id": rock.id, "section": rock.section, "room_id": room_id, "food": food})
			continue
		var breach: bool = def.get("breach", false)
		var hull := int(def.get("hull", 0))
		if breach:
			_breaches.append(room_id)
		_hull_lost += hull
		_tell(&"leak", rock.at, {"id": rock.id, "kind": rock.kind, "section": rock.section, "room_id": room_id, "breach": breach, "hull": hull})


func _sweep() -> void:
	rocks = rocks.filter(func(rock: Rock) -> bool: return rock.alive)


# --- auto-fire --------------------------------------------------------------------

# Follows only the rocks marked in the plan, and those well: a steady share gets
# through, whatever the wave looks like. Returns whether to pull the trigger.
func _aim_by_itself() -> bool:
	_used_auto = true
	var rule: Dictionary = config["auto"]
	_auto_wait = maxf(0.0, _auto_wait - _dt)
	var target := _pick_target()
	if target == null:
		return false
	if target.id != _auto_target:
		_auto_target = target.id
		_auto_wait = rule["retarget_seconds"]
		_auto_error = Vector2(_rng.randfn(0.0, rule["aim_error"]), _rng.randfn(0.0, rule["aim_error"]))
	var point := lead_point(target) + _auto_error
	aim_at = aim_at.move_toward(point, rule["swing_speed"] * _dt)
	return _auto_wait <= 0.0 and aim_at.distance_to(point) < 6.0 and not _capsule_in_the_way(target)


# The most urgent one that the bolts on the way will not finish.
func _pick_target() -> Rock:
	var best: Rock = null
	var least := INF
	for rock in rocks:
		if not rock.tracked or not rock.alive or not Rect2(Vector2.ZERO, field).has_point(rock.at):
			continue
		var on_the_way := 0
		for bolt in bolts:
			on_the_way += int(bolt.target_id == rock.id)
		if on_the_way >= rock.hits_left:
			continue
		var time := rock.at.distance_to(rock.target) / rock.velocity.length() - (2.0 if rock.kind == BIG else 0.0)
		if time < least:
			least = time
			best = rock
	return best


func _capsule_in_the_way(target: Rock) -> bool:
	for rock in rocks:
		if rock.kind == CAPSULE:
			var point := lead_point(rock)
			var near := Geometry2D.get_closest_point_to_segment(point, gun, gun + direction() * field.length())
			if near.distance_to(point) < rock.radius + 24.0 and gun.distance_to(point) < gun.distance_to(target.at) + 200.0:
				return true
	return false


# --- helpers ------------------------------------------------------------------------

func _is_friendly(kind: StringName) -> bool:
	return config["rocks"][String(kind)].get("friendly", false)


# Whether it falls on the hull and hurts.
func _is_hostile(kind: StringName) -> bool:
	return kind != GOLD and not _is_friendly(kind)


# What a rock counts for in [method rocks_left].
func _weight(rock: Rock) -> int:
	return 1 + rock.pieces.size() if _is_hostile(rock.kind) else 0


# Share of the danger that was stopped; a big rock counts more.
func _judgement() -> String:
	var weight: float = config["judgement_big_weight"]
	var all := _hostile_total + (weight - 1.0) * _big_total
	var stopped := _hostile_destroyed + (weight - 1.0) * _big_stopped
	var share := stopped / all if all > 0.0 else 1.0
	for entry: Dictionary in config["judgements"]:
		if share >= entry["from"]:
			return entry["name"]
	return config["judgements"][-1]["name"]


func _tell(type: StringName, at: Vector2, data: Dictionary) -> void:
	data["type"] = type
	data["at"] = at
	events.append(data)
