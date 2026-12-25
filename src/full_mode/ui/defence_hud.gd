## Words and gauges of the meteor fight: what is coming, the energy of the gun and
## why it charges as fast as it does, the blast and its price, auto-fire, the names
## on the hull, and one line of help in the first fight.
##
## The gauges sit on the hull in one row, so the sky stays free for the rocks.
## Every text is written again each frame, which also makes a change of language
## work in the middle of a fight.
class_name FullDefenceHud
extends Control

## In the corner, because the rocks come from everywhere along the top.
const TOP_RECT := Rect2(20, 16, 520, 60)
const ENERGY_RECT := Rect2(690, 894, 540, 88)
## Between two names, below everything a player aims at: a click on a rock must fire.
const AUTO_RECT := Rect2(500, 1000, 280, 40)
const BLAST_RECT := Rect2(1400, 894, 400, 88)
const NAME_Y := 1000.0
const NAME_SIZE := Vector2(340, 40)
const HELP_Y := 22.0
## Under the first line, so how to fire and what to fire at can be there together.
const BIG_HELP_Y := 62.0
const ALARM_Y := 112.0
## The first help line goes after this many shots.
const HELP_SHOTS := 7
const NOTE_SECONDS := 2.2
const EMPTY_HELP_SECONDS := 3.5

## The player wants the gun to aim by itself, or not any more.
signal auto_pressed

var defence: FullMeteorDefence
var colony: FullColony
var stage: FullDefenceStage
var crosshair: FullDefenceCrosshair
## Shows the help lines; the view sets it for the first fight of a run.
var with_help: bool = false
## Says that the big rocks take more from now on; set for the first such wave.
var with_tough_help: bool = false

var _top: Panel
var _left_text: Label
var _combo_text: Label
var _energy: Control
var _energy_text: Label
var _auto: Button
var _blast: Control
var _blast_title: Label
var _blast_text: Label
var _names: Array[Label] = []
var _tags: Array[Label] = []
var _title: Label
var _subtitle: Label
var _count: Label
var _help: Label
var _big_help: Label
var _alarm: Label
var _pause: Label
var _empty: float = 0.0
var _shots: int = 0
var _told_empty: bool = false
var _alarm_left: float = 0.0
var _note: String = ""
var _note_left: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_top = _frame(TOP_RECT)
	_left_text = FullUiKit.label_at(_top, Rect2(20, 3, 230, 54), 26)
	_combo_text = FullUiKit.label_at(_top, Rect2(236, 3, 264, 54), 20, FullUiKit.DIM_COLOR, HORIZONTAL_ALIGNMENT_RIGHT)
	_energy = _frame(ENERGY_RECT)
	_energy.draw.connect(_draw_energy)
	_energy_text = FullUiKit.label_at(_energy, Rect2(46, 52, 478, 30), 19)
	# The same signs as in the bar at the top of the station: this comes from there.
	FullUiIcon.add_to(_energy, Rect2(16, 56, 22, 22), &"power")
	_auto = FullUiKit.button("", 18, 2.0)
	_auto.toggle_mode = true
	_auto.position = AUTO_RECT.position
	_auto.size = AUTO_RECT.size
	_auto.tooltip_text = "The gun aims and fires by itself. It stops about half of the big rocks\nand never makes a combo."
	_auto.pressed.connect(func() -> void: auto_pressed.emit())
	add_child(_auto)
	_blast = _frame(BLAST_RECT)
	_blast.draw.connect(_draw_blast)
	_blast_title = FullUiKit.label_at(_blast, Rect2(86, 10, 306, 34), 22)
	_blast_text = FullUiKit.label_at(_blast, Rect2(114, 46, 278, 30), 18, FullUiKit.DIM_COLOR)
	FullUiIcon.add_to(_blast, Rect2(86, 50, 22, 22), &"parts")
	for section in FullMeteorDefence.SECTIONS:
		_add_name(section)
	_title = _big_line(300.0, 64)
	_subtitle = _big_line(384.0, 28)
	_count = _big_line(450.0, 92)
	_help = _big_line(HELP_Y, 26)
	_big_help = _big_line(BIG_HELP_Y, 26)
	_alarm = _big_line(ALARM_Y, 48)
	# Right of the plate in the corner.
	for line: Label in [_help, _big_help]:
		line.position.x = TOP_RECT.end.x + 20.0
		line.size.x = FullDefenceStage.AREA.x - 2.0 * 60.0 - line.position.x
	_pause = _big_line(420.0, 56)
	crosshair = FullDefenceCrosshair.new()
	add_child(crosshair)


