## One entry of the task list (story 003), owned by [TaskBoard].
##
## The fields stay readable for the UI and tests, but only these methods change
## them, so the claim/release/work rules live in one place (HW5 design review #7):
## [method claim], [method release] and [method work].
class_name WorkTask
extends RefCounted

## Unique id, assigned by the board.
var id: int
## A [CrisisKind] constant.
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


## Creates a task; see the member descriptions.
func _init(p_id: int, p_kind: StringName, p_room_id: StringName, p_crisis_id: int = -1) -> void:
	id = p_id
	kind = p_kind
	room_id = p_room_id
	crisis_id = p_crisis_id


## Gives the task to colonist [param colonist_index].
func claim(colonist_index: int) -> void:
	claimed_by = colonist_index


## Hands the task back to the list: unclaimed, no progress, not in place.
## Every release path must use this so no field is left behind.
func release() -> void:
	claimed_by = -1
	progress = 0.0
	in_place = false


## Advances work by [param delta] seconds. [param present] is whether the
## claiming colonist stands in [member room_id], working and not moving.
## Seconds only count from the call after the colonist was first seen there;
## leaving keeps the progress but resets [member in_place].
func work(delta: float, present: bool) -> void:
	if not present:
		in_place = false
		return
	if in_place:
		progress += delta
	in_place = true


## True while a colonist holds the task.
func is_claimed() -> bool:
	return claimed_by >= 0
