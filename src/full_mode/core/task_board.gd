## The `TaskBoard` node of Main (story 003, design/game-brief.md MVP 3).
##
## Holds the task list and hands tasks to colonists. The player never picks a
## colonist for a job: they only reorder [member priority_order], and free
## colonists choose for themselves with [FullTaskPicker] (indirect control).
##
## Each [method tick]:
## 1. a colonist who went to rest (fatigue) drops its task back to the list and
##    forgets its work room so it is idle after rest. Crisis progress resets to
##    zero, routine progress ([member FullWorkTask.keep_progress]) stays;
## 2. a colonist standing in its task room, working and not moving, adds [param delta]
##    work seconds (starting the tick after it was first seen there); at
##    [member FullWorkTask.work_seconds] the task is removed, [signal job_finished] is
##    emitted and, for a crisis, [signal Events.task_completed];
## 3. every idle colonist below max fatigue without a task claims one;
## 4. with a colony, a crisis nobody took calls the nearest worker off a
##    lower-ranked routine job. Crisis work is never interrupted;
## 5. with a colony, somebody on salvage leaves it for any waiting job the player
##    ranks higher. Salvage only fills spare time and keeps its progress.
##
## Without [member colony] there is only crisis work and rules 1 to 3.
##
## When a crisis is resolved by someone else (story 005 AutoRepair emits
## [signal Events.task_completed] itself), [signal Events.crisis_resolved]
## removes the task for that crisis and frees its colonist.
##
## Changing [member priority_order] applies from the next pick. Tests set [member auto_tick]
## to false and call [method tick] themselves. [member colonists] is injected by
## Main (main.gd INJECTIONS), so it is not usable inside [method Node._ready].
extends Node

const PRIORITY_PANEL := preload("res://src/full_mode/ui/priority_panel.tscn")

## A task of any kind is done and already off the list. [param machine_id] is -1
## for work without a machine, [param worker] is -1 for a service arm.
signal job_finished(kind: StringName, room_id: StringName, machine_id: int, worker: int)

## The Colonists node; set by Main before the first frame.
var colonists: Node
## The StationOps node (priority room, specialties, speeds); set by Main. Optional.
var ops: Node
## The Colony node (who may take what, work speed); set by Main. Optional.
var colony: Node
## When true the node ticks itself in _process.
var auto_tick: bool = true
## Open tasks, claimed or not.
var tasks: Array[FullWorkTask] = []
## Task kinds, highest priority first.
var priority_order: Array[StringName] = []
## Work seconds a task takes when [method add_task] is not told otherwise.
var task_work_seconds: float
## Room graph, used for distances and room names.
var map: FullStationMap

var _next_id: int = 1
var _ended: bool = false


## Reads the map, work time and default priority from [param data] (station
## data file shape). Called by _ready with the data file unless a test already called it.
func setup(data: Dictionary) -> void:
	map = FullStationMap.new()
	map.setup(data)
	task_work_seconds = data["task_work_seconds"]
	assert(task_work_seconds > 0.0, "task_work_seconds must be greater than 0")
	for kind: String in data["default_priority"]:
		priority_order.append(StringName(kind))
	assert(priority_order.size() == FullCrisisKind.ALL.size(), "default_priority must list every crisis kind once")
	for kind: StringName in FullCrisisKind.ALL:
		assert(priority_order.has(kind), "default_priority is missing " + kind)


func _ready() -> void:
	if map == null:
		setup(FullStationMap.load_data())
	Events.crisis_started.connect(_on_crisis_started)
	Events.crisis_resolved.connect(_on_crisis_resolved)
	Events.game_ended.connect(_on_game_ended)
	set_process(auto_tick)
	var panel := PRIORITY_PANEL.instantiate()
	panel.board = self
	add_child(panel)


func _process(delta: float) -> void:
	tick(delta)


## Adds an unclaimed task and returns its id. [param kind] is any [FullJobKind].
## [param crisis_id] is the crisis it answers, or -1. [param work_seconds] 0
## means [member task_work_seconds]. [param machine_id] is the colony machine it
## belongs to, or -1. Returns -1 and reports with push_error when [param kind] or
## [param room_id] is unknown.
func add_task(kind: StringName, room_id: StringName, crisis_id: int = -1, work_seconds: float = 0.0,
		machine_id: int = -1) -> int:
	if not FullJobKind.ALL.has(kind):
		push_error("add_task: unknown kind %s" % kind)
		return -1
	if not map.has_room(room_id):
		push_error("add_task: unknown room %s" % room_id)
		return -1
	var seconds := work_seconds if work_seconds > 0.0 else task_work_seconds
	var task := FullWorkTask.new(_next_id, kind, room_id, crisis_id, seconds, machine_id)
	_next_id += 1
	tasks.append(task)
	return task.id


