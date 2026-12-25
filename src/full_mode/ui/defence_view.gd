## The meteor fight on screen: the player's gun outside the station.
##
## Created by [FullColony], which asks for it with [signal FullColony.defence_requested]
## and waits until Continue on the result card. Every rule is in [FullMeteorDefence];
## this passes the mouse on, moves the simulation in real time whatever the game
## speed is, and tells the picture ([FullDefenceStage]), the gauges ([FullDefenceHud]), the
## card ([FullDefenceCard]) and the sounds what happened.
## Input: mouse = aim, left button held = fire, right click = blast, F = auto-fire,
## Space or Esc = pause, M = mute; on the card Space, Enter or a click = Continue.
## No other key gets through, so nothing behind this view can change.
class_name FullDefenceView
extends CanvasLayer

## Fixed, so a test can find the view under Colony.
const NODE_NAME := ^"DefenceView"
## Above every panel and overlay, below the result screen and the language button.
const LAYER := 5
const OPENING_SECONDS := 0.55
const CLOSING_SECONDS := 0.3
## The last pieces fly before the card comes.
const AFTERMATH_SECONDS := 0.9
## The world holds its breath when a big rock breaks.
const HIT_STOP_SECONDS := 0.04
## A text on the roof stays this far from the middle of the gun.
const BESIDE_GUN := 270.0
## A longer frame than this slows the fight down instead of skipping a part of it.
const LONGEST_FRAME := 0.1

enum State { CLOSED, FIGHT, AFTERMATH, CARD, CLOSING }

## Stays as the player left it, for every fight and also for the next run.
static var auto_wanted: bool = false

## The Colony node; set by it before this node enters the tree.
var colony: FullColony
var state: State = State.CLOSED

var _defence: FullMeteorDefence
var _root: Control
var _stage: FullDefenceStage
var _hud: FullDefenceHud
var _card: FullDefenceCard
var _sound: FullDefenceSound
var _mouse: Vector2 = FullDefenceStage.AREA * Vector2(0.5, 0.4)
var _clock: float = 0.0
var _stop_left: float = 0.0
var _fights: int = 0
var _told_tough: bool = false
# A click shorter than a frame, or while the last shot still echoes, must fire too:
# the trigger only goes up after the shot of that click.
var _owes_shot: bool = false
var _release_waits: bool = false
var _run_ended: bool = false


func _init() -> void:
	name = String(NODE_NAME)
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.clip_contents = true
	_root.gui_input.connect(_on_mouse)
	add_child(_root)
	_stage = FullDefenceStage.new()
	_root.add_child(_stage)
	_hud = FullDefenceHud.new()
	_hud.colony = colony
	_hud.stage = _stage
	_hud.auto_pressed.connect(_toggle_auto)
	_root.add_child(_hud)
	_card = FullDefenceCard.new()
	_card.colony = colony
	_card.continued.connect(_continue)
	_root.add_child(_card)
	_sound = FullDefenceSound.new()
	add_child(_sound)
	_root.visible = false
	set_process(false)
	colony.defence_requested.connect(_on_requested)
	colony.defence_ended.connect(_on_ended)
	Events.game_ended.connect(func(_won: bool, _reason: StringName) -> void: _run_ended = true)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## The picture, for tests.
func stage() -> FullDefenceStage:
	return _stage


## The words and gauges, for tests.
func hud() -> FullDefenceHud:
	return _hud


## The result card, for tests.
func card() -> FullDefenceCard:
	return _card


func _on_requested(defence: FullMeteorDefence, wave: Dictionary) -> void:
	colony.accept_defence(self)
	_defence = defence
	_defence.auto_fire = auto_wanted
	_fights += 1
	_clock = 0.0
	_stop_left = 0.0
	_mouse = get_viewport().get_mouse_position().clamp(Vector2.ZERO, FullDefenceStage.AREA)
	_stage.begin(defence, _damaged_rooms())
	_hud.with_help = _fights == 1
	_hud.with_tough_help = not _told_tough and int(wave.get("tough", 0)) > 0
	_told_tough = _told_tough or _hud.with_tough_help
	_hud.begin(defence)
	_card.visible = false
	_hud.visible = true
	_root.visible = true
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	state = State.FIGHT
	set_process(true)
	_sound.start(&"incoming")
	_advance(0.0)


