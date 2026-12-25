## The picture of one meteor fight, without any words but the names on the hull:
## space, the outside of the three rooms, the gun, rocks, bolts and all effects.
##
## Reads a [FullMeteorDefence] and never changes it. [method step] moves the picture,
## [method react] answers one event of the simulation. What the player must be able
## to tell apart has a shape or a sign of its own, not only a colour: a big rock
## glows, carries its hits as arcs and marks the spot of the roof it will hit; a
## fast one drags a long tail; the capsule has a ring and a word.
class_name FullDefenceStage
extends Node2D

const AREA := Vector2(1920, 1080)
const STAR_COUNT := 260
const GUN_BASE_WIDTH := 236.0
const RECOIL := 15.0
const FLINCH := 9.0
const FLINCH_SECONDS := 0.13
## A rock is drawn a little larger than what the bolts must touch, never smaller.
const ROCK_SCALE := 1.12
const DANGER := Color(1.0, 0.6, 0.2)
const SAFE := Color(0.4, 1.0, 0.6)
const GOLD := Color(1.0, 0.82, 0.32)
const BOLT_COLOR := Color(0.55, 0.95, 1.0)
const LEAK_EVERY := 0.05
# Where the light of a broken rock comes from, by kind.
const _KIND_COLORS := {
	FullMeteorDefence.SMALL: Color(1.0, 0.78, 0.52), FullMeteorDefence.FAST: Color(1.0, 0.7, 0.6),
	FullMeteorDefence.BIG: Color(1.0, 0.55, 0.18), FullMeteorDefence.GOLD: Color(1.0, 0.84, 0.35),
	FullMeteorDefence.CAPSULE: Color(0.5, 1.0, 0.7),
}

## The fight to draw; null draws nothing.
var defence: FullMeteorDefence
var effects: FullDefenceEffects
## How far the hull still has to rise into the picture, 0 to 1.
var hidden_share: float = 0.0
## The rock whose lead mark is shown; see [method nearest_rock].
var marked: FullMeteorDefence.Rock

var _world: Node2D
var _far: Node2D
var _hull: Node2D
var _things: Node2D
var _light: Node2D
var _gun: Node2D
var _stars: Array[Vector4] = []  # x, y, size, brightness
var _pebbles: Array[Vector4] = []  # x, y, size, speed
var _clock: float = 0.0
var _recoil: float = 0.0
var _heat: float = 0.0
var _shots: int = 0
var _leak_wait: float = 0.0
# Seconds since the last rock: bolts still in the air fly on without the simulation.
var _over_for: float = 0.0
# Rock id -> {way, left}.
var _flinches: Dictionary = {}
# Holes in the roof as {at, section}, and scratches as {at}.
var _holes: Array[Dictionary] = []
var _scars: Array[Vector2] = []
# How dark each section is, now and at the end, 0 to 1.
var _dark: Array[float] = [0.0, 0.0, 0.0]
var _dark_goal: Array[float] = [0.0, 0.0, 0.0]
var _dice := RandomNumberGenerator.new()


func _ready() -> void:
	_dice.seed = 8
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for i in STAR_COUNT:
		_stars.append(Vector4(_dice.randf() * AREA.x, _dice.randf() * AREA.y, _dice.randf_range(0.8, 2.2), pow(_dice.randf(), 2.0) * 0.8 + 0.15))
	for i in 26:
		_pebbles.append(Vector4(_dice.randf() * AREA.x, _dice.randf() * AREA.y, _dice.randf_range(2.0, 5.0), _dice.randf_range(4.0, 14.0)))
	_canvas(self, _draw_space)
	_far = _canvas(self, _draw_pebbles)
	_world = Node2D.new()
	add_child(_world)
	_hull = _canvas(_world, _draw_hull)
	_things = _canvas(_world, _draw_rocks)
	effects = FullDefenceEffects.new()
	_world.add_child(effects)
	_gun = _canvas(_world, _draw_gun)
	_light = _canvas(_world, _draw_light)
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_light.material = additive
	_world.add_child(effects.lettering)


