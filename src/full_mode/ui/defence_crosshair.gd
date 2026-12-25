## The pointer of the meteor fight. It carries what the player needs while the
## eyes are on the rocks: energy on the left arc, the blast on the right one, a
## cross for a bolt that struck, and the spot to aim at for the nearest rock.
class_name FullDefenceCrosshair
extends Control

const RADIUS := 29.0
const ENERGY_WIDTH := 7.0
const BLAST_WIDTH := 3.0
const LEAD_REACH := 230.0
const HIT_SECONDS := 0.16
const KICK_SECONDS := 0.1
const COMBO_FROM := 3
const LINE := Color(0.93, 0.98, 1.0)
const _LEFT := [PI * 0.62, PI * 1.38]
const _RIGHT := [PI * 0.38, -PI * 0.38]

## The fight; null hides everything.
var defence: FullMeteorDefence
var stage: FullDefenceStage
## Where the mouse is.
var at: Vector2

var _hit: float = 0.0
var _kick: float = 0.0
var _pop: float = 0.0
var _refused: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## Moves the marks on by [param delta] real seconds.
func step(delta: float) -> void:
	_hit = maxf(0.0, _hit - delta / HIT_SECONDS)
	_kick = maxf(0.0, _kick - delta / KICK_SECONDS)
	_pop = maxf(0.0, _pop - delta / 0.18)
	_refused = maxf(0.0, _refused - delta / 0.5)
	queue_redraw()


## Shows one event of the simulation.
func react(event: Dictionary) -> void:
	match event["type"]:
		&"shot":
			_kick = 1.0
		&"hit", &"burst":
			_hit = 1.0
			_pop = 1.0
		&"refused":
			_refused = 1.0


func _draw() -> void:
	if defence == null:
		return
	var rock := stage.nearest_rock(at, LEAD_REACH) if not defence.auto_fire else null
	var on_target := false
	if rock != null:
		var lead := defence.lead_point(rock)
		on_target = lead.distance_to(at) <= rock.radius
		_draw_lead(stage.place_of(rock), lead, rock.radius, on_target)
	if defence.auto_fire:
		_draw_auto_aim()
	if defence.blast_problem() == &"" and defence.phase == FullMeteorDefence.Phase.FIGHT and _is_worth_a_blast():
		draw_arc(at, defence.blast_radius, 0.0, TAU, 64, Color(FullDefenceEffects.COOL, 0.3), 2.0, true)
	_draw_pointer(on_target)
	if defence.combo >= COMBO_FROM:
		var grown := 1.0 + 0.35 * _pop
		draw_set_transform(at + Vector2(38.0, 44.0), 0.0, Vector2.ONE * grown)
		FullUiKit.outlined(self, Vector2.ZERO, "x%d" % defence.combo, 26, FullUiKit.TEXT_COLOR if defence.combo < 10 else FullDefenceStage.GOLD)
		draw_set_transform(Vector2.ZERO)


func _draw_pointer(on_target: bool) -> void:
	var dim := 0.4 if defence.auto_fire else 1.0
	var dry := defence.energy < 1.0 and not defence.auto_fire
	var color := Color(FullDefenceStage.DANGER if on_target else LINE, dim)
	if dry:
		color = Color(0.55, 0.58, 0.64, dim)
	draw_circle(at, 6.0, Color(0, 0, 0, 0.5 * dim), true, -1.0, true)
	draw_circle(at, 3.5, color, true, -1.0, true)
	var gap := 12.0 + 7.0 * _kick
	for i in 4:
		var way := Vector2.from_angle(i * PI / 2.0)
		draw_line(at + way * gap, at + way * (gap + 9.0), Color(0, 0, 0, 0.55 * dim), 6.0)
		draw_line(at + way * gap, at + way * (gap + 9.0), color, 3.0)
	var share := defence.energy / defence.energy_max
	var energy_color := FullDefenceEffects.COOL if share > 0.25 else FullUiKit.WARN_COLOR
	# Steady, however often the trigger clicks: nothing here may blink.
	_draw_energy(Color(FullUiKit.DANGER_COLOR, 0.6) if dry else energy_color, dry)
	var ready := 1.0 - defence.blast_left / maxf(defence.config["blast"]["seconds"], 0.01)
	if defence.parts < defence.blast_cost:
		ready = 0.0
	if _refused > 0.0:
		_draw_gauge(1.0, Color(FullUiKit.DANGER_COLOR, _refused))
	else:
		_draw_gauge(ready, FullUiKit.TEXT_COLOR if ready >= 1.0 else FullUiKit.DIM_COLOR.darkened(0.3))
	if _hit > 0.0:
		for i in 4:
			var way := Vector2.from_angle(PI / 4.0 + i * PI / 2.0)
			draw_line(at + way * 13.0, at + way * (22.0 + 5.0 * _hit), Color(1.0, 0.92, 0.75, _hit), 3.5, true)