func _damaged_rooms() -> Array[StringName]:
	var rooms: Array[StringName] = []
	if colony.crisis_director != null:
		for crisis: FullCrisis in colony.crisis_director.active_crises.values():
			rooms.append(crisis.room_id)
	return rooms


func _process(delta: float) -> void:
	# Real seconds: 4x is for the colony, not for the hands of the player.
	_advance(minf(delta / maxf(Engine.time_scale, 0.01), LONGEST_FRAME))


func _advance(delta: float) -> void:
	var paused := get_tree().paused and state != State.CLOSING
	if paused:
		delta = 0.0
	_clock += delta
	match state:
		State.FIGHT:
			_run_fight(delta)
		State.AFTERMATH:
			if _clock >= AFTERMATH_SECONDS:
				_enter(State.CARD)
				_hud.show_gauges(false)
				_card.defence = _defence
				_card.open(_defence.result())
				_sound.start(&"over")
		State.CARD:
			_card.step(delta)
		State.CLOSING:
			_root.modulate.a = 1.0 - clampf(_clock / CLOSING_SECONDS, 0.0, 1.0)
			if _clock >= CLOSING_SECONDS:
				_close()
				return
	if state == State.FIGHT:
		var share := clampf(_clock / OPENING_SECONDS, 0.0, 1.0)
		_root.modulate.a = clampf(_clock / 0.2, 0.0, 1.0)
		_stage.hidden_share = pow(1.0 - share, 3.0)
	_stage.step(delta)
	var fighting := state in [State.FIGHT, State.AFTERMATH] and not paused
	_hud.crosshair.visible = fighting
	_show_around(not fighting)
	_hud.crosshair.at = _mouse
	if _defence != null:
		_hud.refresh(delta, paused)
	_show_cursor(paused)


func _run_fight(delta: float) -> void:
	_defence.aim(_mouse)
	if _stop_left > 0.0:
		_stop_left -= delta
	else:
		_defence.step(delta)
	for event in _defence.take_events():
		_react(event)
	if _defence.is_over():
		_drop_trigger()
		_enter(State.AFTERMATH)


func _react(event: Dictionary) -> void:
	_stage.react(event)
	_hud.react(event)
	var at: Vector2 = event["at"]
	match event["type"]:
		&"shot":
			_answer_click()
			_sound.start(&"shot")
		&"empty":
			_answer_click()
			_sound.start(&"empty")
		&"hit":
			_sound.start(&"hit")
		&"burst":
			_sound.start(&"burst", {FullMeteorDefence.BIG: 0.75, FullMeteorDefence.GOLD: 1.2}.get(event["kind"], 1.1))
			if event["kind"] == FullMeteorDefence.BIG:
				_stop_left = HIT_STOP_SECONDS
			if event["parts"] > 0:
				_stage.effects.say(at - Vector2(0.0, event["radius"]), FullColonyReport.amount_text(event["parts"], &"parts"), FullDefenceStage.GOLD, 28)
				_sound.start(&"gain")
		&"capsule_lost":
			_sound.start(&"burst")
			_stage.effects.say(at, tr("Supplies lost"), FullUiKit.WARN_COLOR)
		&"blast":
			_sound.start(&"blast")
			# Clear of the pointer, also when the gain of a rock goes under it.
			_stage.effects.say(at + Vector2(0.0, -95.0), tr("-%d parts") % _defence.blast_cost, FullUiKit.DANGER_COLOR, 22)
		&"refused":
			_sound.start(&"empty")
			_hud.note(tr("Blast needs %d parts, you have %d") % [_defence.blast_cost, _defence.parts]
					if event["reason"] == FullMeteorDefence.REFUSED_PARTS else tr("Blast is still charging"))
		&"combo":
			if event["parts"] > 0:
				_stage.effects.say(at, tr("Combo %d: %s") % [event["count"], FullColonyReport.amount_text(event["parts"], &"parts")], FullDefenceStage.GOLD, 30, 1.4)
			_sound.start(&"combo", 1.0 + minf(event["count"], 50.0) * 0.008)
		&"peak":
			_sound.start(&"incoming")
		&"leak":
			_sound.start(&"impact", 1.0 if event["breach"] else 1.5)
			var roof := Vector2(at.x, _defence.hull_y - 40.0)
			if absf(roof.x - _defence.gun.x) < BESIDE_GUN:
				roof.x = _defence.gun.x + BESIDE_GUN * (1.0 if roof.x > _defence.gun.x else -1.0)
			if event["breach"]:
				_stage.effects.say(roof, tr("BREACH"), FullUiKit.DANGER_COLOR, 40, 1.6)
			else:
				_stage.effects.say(roof, tr("-%d hull") % event["hull"], FullUiKit.WARN_COLOR)
		&"landed":
			_sound.start(&"gain")
			_stage.effects.say(at, FullColonyReport.amount_text(event["food"], &"food"), FullDefenceStage.SAFE, 30, 1.5)