func _canvas(parent: Node, painter: Callable) -> Node2D:
	var made := Node2D.new()
	made.draw.connect(painter)
	parent.add_child(made)
	return made


## Starts with a clean hull. [param damaged] has the rooms with a crisis already.
func begin(p_defence: FullMeteorDefence, damaged: Array[StringName]) -> void:
	defence = p_defence
	effects.clear()
	marked = null
	_recoil = 0.0
	_heat = 0.0
	_shots = 0
	_over_for = 0.0
	_flinches.clear()
	_holes.clear()
	_scars.clear()
	for section in FullMeteorDefence.SECTIONS:
		_dark_goal[section] = 0.55 if damaged.has(defence.room_of(section)) else 0.0
		_dark[section] = _dark_goal[section]


## Moves the picture on by [param delta] real seconds.
func step(delta: float) -> void:
	_clock += delta
	_recoil = _recoil * exp(-delta * 16.0)
	_heat = maxf(0.0, _heat - delta * 1.6)
	for id: int in _flinches.keys():
		_flinches[id]["left"] -= delta / FLINCH_SECONDS
		if _flinches[id]["left"] <= 0.0:
			_flinches.erase(id)
	for section in FullMeteorDefence.SECTIONS:
		_dark[section] = move_toward(_dark[section], _dark_goal[section], delta * 2.5)
	if defence != null and defence.is_over():
		_over_for += delta
	_leak_wait -= delta
	if _leak_wait <= 0.0:
		_leak_wait = LEAK_EVERY
		for hole in _holes:
			effects.leak(hole["at"])
		if defence != null:
			for rock in defence.rocks:
				_leave_trail(rock)
	effects.step(delta)
	_world.position = effects.shake_offset()
	for canvas in [_far, _hull, _things, _light, _gun]:
		canvas.queue_redraw()


## The section of the hull with an open hole from this fight, or a crisis before.
func is_dark(section: int) -> bool:
	return _dark_goal[section] > 0.0


## Where [param rock] is on screen between two steps of the simulation.
func place_of(rock: FullMeteorDefence.Rock) -> Vector2:
	return rock.at + rock.velocity * defence.lag


## The rock whose lead point is nearest to [param at], within [param reach]. The
## capsule never counts, nor a rock that lands before a bolt could reach it.
func nearest_rock(at: Vector2, reach: float) -> FullMeteorDefence.Rock:
	var best: FullMeteorDefence.Rock = null
	var least := reach
	for rock in defence.rocks:
		if rock.kind == FullMeteorDefence.CAPSULE or rock.at.y < -rock.radius * 0.5:
			continue
		var lead := defence.lead_point(rock)
		if rock.section >= 0 and lead.y > defence.hull_y - rock.radius * 0.5:
			continue
		var distance := minf(lead.distance_to(at), rock.at.distance_to(at))
		if distance < least:
			least = distance
			best = rock
	return best


# --- what happens ----------------------------------------------------------------

## Shows one event of [method FullMeteorDefence.take_events].
func react(event: Dictionary) -> void:
	var at: Vector2 = event["at"]
	match event["type"]:
		&"shot":
			_shots += 1
			_recoil = RECOIL
			_heat = minf(1.0, _heat + 0.22)
			var way := Vector2.from_angle(event["angle"])
			effects.muzzle(at + (_rail_offset(way, _shots) if event["bolts"] == 1 else Vector2.ZERO), way)
		&"hit":
			_react_hit(event)
		&"burst":
			_react_burst(event)
		&"capsule_lost":
			effects.burst(at, 42.0, Vector2.ZERO, "capsule", _KIND_COLORS[FullMeteorDefence.CAPSULE])
			effects.shake(0.12)
		&"blast":
			effects.blast(at, event["radius"])
			effects.shake(0.3)
		&"leak":
			_react_leak(event)
		&"landed":
			effects.gain(at, SAFE)


func _react_hit(event: Dictionary) -> void:
	var way := defence.gun.direction_to(event["at"])
	_flinches[event["id"]] = {"way": way, "left": 1.0}
	var picture := "rock_gold" if event["kind"] == FullMeteorDefence.GOLD else FullDefenceArt.SMALL[event["id"] % 3]
	effects.chip(event["at"], way, picture, _KIND_COLORS[event["kind"]])
	effects.shake(0.05)


