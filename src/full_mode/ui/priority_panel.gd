## Priority list (story 003, extended for issue #52): one order for every kind of
## work, with how much of it is waiting.
##
## The player can only change priorities. There is deliberately no control that
## sends a given colonist to a given task. With a Colony the same list also
## decides which machines get power, and the panel adds the stepper for the parts
## saved for building ([member FullColony.keep_parts]) and the labour bar. Runs while the game is paused, so the order can be
## changed then too. Everything here reads [member board] each frame.
class_name FullPriorityPanel
extends Control

const SIZE := Vector2(320, 356)
const ROWS_TOP := 29.0
const ROW_HEIGHT := 29.0
const PULSE_SECONDS := 0.5
const ROW_COLOR := Color(0.1, 0.135, 0.2)

## The TaskBoard to show; set by TaskBoard before this node enters the tree.
var board: Node

# Holds the rows; thrown away when the length of the list changes.
var _list: Control
var _rows: Array[Dictionary] = []
var _keep: Label
var _keep_down: Button
var _keep_up: Button
var _labour_text: Label
var _labour_bar: FullUiMeter


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	size = SIZE
	var frame := Panel.new()
	frame.add_theme_stylebox_override("panel", FullUiKit.style(FullUiKit.PANEL_COLOR, FullUiKit.LINE_COLOR, 2, 8, 0.0))
	frame.size = SIZE
	add_child(frame)
	var title := FullUiKit.label_at(self, Rect2(14, 5, 292, 22), 16, FullUiKit.DIM_COLOR)
	title.text = "Priorities: top goes first"
	Events.game_ended.connect(func(_won: bool, _reason: StringName) -> void: visible = false)


func _process(delta: float) -> void:
	# The Colony brings a longer list when the run starts.
	if _rows.size() != board.priority_order.size():
		_build_rows()
	for rank in _rows.size():
		_refresh_row(rank, delta)
	var colony: FullColony = board.colony
	if colony == null or colony.config.is_empty():
		return
	if _keep == null:
		_build_colony_rows()
	_refresh_colony_rows(colony)


## Name of a job [param kind] as the player reads it.
static func kind_name(p_board: Node, kind: StringName) -> String:
	if p_board.colony != null:
		var job: Dictionary = p_board.colony.config.get("jobs", {}).get(String(kind), {})
		if job.has("name"):
			return TranslationServer.translate(job["name"])
	return String(kind).capitalize()


## Text of the row at [param rank] (0 = top), for tests.
func row_text(rank: int) -> String:
	return "%s | %s" % [_rows[rank]["name"].text, _rows[rank]["count"].text]


func _build_rows() -> void:
	if _list != null:
		_list.queue_free()
	_list = Control.new()
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_list)
	_rows.clear()
	_keep = null
	for rank: int in board.priority_order.size():
		_rows.append(_build_row(rank))


func _build_row(rank: int) -> Dictionary:
	var at := Vector2(8, ROWS_TOP + rank * ROW_HEIGHT)
	var back := ColorRect.new()
	back.color = ROW_COLOR
	back.position = at
	back.size = Vector2(SIZE.x - 16.0, ROW_HEIGHT - 2.0)
	_list.add_child(back)
	var up := FullUiKit.arrow_button(-1.0, Vector2(32, 26))
	up.position = at + Vector2(236, 1)
	up.tooltip_text = "Do this kind of work earlier"
	up.disabled = rank == 0
	up.pressed.connect(_move.bind(rank, -1))
	_list.add_child(up)
	var down := FullUiKit.arrow_button(1.0, Vector2(32, 26))
	down.position = at + Vector2(270, 1)
	down.tooltip_text = "Do this kind of work later"
	down.disabled = rank == board.priority_order.size() - 1
	down.pressed.connect(_move.bind(rank, 1))
	_list.add_child(down)
	return {
		"back": back,
		"pulse": 0.0,
		"up": up,
		"down": down,
		"name": FullUiKit.label_at(_list, Rect2(at + Vector2(8, 0), Vector2(116, ROW_HEIGHT - 2.0)), 17),
		"count": FullUiKit.label_at(_list, Rect2(at + Vector2(124, 0), Vector2(106, ROW_HEIGHT - 2.0)), 15, FullUiKit.DIM_COLOR, HORIZONTAL_ALIGNMENT_RIGHT),
	}


