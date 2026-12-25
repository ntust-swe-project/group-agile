## Chooses which task a free colonist takes (story 003, design/game-brief.md MVP 3).
##
## Pure logic, no scene dependency. Rule, in order:
## 1. only tasks nobody has claimed, in a room the colonist can reach;
## 2. a task in the priority room, when there is one; tasks in a room for which
##    [param is_blocked] is true are skipped. Inside the priority room rule 3
##    still decides, so a breach there beats watering the plants;
## 3. the kind that comes first in the priority order (a kind missing from the
##    order ranks below every listed kind);
## 4. the fewest hops from the colonist's room ([method FullStationMap.find_path]);
## 5. the smaller task id, so ties always resolve the same way.
class_name FullTaskPicker
extends RefCounted

# Lifts every kind of the priority room above every kind elsewhere.
const _FOCUS_BONUS := 1000


## Returns the task [param from_room] should take, or null when no unclaimed,
## reachable task exists. [param priority_order] lists kinds, highest first.
static func pick(tasks: Array, priority_order: Array[StringName], from_room: StringName, map: FullStationMap,
		focus_room: StringName = &"", is_blocked: Callable = Callable()) -> FullWorkTask:
	var best: FullWorkTask = null
	var best_rank := 0
	var best_distance := 0
	for task: FullWorkTask in tasks:
		if task.is_claimed() or (is_blocked.is_valid() and is_blocked.call(task.room_id)):
			continue
		var hops := distance(map, from_room, task.room_id)
		if hops < 0:
			continue
		var rank := rank_of(task, priority_order, focus_room)
		if best == null \
				or rank < best_rank \
				or (rank == best_rank and hops < best_distance) \
				or (rank == best_rank and hops == best_distance and task.id < best.id):
			best = task
			best_rank = rank
			best_distance = hops
	return best


## Place of [param task] in the queue; the lowest is done first.
static func rank_of(task: FullWorkTask, priority_order: Array[StringName], focus_room: StringName = &"") -> int:
	return _rank(priority_order, task.kind) - (_FOCUS_BONUS if task.room_id == focus_room else 0)


## Hops between two rooms; -1 when a room is unknown or there is no route.
static func distance(map: FullStationMap, from: StringName, to: StringName) -> int:
	if not map.has_room(from) or not map.has_room(to):
		return -1
	if from == to:
		return 0
	var path := map.find_path(from, to)
	return path.size() if not path.is_empty() else -1


static func _rank(priority_order: Array[StringName], kind: StringName) -> int:
	var index := priority_order.find(kind)
	return index if index >= 0 else priority_order.size()
