## Decides which machines get power (issue #52).
##
## Pure logic. There is no separate power menu: the one priority list that
## rules the crew also rules the power, so a job the player ranks low is the
## first to go dark.
class_name FullPowerGrid
extends RefCounted

# Ranks behind every kind the list can hold.
const _RANK_NO_JOB := 500.0
const _RANK_LAST := 1000.0
# An arm comes right after the best machine it serves, before the next kind.
const _ARM_OFFSET := 0.5


## Hands [param supply] to [param consumers] in the order of [param order] (job
## kinds, highest first) and sets [member FullMachine.powered] on each of them.
## Returns the power they ask for together, which can be more than the supply.
## [param defs] is `machines` of colony.json. Generators in the list are left
## alone. A machine that does not fit is skipped, so a smaller one further down
## can still run. Machines with [member FullMachine.wants_power] off get nothing but
## still count as "the machine this arm serves".
static func allocate(consumers: Array[FullMachine], supply: float, order: Array[StringName], defs: Dictionary) -> float:
	var ranked: Array = []
	for machine in consumers:
		if power_of(machine.type, defs) > 0.0:
			continue
		machine.powered = false
		if machine.wants_power and machine.is_built():
			ranked.append([rank(machine, consumers, order, defs), machine.id, machine])
	ranked.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var demand := 0.0
	var used := 0.0
	for entry: Array in ranked:
		var machine: FullMachine = entry[2]
		var need := -power_of(machine.type, defs)
		demand += need
		if used + need <= supply:
			used += need
			machine.powered = true
	return demand


## Place of [param machine] in the power queue; lower is served first.
static func rank(machine: FullMachine, all: Array[FullMachine], order: Array[StringName], defs: Dictionary) -> float:
	var def: Dictionary = defs[String(machine.type)]
	if def.has("job"):
		return _job_rank(def, order)
	if def.has("mood"):
		return _RANK_LAST
	var best := _RANK_NO_JOB
	if def.has("arm_speed"):
		for other in all:
			var other_def: Dictionary = defs[String(other.type)]
			if other.room_id == machine.room_id and other_def.has("job"):
				best = minf(best, _job_rank(other_def, order) + _ARM_OFFSET)
	return best


## Power of a machine of [param type]: above 0 delivers, below 0 uses.
static func power_of(type: StringName, defs: Dictionary) -> float:
	return defs[String(type)].get("power", 0.0)


static func _job_rank(def: Dictionary, order: Array[StringName]) -> float:
	var index := order.find(StringName(def["job"]))
	return float(index) if index >= 0 else float(order.size())