## Starts a fight.
func begin(p_defence: FullMeteorDefence) -> void:
	defence = p_defence
	crosshair.defence = defence
	crosshair.stage = stage
	_shots = 0
	_alarm_left = 0.0
	_empty = 0.0
	_note_left = 0.0
	show_gauges(true)


## The auto-fire button, for tests.
func auto_button() -> Button:
	return _auto


## The line of help or the note on screen now, for tests.
func help_text() -> String:
	return _help.text if _help.visible else ""


## What is said about the big rocks now, for tests.
func big_help_text() -> String:
	return _big_help.text if _big_help.visible else ""


## Shows [param text] in place of the help for a moment.
func note(text: String, seconds: float = NOTE_SECONDS) -> void:
	_note = text
	_note_left = seconds


## Shows one event of the simulation.
func react(event: Dictionary) -> void:
	crosshair.react(event)
	match event["type"]:
		&"shot":
			_shots += 1
		&"empty":
			_empty = 1.0
			if not _told_empty:
				_told_empty = true
				note(tr("Out of energy: it only builds up while you do not fire, so aim first, then shoot."), EMPTY_HELP_SECONDS)
		&"peak":
			_alarm_left = FullMeteorDefence.PEAK_WARNING + 1.0
			FullUiKit.write(_alarm, tr("Big rocks x%d!") % event["count"], FullDefenceStage.DANGER)


## Takes the gauges away or brings them back; the names on the hull stay.
func show_gauges(on: bool) -> void:
	for gauge: Control in [_top, _energy, _auto, _blast]:
		gauge.visible = on


## Writes everything again. [param delta] is in real seconds, 0 while paused.
func refresh(delta: float, paused: bool) -> void:
	crosshair.step(delta)
	_empty = maxf(0.0, _empty - delta / 0.45)
	_note_left = maxf(0.0, _note_left - delta)
	_alarm_left = maxf(0.0, _alarm_left - delta)
	_alarm.visible = _alarm_left > 0.0
	_alarm.modulate.a = minf(1.0, _alarm_left * 2.5)
	_energy.queue_redraw()
	_blast.queue_redraw()
	_refresh_top()
	_refresh_energy()
	_refresh_blast()
	_refresh_names()
	_refresh_opening()
	_refresh_help()
	_pause.visible = paused
	FullUiKit.write(_pause, tr("PAUSED: press Space to go on"))
	_auto.set_pressed_no_signal(defence.auto_fire)
	_auto.text = tr("[F] Auto-fire: %s") % (tr("ON") if defence.auto_fire else tr("OFF"))


func _refresh_top() -> void:
	FullUiKit.write(_left_text, tr("Rocks left: %d") % defence.rocks_left())
	if defence.auto_fire:
		FullUiKit.write(_combo_text, tr("No combo with auto-fire"), FullUiKit.DIM_COLOR)
		return
	var every := int(defence.config["combo"]["every"])
	FullUiKit.write(_combo_text, tr("Combo %d, a part at %d") % [defence.combo, (defence.combo / every + 1) * every], FullUiKit.TEXT_COLOR if defence.combo >= FullDefenceCrosshair.COMBO_FROM else FullUiKit.DIM_COLOR)