func _react_burst(event: Dictionary) -> void:
	var kind: StringName = event["kind"]
	var picture := FullDefenceArt.SMALL[event["id"] % 3]
	if kind == FullMeteorDefence.BIG:
		picture = FullDefenceArt.BIG[event["id"] % 2]
	elif kind == FullMeteorDefence.GOLD:
		picture = "rock_gold"
	# Away from the gun: the pieces take the push of the bolt with them.
	var drift := defence.gun.direction_to(event["at"]) * (70.0 if kind == FullMeteorDefence.BIG else 130.0)
	effects.burst(event["at"], event["radius"] * ROCK_SCALE, drift, picture, _KIND_COLORS[kind])
	effects.shake(0.34 if kind == FullMeteorDefence.BIG else 0.09)
	if kind == FullMeteorDefence.GOLD:
		effects.gain(event["at"], GOLD)


func _react_leak(event: Dictionary) -> void:
	var at := Vector2(event["at"].x, defence.hull_y)
	var hard: bool = event["breach"]
	effects.impact(at, hard)
	effects.shake(1.0 if hard else 0.32)
	if not hard:
		_scars.append(at)
		return
	_holes.append({"at": at, "section": event["section"]})
	_dark_goal[event["section"]] = 0.72


func _leave_trail(rock: FullMeteorDefence.Rock) -> void:
	var at := place_of(rock)
	if rock.kind == FullMeteorDefence.BIG:
		effects.trail(at - rock.velocity.normalized() * rock.radius * 0.7, rock.radius * 0.55, Color(0.9, 0.42, 0.16, 0.2))
	elif rock.kind == FullMeteorDefence.GOLD:
		effects.trail(at, rock.radius * 0.5, Color(GOLD, 0.13))
	elif rock.kind != FullMeteorDefence.CAPSULE:
		effects.trail(at - rock.velocity.normalized() * rock.radius * 0.6, rock.radius * 0.55, Color(0.62, 0.56, 0.5, 0.14))


# The gun has two rails: single bolts leave them in turn.
func _rail_offset(way: Vector2, shot: int) -> Vector2:
	return way.orthogonal() * (13.0 if shot % 2 == 0 else -13.0)


# --- space ---------------------------------------------------------------------

func _draw_space() -> void:
	var sky := get_child(0) as Node2D
	var top := Color(0.012, 0.016, 0.045)
	var low := Color(0.05, 0.085, 0.16)
	sky.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(AREA.x, 0), AREA, Vector2(0, AREA.y)]), PackedColorArray([top, top, low, low]))
	for cloud: Array in [[Vector2(420, 260), 620.0, Color(0.3, 0.2, 0.55, 0.36)], [Vector2(820, 90), 520.0, Color(0.14, 0.32, 0.58, 0.32)],
			[Vector2(1560, 420), 700.0, Color(0.1, 0.38, 0.5, 0.3)], [Vector2(1240, 720), 560.0, Color(0.42, 0.22, 0.4, 0.26)]]:
		FullDefenceArt.spot(sky, cloud[0], cloud[1], cloud[2])
	for star in _stars:
		sky.draw_circle(Vector2(star.x, star.y), star.z, Color(0.85, 0.92, 1.0, star.w), true, -1.0, true)
	# A far planet, lit from the upper left like everything else in the game.
	var planet := Vector2(1610, 210)
	FullDefenceArt.spot(sky, planet, 190.0, Color(0.3, 0.55, 0.85, 0.22))
	sky.draw_circle(planet, 104.0, Color(0.09, 0.14, 0.24), true, -1.0, true)
	for i in 24:
		sky.draw_circle(planet - Vector2(1.5, 1.2) * i, 103.0 - i * 2.4, Color(0.34, 0.54, 0.78, 0.022), true, -1.0, true)


