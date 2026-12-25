## Decides which machines get power (story 014).
##
## Pure logic. There is no separate power menu: the one priority list that rules
## the crew also rules the power, so a job the player ranks low goes dark first.
class_name PowerGrid
extends RefCounted

# Behind every kind the list can hold.
const _RANK_NO_JOB := 500.0
# An arm comes right after the best machine it serves, before the next kind.
const _ARM_OFFSET := 0.5


## Hands [param supply] to the consumers in [param machines] in the order of
## [param order] (job kinds, highest first) and sets [member Machine.powered] on
## each of them; generators are left alone. Returns the power they ask for
## together, which can be more than the supply. [param defs] is `machines` of the
## data file. A machine that does not fit is skipped, so a smaller one further
## down can still run. Equal ranks: the older machine first.
static func allocate(machines: Array[Machine], supply: float, order: Array[StringName], defs: Dictionary) -> float:
	var queue: Array = []
	for machine in machines:
		if defs[String(machine.type)]["power"] > 0.0:
			continue
		machine.powered = false
		if machine.wants_power:
			queue.append([rank(machine, machines, order, defs), machine.id, machine])
	queue.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var demand := 0.0
	var used := 0.0
	for entry: Array in queue:
		var machine: Machine = entry[2]
		var need: float = -defs[String(machine.type)]["power"]
		demand += need
		if used + need <= supply:
			used += need
			machine.powered = true
	return demand


## Place of [param machine] in the power queue; lower is served first.
static func rank(machine: Machine, all: Array[Machine], order: Array[StringName], defs: Dictionary) -> float:
	var def: Dictionary = defs[String(machine.type)]
	if def.has("job"):
		return _job_rank(def, order)
	var best := _RANK_NO_JOB
	for other in all:
		var other_def: Dictionary = defs[String(other.type)]
		if other.room_id == machine.room_id and other_def.has("job"):
			best = minf(best, _job_rank(other_def, order) + _ARM_OFFSET)
	return best


static func _job_rank(def: Dictionary, order: Array[StringName]) -> float:
	var index := order.find(StringName(def["job"]))
	return float(index) if index >= 0 else float(order.size())