func _refresh_row(rank: int, delta: float) -> void:
	var row := _rows[rank]
	var kind: StringName = board.priority_order[rank]
	var waiting := 0
	var active := 0
	var by_arm := 0
	var is_tired := true
	for task: FullWorkTask in board.tasks:
		if task.kind != kind:
			continue
		if task.is_claimed():
			active += 1
		elif board.colony != null and board.colony.is_arm_job(task):
			by_arm += 1
		else:
			waiting += 1
			is_tired = is_tired and board.colony != null and board.colony.is_crew_too_tired(task)
	FullUiKit.write(row["name"], "%d. %s" % [rank + 1, kind_name(board, kind)])
	if waiting > 0 and is_tired:
		# Says why the top of the list stands still. Salvage always waits for fresh
		# hands, so there it is no warning.
		FullUiKit.write(row["count"], "crew too tired", FullUiKit.DIM_COLOR if kind == FullJobKind.SALVAGE else FullUiKit.WARN_COLOR)
	elif waiting > 0:
		FullUiKit.write(row["count"], tr("%d waiting") % waiting, FullUiKit.WARN_COLOR)
	elif by_arm > 0:
		FullUiKit.write(row["count"], "arm at work", FullUiKit.GOOD_COLOR)
	elif active > 0:
		FullUiKit.write(row["count"], tr("%d at work") % active, FullUiKit.GOOD_COLOR)
	else:
		FullUiKit.write(row["count"], tr("none"), FullUiKit.DIM_COLOR)
	row["pulse"] = maxf(0.0, row["pulse"] - delta / PULSE_SECONDS)
	row["back"].color = ROW_COLOR.lerp(FullUiKit.ACCENT_COLOR, 0.6 * row["pulse"])


# The row that moved lights up at its new place, so the eye can follow it.
func _move(rank: int, step: int) -> void:
	var kind: StringName = board.priority_order[rank]
	if step < 0:
		board.move_kind_up(kind)
	else:
		board.move_kind_down(kind)
	_rows[board.priority_order.find(kind)]["pulse"] = 1.0


func _build_colony_rows() -> void:
	var top := ROWS_TOP + _rows.size() * ROW_HEIGHT + 2.0
	var caption := FullUiKit.label_at(_list, Rect2(14, top, 160, 28), 17)
	caption.text = "Save for building"
	caption.mouse_filter = Control.MOUSE_FILTER_STOP
	caption.tooltip_text = "Hull patches never use these parts.\nRaise it to save up for a machine. Lower it only when the hull is in danger:\nfewer parts are left for new machines and for sealing breaches."
	var effect := FullUiKit.label_at(_list, Rect2(14, top + 28.0, 292, 18), 14, FullUiKit.DIM_COLOR)
	effect.text = "Parts above this patch the hull"
	_keep_down = FullUiKit.button("-", 20, 0.0)
	_keep_down.position = Vector2(176, top + 1.0)
	_keep_up = FullUiKit.button("+", 20, 0.0)
	_keep_up.position = Vector2(278, top + 1.0)
	for button: Button in [_keep_down, _keep_up]:
		button.custom_minimum_size = Vector2(32, 28)
		button.size = Vector2(32, 28)
		button.tooltip_text = caption.tooltip_text
		_list.add_child(button)
	_keep_down.pressed.connect(_step_keep.bind(-1))
	_keep_up.pressed.connect(_step_keep.bind(1))
	_keep = FullUiKit.label_at(_list, Rect2(210, top, 66, 30), 20, FullUiKit.TEXT_COLOR, HORIZONTAL_ALIGNMENT_CENTER)
	_labour_text = FullUiKit.label_at(_list, Rect2(14, top + 48.0, 296, 22), 15)
	_labour_text.mouse_filter = Control.MOUSE_FILTER_STOP
	_labour_text.tooltip_text = "Work the station asks for each day, against what the crew can do.\nMore than full: some of the list is never reached."
	_labour_bar = FullUiMeter.add_to(_list, Rect2(14, top + 73.0, 292, 9))


func _refresh_colony_rows(colony: FullColony) -> void:
	var rules: Dictionary = colony.config["patch"]
	FullUiKit.write(_keep, str(colony.keep_parts))
	_keep_down.disabled = colony.keep_parts <= 0
	_keep_up.disabled = colony.keep_parts >= int(rules["reserve_max"])
	var labour := colony.labour()
	var share := labour.x / labour.y if labour.y > 0.0 else 1.0
	var verdict := tr("too much") if share > 1.0 else (tr("busy") if share > 0.8 else tr("hands free"))
	var color := FullUiKit.WARN_COLOR if share > 1.0 else FullUiKit.GOOD_COLOR
	FullUiKit.write(_labour_text, tr("Crew work: %d%% of the day, %s") % [roundi(100.0 * share), verdict], color if share > 1.0 else FullUiKit.TEXT_COLOR)
	_labour_bar.ratio = share
	_labour_bar.fill = color


func _step_keep(direction: int) -> void:
	board.colony.set_keep_parts(board.colony.keep_parts + direction * int(board.colony.config["patch"]["reserve_step"]))