# Dust of the field far behind: small, dim and slow, so nobody shoots at it.
func _draw_pebbles() -> void:
	for pebble in _pebbles:
		var at := Vector2(fposmod(pebble.x + _clock * pebble.w * 0.4, AREA.x), fposmod(pebble.y + _clock * pebble.w, AREA.y))
		_far.draw_circle(at, pebble.z, Color(0.3, 0.33, 0.42, 0.4), true, -1.0, true)


# --- the hull --------------------------------------------------------------------

func _draw_hull() -> void:
	if defence == null:
		return
	# A little wider than the screen, so the shake shows no edge.
	var margin := 12.0
	var rise := hidden_share * (AREA.y - defence.hull_y + 200.0)
	_hull.draw_set_transform(Vector2(-margin, rise))
	FullDefenceArt.hull(_hull, defence.hull_y, AREA.x + 2.0 * margin)
	_hull.draw_set_transform(Vector2(0.0, rise))
	var width := AREA.x / FullMeteorDefence.SECTIONS
	for section in FullMeteorDefence.SECTIONS:
		if _dark[section] > 0.0:
			var edge := 14.0 if section == 0 or section == FullMeteorDefence.SECTIONS - 1 else 38.0
			_hull.draw_rect(Rect2(width * section + edge, defence.hull_y + 2.0, width - 2.0 * edge, 300.0), Color(0.0, 0.0, 0.015, _dark[section]))
	for scar in _scars:
		FullDefenceArt.spot(_hull, scar + Vector2(0.0, 7.0), 30.0, Color(0.0, 0.0, 0.0, 0.75))
		_hull.draw_line(scar + Vector2(-9.0, 4.0), scar + Vector2(8.0, 11.0), Color(1.0, 0.72, 0.4, 0.5), 2.5, true)
	for hole in _holes:
		_draw_hole(hole["at"])


# A torn opening: bent plates around a hot edge, and the dark behind it.
func _draw_hole(at: Vector2) -> void:
	var middle := at + Vector2(0.0, 5.0)
	FullDefenceArt.spot(_hull, middle, 110.0, Color(0.0, 0.0, 0.0, 0.9))
	for ring: Array in [[Vector2(78.0, 30.0), Color(0.13, 0.16, 0.22)], [Vector2(60.0, 22.0), Color(1.0, 0.5, 0.16)], [Vector2(52.0, 17.0), Color(0.07, 0.02, 0.02)]]:
		var edge := PackedVector2Array()
		for i in 18:
			var reach := (1.0 if i % 2 == 0 else 0.68) * (0.8 + 0.2 * sin(i * 2.3 + at.x))
			edge.append(middle + Vector2.from_angle(i * TAU / 18.0 + 0.1) * ring[0] * reach)
		_hull.draw_colored_polygon(edge, ring[1])


# --- rocks -----------------------------------------------------------------------

func _draw_rocks() -> void:
	if defence == null:
		return
	for rock in defence.rocks:
		if rock.kind == FullMeteorDefence.BIG:
			_draw_target(rock)
	for rock in defence.rocks:
		var at := place_of(rock)
		if rock.kind == FullMeteorDefence.CAPSULE:
			continue
		var tint := Color.WHITE
		if _flinches.has(rock.id):
			var left: float = _flinches[rock.id]["left"]
			at += _flinches[rock.id]["way"] * FLINCH * left
			tint = Color(1.0 + left * 0.9, 1.0 + left * 0.9, 1.0 + left * 0.9)
		FullDefenceArt.rock(_things, _picture_of(rock), at, rock.radius * ROCK_SCALE, rock.angle, tint)
		if rock.kind == FullMeteorDefence.BIG and rock.hits_left < rock.hits:
			_draw_cracks(at, rock)
		if rock.kind == FullMeteorDefence.GOLD:
			_draw_worth(at, rock)
		elif rock.hits > 1:
			_draw_hits(at, rock)
	# Over every rock, or somebody shoots it down without having seen it.
	for rock in defence.rocks:
		if rock.kind == FullMeteorDefence.CAPSULE:
			_draw_capsule(place_of(rock), rock)