func _refresh_energy() -> void:
	if defence.energy < 1.0 and not defence.auto_fire and not defence.is_over():
		FullUiKit.write(_energy_text, tr("EMPTY: stop firing to build up energy"), FullUiKit.DANGER_COLOR)
	elif defence.wave.has("practice"):
		FullUiKit.write(_energy_text, tr("Energy +%.1f a second (spare power %d, practice +%.1f)") % [defence.recharge, int(defence.spare_power), defence.wave["practice"]],
				FullUiKit.GOOD_COLOR if defence.energy > defence.energy_max * 0.25 else FullUiKit.TEXT_COLOR)
	elif defence.spare_power < 0.0:
		FullUiKit.write(_energy_text, tr("Energy +%.1f a second: the station is short of power") % defence.recharge, FullUiKit.DANGER_COLOR)
	elif defence.spare_power < 1.0:
		FullUiKit.write(_energy_text, tr("Energy +%.1f a second: no spare power") % defence.recharge, FullUiKit.WARN_COLOR)
	else:
		# Green would say "all is well" over a bar that is nearly empty.
		FullUiKit.write(_energy_text, tr("Energy +%.1f a second (spare power %d)") % [defence.recharge, int(defence.spare_power)],
				FullUiKit.GOOD_COLOR if defence.energy > defence.energy_max * 0.25 else FullUiKit.TEXT_COLOR)


func _refresh_blast() -> void:
	var problem := defence.blast_problem()
	FullUiKit.write(_blast_title, tr("[Right click] Blast"), FullUiKit.DIM_COLOR if problem != &"" else FullUiKit.TEXT_COLOR)
	var words := tr("Costs %d parts, you have %d") % [defence.blast_cost, defence.parts]
	FullUiKit.write(_blast_text, words, FullUiKit.WARN_COLOR if problem == FullMeteorDefence.REFUSED_PARTS else FullUiKit.TEXT_COLOR)


func _refresh_names() -> void:
	for section in FullMeteorDefence.SECTIONS:
		var room_id := defence.room_of(section)
		FullUiKit.write(_names[section], colony.room_name(room_id) if colony != null and room_id != &"" else "")
		var kinds := _troubles(room_id)
		_tags[section].visible = not kinds.is_empty()
		if not kinds.is_empty():
			var kind: StringName = FullCrisisKind.BREACH if kinds.has(FullCrisisKind.BREACH) else kinds[0]
			var count := kinds.count(kind)
			FullUiKit.write(_tags[section], tr(FullCrisisMarkers.LABELS[kind]) + (" x%d" % count if count > 1 else ""),
					FullUiKit.WARN_COLOR if kind == FullCrisisKind.BREACH else FullUiKit.ACCENT_COLOR)
		var line := _names[section].size.x
		_tags[section].position.x = _names[section].position.x + line - _tags[section].size.x - 10.0


# What is wrong in a room: from before the fight, and torn open in it.
func _troubles(room_id: StringName) -> Array[StringName]:
	var kinds: Array[StringName] = []
	if colony != null and colony.crisis_director != null:
		for crisis: FullCrisis in colony.crisis_director.active_crises.values():
			if crisis.room_id == room_id:
				kinds.append(crisis.kind)
	for hit in defence.breaches():
		if hit == room_id:
			kinds.append(FullCrisisKind.BREACH)
	return kinds


func _refresh_opening() -> void:
	var opening := defence.phase == FullMeteorDefence.Phase.COUNTDOWN
	_title.visible = opening
	_subtitle.visible = opening
	_count.visible = opening
	if not opening:
		return
	FullUiKit.write(_title, tr("DEBRIS FIELD INCOMING"), FullDefenceStage.DANGER)
	FullUiKit.write(_subtitle, tr("Defend the %s") % tr(String(defence.wave.get("floor", "")).to_lower()))
	FullUiKit.write(_count, str(maxi(1, ceili(defence.countdown_left))))


func _refresh_help() -> void:
	var text := ""
	var color := FullUiKit.TEXT_COLOR
	if _note_left > 0.0:
		text = _note
		color = FullUiKit.WARN_COLOR
	elif with_help and not defence.auto_fire and defence.phase != FullMeteorDefence.Phase.OVER and _shots < HELP_SHOTS:
		text = tr("Left click, or hold for a short burst. Aim at the small ring in front of a rock.")
	_help.visible = text != ""
	FullUiKit.write(_help, text, color)
	_big_help.visible = (with_help or with_tough_help) and not defence.auto_fire and _big_in_sight()
	FullUiKit.write(_big_help, tr("The glowing rocks are tougher now: four hits, or a blast and one more hit.") if with_tough_help \
			else tr("Glowing rocks tear the hull open: three hits each, or right click for a blast."), FullDefenceStage.DANGER)