# One tick for each bolt, from the bottom up. Without a bolt left all of them are
# red: an empty gauge on a dark sky would be easy to miss.
func _draw_energy(color: Color, dry: bool) -> void:
	var ticks := int(defence.energy_max)
	var step := (_LEFT[1] - _LEFT[0]) / ticks
	draw_arc(at, RADIUS, _LEFT[0], _LEFT[1], 24, Color(0, 0, 0, 0.55), ENERGY_WIDTH + 4.0, true)
	for i in ticks:
		var share := 1.0 if dry else clampf(defence.energy - i, 0.0, 1.0)
		if share < 1.0:
			draw_arc(at, RADIUS, _LEFT[0] + step * (i + 0.12), _LEFT[0] + step * (i + 0.88), 4, Color(FullUiKit.DIM_COLOR, 0.22), ENERGY_WIDTH)
		if share > 0.05:
			draw_arc(at, RADIUS, _LEFT[0] + step * (i + 0.12), _LEFT[0] + step * (i + 0.12 + 0.76 * share), 4, color if share >= 1.0 else Color(color, 0.45), ENERGY_WIDTH)


# The blast, thinner than the energy. Fills upwards.
func _draw_gauge(share: float, color: Color) -> void:
	draw_arc(at, RADIUS, _RIGHT[0], _RIGHT[1], 24, Color(0, 0, 0, 0.55), BLAST_WIDTH + 4.0, true)
	if share > 0.02:
		draw_arc(at, RADIUS, _RIGHT[0], lerpf(_RIGHT[0], _RIGHT[1], clampf(share, 0.0, 1.0)), 24, color, BLAST_WIDTH, true)


# A bolt needs time to get there: this is where the rock will be.
func _draw_lead(from: Vector2, lead: Vector2, radius: float, on_target: bool) -> void:
	var color := Color(FullDefenceStage.DANGER if on_target else LINE, 0.9 if on_target else 0.6)
	if from.distance_to(lead) > radius:
		draw_line(from + from.direction_to(lead) * radius, lead - from.direction_to(lead) * 11.0, Color(color, 0.35), 2.0, true)
	draw_arc(lead, 11.0, 0.0, TAU, 20, Color(0, 0, 0, 0.5), 5.0, true)
	draw_arc(lead, 11.0, 0.0, TAU, 20, color, 2.5, true)


func _draw_auto_aim() -> void:
	draw_arc(defence.aim_at, 20.0, 0.0, TAU, 28, Color(FullDefenceEffects.COOL, 0.9), 2.5, true)
	draw_circle(defence.aim_at, 3.0, FullDefenceEffects.COOL)


# Two rocks or a big one it would finish in reach; the circle would only be in the way otherwise.
func _is_worth_a_blast() -> bool:
	var worth := 0
	for rock in defence.rocks:
		if rock.kind != FullMeteorDefence.CAPSULE and rock.at.distance_to(at) <= defence.blast_radius + rock.radius:
			worth += 2 if rock.kind == FullMeteorDefence.BIG and rock.hits_left <= int(defence.config["blast"]["damage"]) else 1
	return worth >= 2