func _picture_of(rock: FullMeteorDefence.Rock) -> String:
	if rock.kind == FullMeteorDefence.BIG:
		return FullDefenceArt.BIG[rock.variant % FullDefenceArt.BIG.size()]
	if rock.kind == FullMeteorDefence.GOLD:
		return "rock_gold"
	return FullDefenceArt.SMALL[rock.variant % FullDefenceArt.SMALL.size()]


# One arc for each hit it still takes.
func _draw_hits(at: Vector2, rock: FullMeteorDefence.Rock) -> void:
	var share := TAU / rock.hits
	for i in rock.hits:
		var from := -PI / 2.0 + share * i + 0.12
		_things.draw_arc(at, rock.radius * 1.32, from, from + share - 0.24, 20, Color(DANGER, 0.9 if i < rock.hits_left else 0.18), 3.5, true)


# Gold breaks nothing: it says what it brings, and has dots where a big rock has the
# ring that means danger.
func _draw_worth(at: Vector2, rock: FullMeteorDefence.Rock) -> void:
	var dots := 5 * rock.hits
	for i in dots:
		var lit := i < 5 * rock.hits_left
		_things.draw_circle(at + Vector2.from_angle(-PI / 2.0 + TAU * i / dots) * rock.radius * 1.4, 3.0, Color(GOLD, 0.9 if lit else 0.2), true, -1.0, true)
	var words := FullColonyReport.amount_text(defence.config["rocks"]["gold"]["parts"], &"parts")
	FullUiKit.outlined(_things, at + Vector2(-130.0, rock.radius * 1.4 + 28.0), words, 22, GOLD, HORIZONTAL_ALIGNMENT_CENTER, 260.0)


# It opens up further with every hit.
func _draw_cracks(at: Vector2, rock: FullMeteorDefence.Rock) -> void:
	var broken := rock.hits - rock.hits_left
	for i in broken * 2:
		var way := Vector2.from_angle(rock.angle + i * 2.4 + 0.7)
		var side := way.orthogonal() * rock.radius * 0.16
		var line := PackedVector2Array([at + way * rock.radius * 0.05, at + way * rock.radius * 0.35 + side, at + way * rock.radius * 0.55 - side, at + way * rock.radius * 0.8])
		_things.draw_polyline(line, Color(0.16, 0.05, 0.02, 0.8), 7.0, true)
		_things.draw_polyline(line, Color(1.0, 0.8, 0.42), 2.5, true)


# Where on the roof a big rock will strike, and how soon: the arrows come closer.
func _draw_target(rock: FullMeteorDefence.Rock) -> void:
	var from := place_of(rock)
	var full := rock.target.y + rock.radius
	var left := clampf((rock.target.y - from.y) / full, 0.0, 1.0)
	var at := rock.target + Vector2(0.0, 4.0)
	_things.draw_dashed_line(from + from.direction_to(at) * rock.radius * 1.5, at, Color(DANGER, 0.22), 3.0, 14.0)
	var pulse := 0.8 + 0.2 * sin(_clock * 7.0)
	var color := Color(DANGER, pulse)
	_things.draw_line(at + Vector2(-64.0, 0.0), at + Vector2(64.0, 0.0), color, 6.0, true)
	for side: float in [-1.0, 1.0]:
		var tip := at + Vector2(side * (30.0 + 74.0 * left), -8.0)
		_things.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(side * 24.0, -13.0), tip + Vector2(side * 24.0, 13.0)]), color)
	_things.draw_colored_polygon(PackedVector2Array([at + Vector2(0.0, -10.0), at + Vector2(-17.0, -38.0), at + Vector2(17.0, -38.0)]), color)


func _draw_capsule(at: Vector2, rock: FullMeteorDefence.Rock) -> void:
	var sway := sin(_clock * 1.7) * 0.07
	FullDefenceArt.capsule(_things, at, rock.radius * ROCK_SCALE, sway)
	_things.draw_arc(at, rock.radius * 1.45, 0.0, TAU, 40, Color(SAFE, 0.85), 3.0, true)
	FullUiKit.outlined(_things, at + Vector2(-130.0, rock.radius * 1.45 + 28.0), tr("Supplies"), 22, SAFE, HORIZONTAL_ALIGNMENT_CENTER, 260.0)