# The line about big rocks stays as long as there is one to look at.
func _big_in_sight() -> bool:
	return defence.rocks.any(func(rock: FullMeteorDefence.Rock) -> bool: return rock.kind == FullMeteorDefence.BIG and rock.at.y > 0.0)


# --- drawing and building ------------------------------------------------------------

func _draw_energy() -> void:
	if defence == null:
		return
	var cells := int(defence.energy_max)
	var bar := Rect2(16, 14, 508, 34)
	_energy.draw_rect(bar.grow(3.0), Color(0.01, 0.015, 0.03))
	var width := (bar.size.x + 4.0) / cells
	var low := defence.energy < defence.energy_max * 0.25
	var color := FullUiKit.WARN_COLOR if low else FullDefenceEffects.COOL
	for i in cells:
		var share := clampf(defence.energy - i, 0.0, 1.0)
		var cell := Rect2(bar.position + Vector2(width * i, 0.0), Vector2(width - 4.0, bar.size.y))
		_energy.draw_rect(cell, Color(0.1, 0.15, 0.22))
		if share > 0.0:
			# A cell that is still filling cannot be fired yet, so it stays dim.
			_energy.draw_rect(Rect2(cell.position, Vector2(cell.size.x * share, cell.size.y)), color if share >= 1.0 else Color(color, 0.45))
	if _empty > 0.0:
		_energy.draw_rect(bar.grow(4.0), Color(FullUiKit.DANGER_COLOR, _empty), false, 4.0)


func _draw_blast() -> void:
	if defence == null:
		return
	var middle := Vector2(46, 44)
	var ready := 1.0 - defence.blast_left / maxf(defence.config["blast"]["seconds"], 0.01)
	var can := defence.blast_problem() == &""
	var color := FullDefenceEffects.COOL if can else FullUiKit.DIM_COLOR.darkened(0.35)
	_blast.draw_circle(middle, 30.0, Color(0.01, 0.015, 0.03), true, -1.0, true)
	_blast.draw_arc(middle, 27.0, -PI / 2.0, -PI / 2.0 + TAU * clampf(ready, 0.0, 1.0), 40, color, 6.0, true)
	for i in 8:
		var way := Vector2.from_angle(i * TAU / 8.0)
		_blast.draw_line(middle + way * 7.0, middle + way * 16.0, color, 3.5, true)


func _frame(rect: Rect2) -> Panel:
	var made := Panel.new()
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_theme_stylebox_override("panel", FullUiKit.style(Color(FullUiKit.PANEL_COLOR, 0.88), FullUiKit.LINE_COLOR, 2, 8, 0.0))
	add_child(made)
	made.position = rect.position
	made.size = rect.size
	return made


func _add_name(section: int) -> void:
	var middle := FullDefenceStage.AREA.x / FullMeteorDefence.SECTIONS * (section + 0.5)
	var plate := FullUiKit.label_at(self, Rect2(Vector2(middle - NAME_SIZE.x / 2.0, NAME_Y), NAME_SIZE), 26, FullUiKit.TEXT_COLOR, HORIZONTAL_ALIGNMENT_CENTER)
	plate.add_theme_stylebox_override("normal", FullUiKit.style(Color(0.02, 0.03, 0.05, 0.82), FullUiKit.LINE_COLOR, 1, 6, 4.0))
	_names.append(plate)
	var tag := FullUiKit.label_at(self, Rect2(0, NAME_Y, 120, NAME_SIZE.y), 20, FullUiKit.WARN_COLOR, HORIZONTAL_ALIGNMENT_RIGHT)
	_tags.append(tag)


func _big_line(y: float, font_size: int) -> Label:
	var made := FullUiKit.label_at(self, Rect2(160, y, 1600, font_size * 1.5), font_size, FullUiKit.TEXT_COLOR, HORIZONTAL_ALIGNMENT_CENTER)
	made.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	made.add_theme_constant_override("outline_size", 10)
	return made