## Takes a task off the list without finishing it; its colonist becomes idle.
func cancel_task(task_id: int) -> void:
	var task := find_task(task_id)
	if task == null:
		return
	if task.is_claimed():
		_colonist(task.claimed_by).clear_work()
	tasks.erase(task)


## Adds [param seconds] of work by a service arm. True when that finished it.
func apply_work(task_id: int, seconds: float) -> bool:
	var task := find_task(task_id)
	if task == null or _ended:
		return false
	task.progress += seconds
	if task.progress < task.work_seconds:
		return false
	_finish(task)
	return true


## The open task with that id, or null.
func find_task(task_id: int) -> FullWorkTask:
	for task: FullWorkTask in tasks:
		if task.id == task_id:
			return task
	return null


## Place of [param task] in the queue, priority room included; lowest first.
func rank_of(task: FullWorkTask) -> int:
	return FullTaskPicker.rank_of(task, priority_order, ops.focus_room if ops != null else &"")


## Replaces the whole priority list, highest first.
func set_priority(order: Array[StringName]) -> void:
	priority_order = order.duplicate()


## The task colonist [param colonist_index] holds, or null.
func task_of(colonist_index: int) -> FullWorkTask:
	for task: FullWorkTask in tasks:
		if task.claimed_by == colonist_index:
			return task
	return null


## Raises [param kind] one place in [member priority_order]; no-op at the top.
func move_kind_up(kind: StringName) -> void:
	var index := priority_order.find(kind)
	if index > 0:
		_swap_priority(index, index - 1)


## Lowers [param kind] one place in [member priority_order]; no-op at the bottom.
func move_kind_down(kind: StringName) -> void:
	var index := priority_order.find(kind)
	if index >= 0 and index < priority_order.size() - 1:
		_swap_priority(index, index + 1)


## Advances task work and assignment by [param delta] seconds.
func tick(delta: float) -> void:
	if _ended:
		return
	_release_resting()
	_do_work(delta)
	_assign_idle()
	if colony != null:
		_call_to_crises()
		_leave_salvage()


func _swap_priority(a: int, b: int) -> void:
	var kind := priority_order[a]
	priority_order[a] = priority_order[b]
	priority_order[b] = kind
	if colony != null:
		# The list also hands out the power; show that while paused too.
		colony.refresh()


func _colonist(index: int) -> FullColonist:
	return colonists.colonists[index]


func _release_resting() -> void:
	for task: FullWorkTask in tasks:
		if not task.is_claimed():
			continue
		var colonist := _colonist(task.claimed_by)
		if colonist.state == FullColonist.State.RESTING:
			task.claimed_by = -1
			if not task.keep_progress:
				task.progress = 0.0
			task.in_place = false
			colonist.clear_work()


func _do_work(delta: float) -> void:
	for task: FullWorkTask in tasks.duplicate():
		if not task.is_claimed():
			continue
		var colonist := _colonist(task.claimed_by)
		var in_place: bool = colonist.state == FullColonist.State.WORKING \
				and not colonist.mover.is_moving() \
				and colonist.mover.room_id == task.room_id
		if not in_place:
			task.in_place = false
			continue
		if task.in_place:
			task.progress += delta * _work_speed(task)
		task.in_place = true
		if task.progress >= task.work_seconds:
			_finish(task)


func _work_speed(task: FullWorkTask) -> float:
	var speed := 1.0
	if ops != null:
		speed *= ops.repair_speed(task.claimed_by, task.kind, task.room_id)
	if colony != null:
		speed *= colony.work_scale(task.claimed_by, task.kind)
	return speed


func _finish(task: FullWorkTask) -> void:
	tasks.erase(task)
	if task.is_claimed():
		_colonist(task.claimed_by).clear_work()
	if FullJobKind.is_crisis(task.kind):
		if ops != null and task.is_claimed():
			ops.record_repair(task.claimed_by, task.room_id)
		Events.task_completed.emit(task.id, task.crisis_id)
	job_finished.emit(task.kind, task.room_id, task.machine_id, task.claimed_by)


