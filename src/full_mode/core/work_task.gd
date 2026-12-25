## One entry of the task list (story 003). Plain data owned by [TaskBoard].
class_name FullWorkTask
extends RefCounted

## Unique id, assigned by the board.
var id: int
## A [FullJobKind] constant.
var kind: StringName
## Room the work happens in.
var room_id: StringName
## Crisis this task answers, or -1 for a task made by hand (debug button, tests).
var crisis_id: int
## Index of the colonist that claimed the task, or -1 while unclaimed.
var claimed_by: int = -1
## Seconds of work done so far.
var progress: float = 0.0
## True once the claiming colonist has been seen standing in [member room_id].
## Work seconds only count from the board tick after that.
var in_place: bool = false
## Work seconds needed to finish it.
var work_seconds: float
## Whether progress stays when the colonist drops the task. Routine jobs do; a
## half-patched breach does not hold.
var keep_progress: bool
## Machine of the [FullColony] this job belongs to, or -1.
var machine_id: int


## Creates a task; see the member descriptions.
func _init(p_id: int, p_kind: StringName, p_room_id: StringName, p_crisis_id: int = -1,
		p_work_seconds: float = 0.0, p_machine_id: int = -1) -> void:
	id = p_id
	kind = p_kind
	room_id = p_room_id
	crisis_id = p_crisis_id
	work_seconds = p_work_seconds
	machine_id = p_machine_id
	keep_progress = not FullJobKind.is_crisis(p_kind)


## True while a colonist holds the task.
func is_claimed() -> bool:
	return claimed_by >= 0


## How much of the work is done, 0 to 1.
func ratio() -> float:
	return clampf(progress / work_seconds, 0.0, 1.0) if work_seconds > 0.0 else 0.0
