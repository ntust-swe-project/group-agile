## The `TaskBoard` node of Main (story 003, design/game-brief.md MVP 3).
##
## Holds the task list and hands tasks to colonists. The player never picks a
## colonist for a job: they only reorder [member priority_order], and free
## colonists choose for themselves with [TaskPicker] (indirect control).
##
## Each [method tick]:
## 1. a colonist who went to rest (fatigue) drops its task back to the list,
##    progress reset to zero, and forgets its work room so it is idle after rest;
##    so does one still on the way to a room that was sealed (story 011);
## 2. a colonist standing in its task room, working and not moving, adds [param delta]
##    work seconds (starting the tick after it was first seen there); at
##    [member task_work_seconds] the task is removed and
##    [signal Events.task_completed] is emitted;
## 3. every idle colonist below max fatigue without a task claims one. When two
##    want the same task the nearer one gets it. With "work by specialty" on,
##    specialists claim their own kind of task first;
## 4. whoever is still without a task waits in the priority room (story 011).
##
## With a [member colony] (story 014) there is routine work as well: machines to
## build, harvest and empty. Then also:
## - a crisis nobody took calls the nearest worker off a lower-ranked routine job,
##   which keeps its progress;
## - tired colonists leave routine work alone, and go to bed when nothing else is
##   left to do, so strength remains for a crisis;
## - whoever repairs the dorm finishes before going to sleep. Otherwise a crew that
##   tires out there can neither rest nor repair, and the run is lost on the spot.
##
## When a crisis is resolved by someone else (story 005 AutoRepair emits
## [signal Events.task_completed] itself), [signal Events.crisis_resolved]
## removes the task for that crisis and frees its colonist.
##
## Changing [member priority_order] applies from the next pick. Crisis work already
## claimed is never taken away from its colonist. Tests set [member auto_tick]
## to false and call [method tick] themselves. [member colonists] is injected by
## Main (main.gd INJECTIONS), so it is not usable inside [method Node._ready].
extends Node

const PRIORITY_PANEL := preload("res://src/ui/priority_panel.tscn")

## [param task] is done and already off the list. Its `claimed_by` is -1 when a
## service arm did it.
signal job_finished(task: WorkTask)

## The Colonists node; set by Main before the first frame.
var colonists: Node
## The StationOps node (priority room, specialties, speeds); set by Main. Optional.
var ops: Node
## The Colony node (who may take what, work speed); set by Main. Optional.
var colony: Node
## When true the node ticks itself in _process.
var auto_tick: bool = true
## Open tasks, claimed or not.
var tasks: Array[WorkTask] = []
## Task kinds, highest priority first.
var priority_order: Array[StringName] = []
## Work seconds a task takes when [method add_task] is not told otherwise.
var task_work_seconds: float
## Room graph, used for distances and room names.
var map: StationMap

var _next_id: int = 1
var _ended: bool = false


## Reads the map, work time and default priority from [param data] (station
## data file shape). Called by _ready with the data file unless a test already called it.
func setup(data: Dictionary) -> void:
	map = StationMap.new()
	map.setup(data)
	task_work_seconds = data["task_work_seconds"]
	assert(task_work_seconds > 0.0, "task_work_seconds must be greater than 0")
	for kind: String in data["default_priority"]:
		priority_order.append(StringName(kind))
	assert(priority_order.size() == CrisisKind.ALL.size(), "default_priority must list every crisis kind once")
	for kind: StringName in CrisisKind.ALL:
		assert(priority_order.has(kind), "default_priority is missing " + kind)


func _ready() -> void:
	if map == null:
		setup(StationMap.load_data())
	Events.crisis_started.connect(_on_crisis_started)
	Events.crisis_resolved.connect(_on_crisis_resolved)
	Events.game_ended.connect(_on_game_ended)
	set_process(auto_tick)
	var panel := PRIORITY_PANEL.instantiate()
	panel.board = self
	add_child(panel)


func _process(delta: float) -> void:
	tick(delta)


## Adds an unclaimed task and returns its id. [param crisis_id] is the crisis it
## answers, or -1. [param work_seconds] 0 means [member task_work_seconds].
## [param machine_id] is the colony machine it belongs to, or -1. Returns -1 and
## reports with push_error when [param kind] or [param room_id] is unknown.
func add_task(kind: StringName, room_id: StringName, crisis_id: int = -1, work_seconds: float = 0.0,
		machine_id: int = -1) -> int:
	if not JobKind.ALL.has(kind):
		push_error("add_task: unknown kind %s" % kind)
		return -1
	if not map.has_room(room_id):
		push_error("add_task: unknown room %s" % room_id)
		return -1
	var seconds := work_seconds if work_seconds > 0.0 else task_work_seconds
	var task := WorkTask.new(_next_id, kind, room_id, crisis_id, seconds, machine_id)
	_next_id += 1
	tasks.append(task)
	return task.id