func _assign_idle() -> void:
	for index in colonists.colonists.size():
		var colonist := _colonist(index)
		if colonist.state != FullColonist.State.IDLE or task_of(index) != null:
			continue
		var task: FullWorkTask = null
		if colonist.fatigue < colonist.fatigue_max:
			task = _pick_for(index, colonist)
		if task != null:
			_claim(task, index)
		elif colony != null and colonist.fatigue >= colony.idle_rest_from():
			# Nothing to do anyway, so sleep now and be fresh for the next crisis.
			colonist.rest_now()


func _claim(task: FullWorkTask, index: int) -> void:
	task.claimed_by = index
	colonists.command_go_to(index, task.room_id)


# The most urgent crisis first, each taking the nearest routine worker.
func _call_to_crises() -> void:
	var waiting := tasks.filter(func(task: FullWorkTask) -> bool:
		return FullJobKind.is_crisis(task.kind) and not task.is_claimed() and not _is_sealed(task.room_id))
	waiting.sort_custom(func(a: FullWorkTask, b: FullWorkTask) -> bool:
		return rank_of(a) < rank_of(b) or (rank_of(a) == rank_of(b) and a.id < b.id))
	for crisis: FullWorkTask in waiting:
		var left: FullWorkTask = null
		var best_hops := 0
		for task: FullWorkTask in tasks:
			if not task.is_claimed() or FullJobKind.is_crisis(task.kind) or rank_of(task) <= rank_of(crisis):
				continue
			var colonist := _colonist(task.claimed_by)
			var hops := FullTaskPicker.distance(map, colonist.mover.room_id, crisis.room_id)
			if colonist.state != FullColonist.State.WORKING or hops < 0:
				continue
			if left == null or hops < best_hops:
				left = task
				best_hops = hops
		if left == null:
			continue
		_switch(left, crisis)


# Without this the list looks broken: the lowest job goes on for 18 seconds while
# a higher one waits next to it.
func _leave_salvage() -> void:
	for task: FullWorkTask in tasks.duplicate():
		if task.kind != FullJobKind.SALVAGE or not task.is_claimed():
			continue
		var colonist := _colonist(task.claimed_by)
		if colonist.state != FullColonist.State.WORKING:
			continue
		var better := _pick_for(task.claimed_by, colonist)
		if better != null and rank_of(better) < rank_of(task):
			_switch(task, better)


# Hands the worker of one job to another.
func _switch(from: FullWorkTask, to: FullWorkTask) -> void:
	var worker := from.claimed_by
	from.claimed_by = -1
	from.in_place = false
	_claim(to, worker)


func _is_sealed(room_id: StringName) -> bool:
	return ops != null and ops.is_sealed(room_id)


func _pick_for(index: int, colonist: FullColonist) -> FullWorkTask:
	var open: Array = tasks
	if colony != null:
		open = tasks.filter(func(task: FullWorkTask) -> bool: return colony.may_claim(index, task))
	if ops == null:
		return FullTaskPicker.pick(open, priority_order, colonist.mover.room_id, map)
	var order := priority_order
	var best_at: StringName = ops.specialty(index)
	if ops.by_specialty and order.has(best_at):
		order = order.duplicate()
		order.erase(best_at)
		order.push_front(best_at)
	return FullTaskPicker.pick(open, order, colonist.mover.room_id, map, ops.focus_room, ops.is_sealed)


func _on_crisis_started(crisis_id: int, kind: StringName, room_id: StringName) -> void:
	if _ended:
		return
	add_task(kind, room_id, crisis_id)


# A crisis can end without this board finishing its task (AutoRepair, story 005).
# Drop the matching task and send its colonist back to idle. Hand-made tasks
# (crisis_id -1) are never matched; a task this board already completed is gone.
func _on_crisis_resolved(crisis_id: int) -> void:
	if crisis_id < 0:
		return
	for task: FullWorkTask in tasks.duplicate():
		if task.crisis_id != crisis_id:
			continue
		if task.is_claimed():
			_colonist(task.claimed_by).clear_work()
		tasks.erase(task)


func _on_game_ended(_won: bool, _reason: StringName) -> void:
	_ended = true
