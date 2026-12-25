## Priority and task panel (story 003): reorder task kinds, see the task list
## and what every colonist is doing.
##
## The player can only change priorities. There is deliberately no control that
## sends a given colonist to a given task. Colonist status words come from
## [ColonistStatus], the same as in the station view. Everything here reads
## [member board] each frame.
extends Control

## Most task lines shown before the rest are summed up.
const MAX_TASK_LINES := 7
## Colony mode (story 014) has more kinds of work and a build list beside this
## panel, so the rows are lower and the task list is left out: every machine shows
## its own job.
const COLONY_POSITION := Vector2(700, 682)
const COLONY_FONT_SIZE := 16
const COLONY_ROW_HEIGHT := 25.0

## The TaskBoard to show; set by TaskBoard before this node enters the tree.
var board: Node

var _priority_labels: Array[Label] = []

@onready var _priority_rows: VBoxContainer = %PriorityRows
@onready var _task_column: Control = $Columns/TaskColumn
@onready var _task_title: Label = %TaskTitle
@onready var _task_list: Label = %TaskList
@onready var _colonist_list: Label = %ColonistList
@onready var _colonist_column: Control = $Columns/ColonistColumn


func _ready() -> void:
	# The order can be changed in a pause.
	process_mode = Node.PROCESS_MODE_ALWAYS
	Events.game_ended.connect(_hide_after_colony_run)
	_build_rows()


# One row per kind in the priority list; Colony mode has more of them.
func _build_rows() -> void:
	for row in _priority_rows.get_children():
		row.queue_free()
	_priority_labels.clear()
	if board.colony != null:
		position = COLONY_POSITION
		_task_column.visible = false
	for rank in board.priority_order.size():
		var row := HBoxContainer.new()
		var label := Label.new()
		label.custom_minimum_size.x = 180
		row.add_child(label)
		var up := Button.new()
		up.text = "Up"
		# No keyboard focus, or Space would press it again instead of pausing.
		up.focus_mode = Control.FOCUS_NONE
		up.pressed.connect(func() -> void: board.move_kind_up(board.priority_order[rank]))
		row.add_child(up)
		var down := Button.new()
		down.text = "Down"
		down.focus_mode = Control.FOCUS_NONE
		down.pressed.connect(func() -> void: board.move_kind_down(board.priority_order[rank]))
		row.add_child(down)
		if board.colony != null:
			_make_compact(label, [up, down])
		_priority_rows.add_child(row)
		_priority_labels.append(label)


func _make_compact(label: Label, buttons: Array[Button]) -> void:
	_priority_rows.add_theme_constant_override("separation", 3)
	label.add_theme_font_size_override("font_size", COLONY_FONT_SIZE + 2)
	label.custom_minimum_size.y = COLONY_ROW_HEIGHT
	for button in buttons:
		button.add_theme_font_size_override("font_size", COLONY_FONT_SIZE)
		button.custom_minimum_size = Vector2(56, COLONY_ROW_HEIGHT)
		for state: String in UiKit.BUTTON_COLORS:
			button.add_theme_stylebox_override(state, UiKit.style(UiKit.BUTTON_COLORS[state], UiKit.LINE_COLOR, 1, 4, 0.0))


func _hide_after_colony_run(_won: bool, _reason: StringName) -> void:
	if board.colony != null:
		visible = false


func _process(_delta: float) -> void:
	if _priority_labels.size() != board.priority_order.size():
		_build_rows()
	for rank in _priority_labels.size():
		_priority_labels[rank].text = "%d. %s" % [rank + 1, _kind_name(board.priority_order[rank])]
	_task_title.text = tr("Tasks (%d)") % board.tasks.size()
	_task_list.text = _task_lines()
	# The cards of the StationOps panel show the same, when there is one.
	_colonist_column.visible = board.ops == null or board.ops.config.is_empty()
	_colonist_list.text = _colonist_lines()


func _task_lines() -> String:
	var lines: Array[String] = []
	for task: WorkTask in board.tasks:
		if lines.size() == MAX_TASK_LINES:
			lines.append(tr("... +%d more") % (board.tasks.size() - MAX_TASK_LINES))
			break
		var who := tr("waiting")
		if task.is_claimed():
			who = board.colonists.colonists[task.claimed_by].display_name
		lines.append(tr("%s @ %s: %s") % [_kind_name(task.kind), _room_name(task.room_id), who])
	return "\n".join(lines)


func _colonist_lines() -> String:
	var lines: Array[String] = []
	for index in board.colonists.colonists.size():
		var colonist: Colonist = board.colonists.colonists[index]
		lines.append(tr("%s: %s") % [colonist.display_name, ColonistStatus.label(ColonistStatus.of(colonist))])
		var detail := _task_detail(index, colonist)
		if detail != "":
			lines.append("   " + detail)
	return "\n".join(lines)


# Task line under a colonist's status: where it is going or what it is working
# on. Empty for anyone not on a task (a resting colonist shows only the status).
func _task_detail(index: int, colonist: Colonist) -> String:
	var task: WorkTask = board.task_of(index)
	if task == null or colonist.state != Colonist.State.WORKING:
		return ""
	var where := tr("%s (%s)") % [_room_name(task.room_id), _kind_name(task.kind)]
	if colonist.mover.is_moving() or colonist.mover.room_id != task.room_id:
		return tr("to %s") % where
	return "%s %d%%" % [where, 100.0 * task.ratio()]


func _kind_name(kind: StringName) -> String:
	return tr(String(kind).capitalize())


func _room_name(room_id: StringName) -> String:
	return tr(board.map.get_room(room_id)["name"])