## The open task with that id, or null.
func find_task(task_id: int) -> WorkTask:
	for task: WorkTask in tasks:
		if task.id == task_id:
			return task
	return null


## Takes a task off the list without finishing it; its colonist becomes idle.
func cancel_task(task_id: int) -> void:
	var task := find_task(task_id)
	if task == null:
		return
	if task.is_claimed():
		_colonist(task.claimed_by).clear_work()
	tasks.erase(task)


## Adds [param seconds] of work by a service arm to a task nobody holds.
func apply_work(task_id: int, seconds: float) -> void:
	var task := find_task(task_id)
	if task == null or task.is_claimed() or _ended:
		return
	task.progress += seconds
	if task.progress >= task.work_seconds:
		_finish(task)


## Place of [param task] in the queue, priority room included; lowest first.
func rank_of(task: WorkTask) -> int:
	return TaskPicker.rank_of(task, priority_order, ops.focus_room if ops != null else &"")


## The task colonist [param colonist_index] holds, or null.
func task_of(colonist_index: int) -> WorkTask:
	for task: WorkTask in tasks:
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
	_release_claims()
	_do_work(delta)
	_assign_idle()
	if colony != null:
		_call_to_crises()


func _swap_priority(a: int, b: int) -> void:
	var kind := priority_order[a]
	priority_order[a] = priority_order[b]
	priority_order[b] = kind
	if colony != null:
		# The list hands out the power too; show that while paused as well.
		colony.refresh()


func _colonist(index: int) -> Colonist:
	return colonists.colonists[index]


# A seal keeps new workers out; whoever stands in the room already may work there.
func _is_shut_out(colonist: Colonist, room_id: StringName) -> bool:
	var is_inside: bool = colonist.mover.room_id == room_id and not colonist.mover.is_moving()
	return ops.is_sealed(room_id) and not is_inside


func _release_claims() -> void:
	for task: WorkTask in tasks:
		if not task.is_claimed():
			continue
		var colonist := _colonist(task.claimed_by)
		var is_shut_out: bool = ops != null and _is_shut_out(colonist, task.room_id)
		if colonist.state == Colonist.State.RESTING or is_shut_out:
			task.claimed_by = -1
			# A half-patched breach does not hold; a half-built machine stays.
			if JobKind.is_crisis(task.kind):
				task.progress = 0.0
			task.in_place = false
			colonist.clear_work()
			if is_shut_out:
				colonist.mover.give_up(task.room_id)


func _do_work(delta: float) -> void:
	for task: WorkTask in tasks.duplicate():
		if not task.is_claimed():
			continue
		var colonist := _colonist(task.claimed_by)
		var in_place: bool = colonist.state == Colonist.State.WORKING \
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


func _work_speed(task: WorkTask) -> float:
	var speed: float = ops.repair_speed(task.claimed_by, task.kind) if ops != null else 1.0
	return speed * colony.work_scale(task.claimed_by) if colony != null else speed


func _finish(task: WorkTask) -> void:
	tasks.erase(task)
	if task.is_claimed():
		var colonist := _colonist(task.claimed_by)
		colonist.clear_work()
		if colonist.fatigue >= colonist.fatigue_max:
			var next := _open_dorm_repair() if colonist.mover.room_id == map.dorm_id else null
			if next != null:
				# Nobody can sleep in a broken dorm, so finish that first.
				_claim(next, task.claimed_by)
			else:
				colonist.rest_now(colonist.rest_threshold)
	if ops != null and JobKind.is_crisis(task.kind):
		ops.record_repair(task.claimed_by)
	Events.task_completed.emit(task.id, task.crisis_id)
	job_finished.emit(task)


# The most urgent crisis of the dorm that nobody repairs, or null. Colony mode only.
func _open_dorm_repair() -> WorkTask:
	var best: WorkTask = null
	for task: WorkTask in tasks:
		if colony == null or task.room_id != map.dorm_id or task.is_claimed() or not JobKind.is_crisis(task.kind):
			continue
		if best == null or rank_of(task) < rank_of(best):
			best = task
	return best