# --- the gun and light --------------------------------------------------------------

func _draw_gun() -> void:
	if defence == null:
		return
	var rise := Vector2(0.0, hidden_share * (AREA.y - defence.hull_y + 200.0))
	FullDefenceArt.barrel(_gun, defence.gun + rise, defence.direction().angle(), defence.barrel_length, _recoil)
	_gun.draw_set_transform(rise)
	FullDefenceArt.gun_base(_gun, Vector2(defence.gun.x, defence.hull_y - FullDefenceArt.PLATFORM_HEIGHT + 10.0), GUN_BASE_WIDTH)
	_gun.draw_set_transform(Vector2.ZERO)


func _draw_light() -> void:
	if defence == null:
		return
	for rock in defence.rocks:
		var at := place_of(rock)
		var way := rock.velocity.normalized()
		match rock.kind:
			FullMeteorDefence.BIG:
				FullDefenceArt.spot(_light, at, rock.radius * 2.3, Color(1.0, 0.42, 0.1, 0.42 + 0.06 * sin(_clock * 4.0 + rock.id)))
			FullMeteorDefence.GOLD:
				FullDefenceArt.spot(_light, at, rock.radius * 2.0, Color(GOLD, 0.34))
				_draw_twinkle(at + Vector2.from_angle(rock.angle * 1.3) * rock.radius * 0.6, 13.0 * maxf(0.0, sin(_clock * 3.1 + rock.id)))
			FullMeteorDefence.FAST:
				for i in 3:
					var side := way.orthogonal() * (i - 1.0) * rock.radius * 0.55
					var tail := 190.0 - 55.0 * absf(i - 1.0)
					_draw_streak(at + side - way * rock.radius * 0.4, at + side - way * tail, Color(1.0, 0.62, 0.45, 0.5), 7.0)
			FullMeteorDefence.CAPSULE:
				FullDefenceArt.spot(_light, at, rock.radius * 2.0, Color(SAFE, 0.2))
	for hole in _holes:
		FullDefenceArt.spot(_light, hole["at"] + Vector2(0.0, 4.0), 74.0, Color(1.0, 0.4, 0.1, 0.42 + 0.12 * sin(_clock * 3.0 + hole["at"].x)))
	for bolt in defence.bolts:
		_draw_bolt(bolt)
	if _heat > 0.0:
		FullDefenceArt.spot(_light, defence.gun + defence.direction() * defence.barrel_length, 34.0, Color(BOLT_COLOR, _heat * 0.35))


func _draw_bolt(bolt: FullMeteorDefence.Bolt) -> void:
	var way := bolt.velocity.normalized()
	var at := bolt.at + bolt.velocity * (defence.lag + _over_for)
	var travelled := maxf(0.0, defence.gun.distance_to(at) - defence.barrel_length)
	if defence.bolts_per_shot == 1:
		at += _rail_offset(way, bolt.shot) * (1.0 - clampf(travelled / 260.0, 0.0, 1.0))
	var tail := minf(78.0, travelled + 12.0)
	_draw_streak(at + way * 12.0, at - way * tail, Color(BOLT_COLOR, 0.75), 13.0)
	_draw_streak(at + way * 12.0, at - way * tail * 0.55, Color(1.0, 1.0, 1.0, 0.95), 5.0)
	FullDefenceArt.spot(_light, at, 26.0, Color(BOLT_COLOR, 0.55))


# A line that is wide and bright at [param head] and thins out to nothing.
func _draw_streak(head: Vector2, tail: Vector2, color: Color, width: float) -> void:
	var side := head.direction_to(tail).orthogonal() * width / 2.0
	var none := Color(color, 0.0)
	_light.draw_polygon(PackedVector2Array([head + side, head - side, tail]), PackedColorArray([color, color, none]))


func _draw_twinkle(at: Vector2, size: float) -> void:
	if size < 1.0:
		return
	for way: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
		_light.draw_line(at - way * size, at + way * size, Color(1.0, 0.95, 0.75, 0.9), 2.5, true)