# --- input ----------------------------------------------------------------------------

# Presses come through the root, so a button in the picture or the language button
# above it does not fire the gun as well.
func _on_mouse(event: InputEvent) -> void:
	if state != State.FIGHT or not event is InputEventMouseButton or not event.pressed or get_tree().paused:
		return
	_mouse = event.position
	_defence.aim(_mouse)
	if event.button_index == MOUSE_BUTTON_LEFT:
		if _defence.auto_fire:
			_hud.note(tr("Auto-fire is on. Press F to aim yourself."))
		_defence.set_firing(true)
		# A click in the countdown is over long before the gun can fire.
		_owes_shot = _defence.phase == FullMeteorDefence.Phase.FIGHT
		_release_waits = false
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		_defence.blast(_mouse)


func _input(event: InputEvent) -> void:
	if state == State.CLOSING and event is InputEventKey and not _run_ended:
		# The second press of an impatient Space must not pause the station.
		get_viewport().set_input_as_handled()
	if state == State.CLOSED or state == State.CLOSING:
		return
	if event is InputEventMouseMotion:
		_mouse = event.position
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			if _owes_shot:
				_release_waits = true
			else:
				_drop_trigger()
	elif event is InputEventKey:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			_on_key(event.keycode)


func _on_key(key: Key) -> void:
	if key == KEY_M:
		FullUiSound.toggle_mute()
	elif state == State.CARD:
		if key in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
			_continue()
	elif key == KEY_SPACE or key == KEY_ESCAPE:
		_set_paused(not get_tree().paused)
	elif key == KEY_F:
		_toggle_auto()


func _notification(what: int) -> void:
	# The release of the button goes to another window: do not fire for ever. And
	# nobody can defend a station they do not see.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == State.FIGHT:
		_drop_trigger()
		if not Language.is_automated():
			_set_paused(true)


func _set_paused(on: bool) -> void:
	get_tree().paused = on
	if on:
		_drop_trigger()


func _drop_trigger() -> void:
	_owes_shot = false
	_release_waits = false
	_defence.set_firing(false)


func _answer_click() -> void:
	_owes_shot = false
	if _release_waits:
		_drop_trigger()


func _toggle_auto() -> void:
	auto_wanted = not auto_wanted
	_defence.auto_fire = auto_wanted
	_drop_trigger()


# What other panels show over the sky; see UiKit.HIDDEN_IN_FIGHT.
func _show_around(on: bool) -> void:
	for control: Control in get_tree().get_nodes_in_group(FullUiKit.HIDDEN_IN_FIGHT):
		control.visible = on


# The crosshair is the pointer, but not over a button.
func _show_cursor(paused: bool) -> void:
	var over_button := get_viewport().gui_get_hovered_control() is BaseButton
	var aiming := state in [State.FIGHT, State.AFTERMATH] and not paused and not over_button
	var wanted := Input.MOUSE_MODE_HIDDEN if aiming else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != wanted:
		Input.mouse_mode = wanted
	if over_button:
		_hud.crosshair.visible = false


# --- the end -----------------------------------------------------------------------------

func _enter(next: State) -> void:
	state = next
	_clock = 0.0


func _continue() -> void:
	if state == State.CARD:
		colony.settle_defence(_defence.result())


# Also when the run ends in the middle of a fight, or somebody else settles it.
func _on_ended(_result: Dictionary) -> void:
	if state == State.CLOSED:
		return
	_enter(State.CLOSING)
	_show_around(true)
	get_tree().paused = false
	_card.visible = false
	_hud.visible = false
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _close() -> void:
	state = State.CLOSED
	_root.visible = false
	_root.modulate.a = 1.0
	_defence = null
	_hud.defence = null
	_hud.crosshair.defence = null
	_stage.defence = null
	set_process(false)