func _assign_idle() -> void:
	var free: Array[int] = []
	for index in colonists.colonists.size():
		var colonist := _colonist(index)
		if colonist.state == Colonist.State.IDLE and colonist.fatigue < colonist.fatigue_max and task_of(index) == null:
			free.append(index)
	if ops != null and ops.by_specialty:
		_claim_tasks(free, true)
	_claim_tasks(free, false)
	if colony != null:
		_rest_when_idle(free)
	if ops != null and ops.focus_room != &"":
		_wait_in_priority_room(free)


# Every colonist in [param free] picks a task; removes the ones who got one.
# [param own_kind_only]: only picks of the colonist's own specialty count.
func _claim_tasks(free: Array[int], own_kind_only: bool) -> void:
	while not free.is_empty():
		var winner := -1
		var won: WorkTask = null
		var best_hops := 0
		for index in free:
			var colonist := _colonist(index)
			var task := _pick_for(index, colonist)
			if task == null or (own_kind_only and task.kind != ops.specialty(index)):
				continue
			var hops := TaskPicker.distance_between(map, colonist.mover.room_id, task.room_id)
			if won == null or hops < best_hops:
				winner = index
				won = task
				best_hops = hops
		if won == null:
			return
		free.erase(winner)
		_claim(won, winner)


func _claim(task: WorkTask, index: int) -> void:
	task.claimed_by = index
	_colonist(index).holds_on = colony != null and JobKind.is_crisis(task.kind) and task.room_id == map.dorm_id
	colonists.command_go_to(index, task.room_id)


# Nothing to do anyway, so sleep now and be fresh for the next crisis. Removes
# whoever went to bed from [param free].
func _rest_when_idle(free: Array[int]) -> void:
	if colonists.dorm_has_unresolved_crisis():
		return
	for index: int in free.duplicate():
		var colonist := _colonist(index)
		if colonist.fatigue >= colony.idle_rest_from():
			colonist.rest_now(colonist.rest_threshold)
			free.erase(index)


# The most urgent crisis first, each taking the nearest routine worker.
func _call_to_crises() -> void:
	var waiting := tasks.filter(func(task: WorkTask) -> bool:
		return JobKind.is_crisis(task.kind) and not task.is_claimed())
	waiting.sort_custom(func(a: WorkTask, b: WorkTask) -> bool:
		return rank_of(a) < rank_of(b) or (rank_of(a) == rank_of(b) and a.id < b.id))
	for crisis: WorkTask in waiting:
		var left: WorkTask = null
		var best_hops := 0
		for task: WorkTask in tasks:
			if not task.is_claimed() or JobKind.is_crisis(task.kind) or rank_of(task) <= rank_of(crisis) \
					or not colony.may_claim(task.claimed_by, crisis) \
					or (ops != null and _is_shut_out(_colonist(task.claimed_by), crisis.room_id)):
				continue
			var hops := TaskPicker.distance_between(map, _colonist(task.claimed_by).mover.room_id, crisis.room_id)
			if left == null or hops < best_hops:
				left = task
				best_hops = hops
		if left == null:
			continue
		var worker := left.claimed_by
		left.claimed_by = -1
		left.in_place = false
		_claim(crisis, worker)


# Nothing to do: be near the room the player cares about. Not in a sealed one.
func _wait_in_priority_room(free: Array[int]) -> void:
	for index in free:
		if ops.is_sealed(ops.focus_room):
			_colonist(index).mover.give_up(ops.focus_room)
		else:
			_colonist(index).mover.start_move(ops.focus_room)


func _pick_for(index: int, colonist: Colonist) -> WorkTask:
	var open: Array = tasks
	if colony != null:
		open = tasks.filter(func(task: WorkTask) -> bool: return colony.may_claim(index, task))
	if ops == null:
		return TaskPicker.pick(open, priority_order, colonist.mover.room_id, map)
	var order := priority_order
	var best_at: StringName = ops.specialty(index)
	if ops.by_specialty and order.has(best_at):
		order = order.duplicate()
		order.erase(best_at)
		order.push_front(best_at)
	var is_blocked := func(room_id: StringName) -> bool: return _is_shut_out(colonist, room_id)
	return TaskPicker.pick(open, order, colonist.mover.room_id, map, ops.focus_room, is_blocked)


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
	for task: WorkTask in tasks.duplicate():
		if task.crisis_id != crisis_id:
			continue
		if task.is_claimed():
			_colonist(task.claimed_by).clear_work()
		tasks.erase(task)


func _on_game_ended(_won: bool, _reason: StringName) -> void:
	_ended = true
