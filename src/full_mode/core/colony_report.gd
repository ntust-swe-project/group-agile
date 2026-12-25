## Texts about the state of a [FullColony]: the cause line and the build preview.
##
## Pure reading, no rules. A cause line names the problem first and then why,
## from effect to root: "Food gone in 1.4 days <- Grow bed NO POWER <- Engine is
## down". Arrows are ASCII because the default font has no arrow glyphs.
## [method lines] gives everything worth saying, most urgent first.
class_name FullColonyReport
extends RefCounted

## Tags of [method lines].
const PROBLEM := "PROBLEM"
const GOAL := "GOAL"
const NEXT := "NEXT"
const _WHY := " <- "
const _STOCK_NAMES := {&"signal": "contact"}


# tr() for static functions.
static func _t(text: String) -> String:
	return TranslationServer.translate(text)


## Name of a stock for the player.
static func stock_name(stock: StringName) -> String:
	return _t(_STOCK_NAMES.get(stock, String(stock)))


## What a machine is doing, or its [member FullMachine.reason], for the player. Some
## words also stand for a person or a switch ("WORKING", "OFF"); where another
## language needs its own word for a machine, the catalogue has it in the context
## "machine".
static func state_text(text: String) -> String:
	var own: String = TranslationServer.translate(text, &"machine")
	return own if own != text else _t(text)


## "+2 food", "-3 waste", "+1 part".
static func amount_text(amount: float, stock: StringName) -> String:
	return ("+" if amount > 0.0 else "") + _count(amount, stock)


## What a [param type] would do in [param room_id]: result per cycle, home
## bonus, power afterwards and the downside.
static func preview(colony: FullColony, type: StringName, room_id: StringName) -> String:
	var def := colony.definition(type)
	var home := colony.is_home(type, room_id)
	var lines := PackedStringArray()
	lines.append(_t("%s in %s%s") % [_t(def["name"]), colony.room_name(room_id), _t("  (HOME)") if home else ""])
	lines.append(_result_text(colony, type, home))
	if def.has("home") and not home:
		var bonus := _bonus_text(def)
		if bonus != "":
			lines.append(_t("Better in %s: %s") % [colony.room_name(StringName(def["home"])), bonus])
	lines.append(_power_text(colony, colony.power_in(type, room_id)))
	lines.append(_t("But: %s") % _t(def["bad"]))
	return "\n".join(lines)


## The most urgent line of [method lines].
static func headline(colony: FullColony) -> String:
	return lines(colony, 1)[0]["text"] if not colony.stocks.is_empty() else ""


## Up to [param count] lines as {tag, text}, most urgent first: every problem with
## its causes, then what to do next. Never empty once the colony has begun, and
## never "All systems steady" while a crisis is open or the hull is damaged.
static func lines(colony: FullColony, count: int) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if colony.stocks.is_empty():
		return found
	for problem: Callable in [_contact_lost, _hull, _starving, _breakdown, _crisis, _filth, _food, _power, _contact_low]:
		_add_line(found, PROBLEM, problem.call(colony))
	var wave := colony.next_wave()
	var is_near: bool = not wave.is_empty() and wave["day"] - _today(colony) <= int(colony.config["headline"]["wave_days"])
	if is_near:
		_add_line(found, NEXT, _wave_text(colony, wave))
	_add_line(found, GOAL, goal(colony).get("text", ""))
	if not wave.is_empty() and not is_near:
		_add_line(found, NEXT, _wave_text(colony, wave))
	_add_line(found, PROBLEM, _worn_hull(colony))
	if found.is_empty():
		_add_line(found, NEXT, _t("All systems steady"))
	return found.slice(0, count)


static func _add_line(found: Array[Dictionary], tag: String, text: String) -> void:
	if text != "":
		found.append({"tag": tag, "text": text})


# --- problems, worst first ---------------------------------------------------

static func _contact_lost(colony: FullColony) -> String:
	if colony.contact_lost_for <= 0.0:
		return ""
	var left := maxf(0.0, colony.config["signal"]["lost_seconds"] - colony.contact_lost_for)
	return _t("No contact: Earth gives up in %d s") % ceili(left) + _why_no(colony, &"signal")


static func _hull(colony: FullColony) -> String:
	if colony.station_integrity == null or colony.station_integrity.current >= colony.config["headline"]["hull_below"]:
		return ""
	var text := _t("Hull at %d") % ceili(colony.station_integrity.current)
	if colony.lost_to_rocks:
		return text + _t(_WHY) + _t("small rocks of the debris field")
	var open := _open_crises(colony)
	if open.is_empty():
		return text + (_t(_WHY) + _why_no_patch(colony) if colony.station_integrity.current > 0.0 else "")
	text += _t(_WHY) + (open[0] if open.size() == 1 else _t("%d open crises") % open.size())
	# A power cut feeds everything else that goes wrong, so it belongs in this line.
	var dark := colony.machines.filter(func(machine: FullMachine) -> bool: return machine.reason == "NO POWER").size()
	if dark > 0:
		text += _t(_WHY) + (_t("%d machine without power") if dark == 1 else _t("%d machines without power")) % dark + _why_no_power(colony)
	return text + (_t(_WHY) + _t("filth gets into the wiring") if colony.is_filthy() else "")


# Between "low" and "whole": said only when nothing else needs saying.
static func _worn_hull(colony: FullColony) -> String:
	if colony.station_integrity == null or colony.station_integrity.current >= colony.config["headline"]["worn_below"]:
		return ""
	return _t("Hull at %d") % ceili(colony.station_integrity.current) + _t(_WHY) + _why_no_patch(colony)


static func _why_no_patch(colony: FullColony) -> String:
	if colony.stocks["parts"] < colony.keep_parts + colony.config["patch"]["parts"]:
		return _t("no spare parts to patch it: you save %d for building") % colony.keep_parts
	return _t("the crew is patching it")


# The worst open crisis: what it costs, who comes, and one thing the player can
# do. A breach before a fault, and one that nobody comes for before the others.
static func _crisis(colony: FullColony) -> String:
	if colony.crisis_director == null or colony.task_board == null:
		return ""
	var worst: FullCrisis = null
	var worst_task: FullWorkTask = null
	var worst_rank := 0
	for crisis: FullCrisis in colony.crisis_director.active_crises.values():
		var task: FullWorkTask = null
		for each: FullWorkTask in colony.task_board.tasks:
			if each.crisis_id == crisis.id:
				task = each
		var rank := (0 if crisis.kind == FullCrisisKind.BREACH else 2) + int(task != null and task.is_claimed())
		if worst == null or rank < worst_rank:
			worst = crisis
			worst_task = task
			worst_rank = rank
	if worst == null:
		return ""
	var text := _crisis_text(colony, worst)
	var effect: String = colony.ops.effect_text(worst.room_id) if colony.ops != null else ""
	if effect != "":
		text += _t(": %s") % effect.to_lower()
	var others: int = colony.crisis_director.active_crises.size() - 1
	if others > 0:
		text += _t(", and %d more") % others
	text += _t(_WHY) + _who_comes(colony, worst_task)
	var tip := _order_tip(colony, worst, worst_task)
	return text + (_t(".  TIP: %s") % tip if tip != "" else "")


static func _who_comes(colony: FullColony, task: FullWorkTask) -> String:
	if task == null:
		return _t("being repaired")
	if task.is_claimed():
		var person: FullColonist = colony.colonists.colonists[task.claimed_by]
		var is_there: bool = person.mover.room_id == task.room_id and not person.mover.is_moving()
		return (_t("%s is on it") if is_there else _t("%s is on the way")) % person.display_name
	if colony.ops != null and colony.ops.is_sealed(task.room_id):
		return _t("sealed, nobody goes in")
	if colony.is_arm_job(task):
		return _t("the service arm is on it")
	return _t("everyone is asleep or too tired") if colony.is_crew_too_tired(task) else _t("nobody is free")


# Teaches each order at the moment it helps, until the player has used it once.
static func _order_tip(colony: FullColony, crisis: FullCrisis, task: FullWorkTask) -> String:
	var ops: FullStationOps = colony.ops
	if ops == null:
		return ""
	if not ops.given.has(FullStationOps.FOCUS):
		return _t("click the room, work there is first and faster")
	if not ops.given.has(FullStationOps.SEAL) and crisis.kind == FullCrisisKind.BREACH and ops.can_order(FullStationOps.SEAL) \
			and task != null and task.is_claimed():
		return _t("right click the room to seal it, no hull is lost meanwhile")
	if not ops.given.has(FullStationOps.OVERTIME) and colony.crisis_director.active_crises.size() > 1 \
			and ops.can_order(FullStationOps.OVERTIME):
		return _t("press Q for overtime, everyone works faster")
	return ""


static func _starving(colony: FullColony) -> String:
	var hungry := 0
	for member in colony.crew.members:
		hungry += int(member.hungry)
	if hungry == 0:
		return ""
	return _t("%d of %d crew are hungry") % [hungry, colony.crew.members.size()] + _why_no(colony, &"food")


static func _breakdown(colony: FullColony) -> String:
	for i in colony.crew.members.size():
		if colony.crew.members[i].breakdown_left <= 0.0:
			continue
		var worst := {"text": "bad mood", "amount": 0.0}
		for cause in colony.crew.mood_causes(i, colony):
			if cause["amount"] < worst["amount"]:
				worst = cause
		return _t("%s broke down%s%s") % [colony.colonists.colonists[i].display_name, _t(_WHY), _t(worst["text"]).to_lower()]
	return ""


static func _filth(colony: FullColony) -> String:
	if not colony.is_filthy():
		return ""
	var rule: Dictionary = colony.config["waste"]
	var every: float = rule["foul_fault_every"] if colony.stocks["waste"] > rule["foul_above"] else rule["fault_every"]
	var text := _t("Filthy: an extra fault every %d s%s%d waste") % [int(every), _t(_WHY), int(colony.stocks["waste"])]
	# A recycler that stopped because there are enough parts is a cause here.
	return text + _machine_trouble(colony, func(def: Dictionary) -> bool: return def.get("in", {}).has("waste"),
			"Recycler", true)


static func _food(colony: FullColony) -> String:
	# Rates mean little before a full day of meals and harvests.
	if colony.elapsed() < colony.config["headline"]["quiet_seconds"]:
		return ""
	var left := colony.days_left(&"food")
	if left >= colony.config["headline"]["food_days"]:
		return ""
	var why := _why_no(colony, &"food")
	return _t("Food gone in %.1f days") % left + (why if why != "" else _t(_WHY) + _t("the crew eats more than you grow"))


static func _power(colony: FullColony) -> String:
	if colony.power_demand <= colony.power_supply:
		return ""
	for machine in colony.machines:
		if machine.reason == "NO POWER":
			return _machine_text(colony, machine) + _why_no_power(colony)
	return ""


static func _contact_low(colony: FullColony) -> String:
	if colony.supply_ok():
		return ""
	return _t("Contact %d: no supply drop") % int(colony.stocks["signal"]) + _why_no(colony, &"signal")


# --- goals --------------------------------------------------------------------

## See [method FullColony.current_goal]. Keys of a goal in the data file: `built` =
## one of these machines was finished once, or `count` of them stand; `patched` =
## hull patches done; `machines` = machines standing. `when: power_tight` skips
## the goal while power is no problem.
static func goal(colony: FullColony) -> Dictionary:
	for entry: Dictionary in colony.config["goals"]:
		if _is_met(colony, entry):
			continue
		if entry.get("when", "") == "power_tight" \
				and colony.power_supply - colony.installed_use() > colony.config["headline"]["power_tight"]:
			continue
		for machine in colony.machines:
			if not machine.is_built() and entry.get("built", []).has(String(machine.type)):
				# Paid already: asking for it again would sell the player a second one.
				return {"text": _t("The crew is building the %s: watch it rise") % _t(colony.definition(machine.type)["name"]), "built": []}
		return {"text": _t(entry["text"]), "built": entry.get("built", [])}
	return {}


static func _is_met(colony: FullColony, entry: Dictionary) -> bool:
	if entry.has("patched"):
		return colony.patches_done >= int(entry["patched"])
	if entry.has("machines"):
		return colony.count_built() >= int(entry["machines"])
	if entry.has("count"):
		return colony.count_built(entry["built"]) >= int(entry["count"])
	return colony.has_built(entry["built"])


# An announced wave with what the player can do about it.
static func _wave_text(colony: FullColony, wave: Dictionary) -> String:
	if _is_drill(colony, wave):
		return _t("Rocks tomorrow, and you aim the gun: spare power charges it, parts pay for blasts")
	var text := _t("%s on day %d%s") % [_t(wave["name"]), wave["day"], _t(": %s") % _t(wave["floor"]) if wave["floor"] != "" else ""]
	if wave["type"] == &"debris":
		return text + _t(".  Save some parts for the blasts, and rest the crew just before it")
	for machine in colony.machines:
		if machine.type == &"antenna" and machine.is_built() and machine.mode != FullMachine.Mode.OFF:
			return text + _t(".  Switch the ANTENNA OFF for it, or lose %d contact") % int(colony.config["waves"]["antenna_on_loss"])
	return text + _t(".  The antenna is off, so it is safe")


# True on the day before each of the first two rock waves: then the line says what
# the player can still do for the gun they will aim.
static func _is_drill(colony: FullColony, wave: Dictionary) -> bool:
	if colony.day_cycle == null or wave["day"] != colony.day_cycle.current_day + 1:
		return false
	var with_rocks: Array = colony.config["waves"]["list"].filter(func(entry: Dictionary) -> bool: return entry.has("rocks"))
	return with_rocks.slice(0, 2).any(func(entry: Dictionary) -> bool: return int(entry["day"]) == wave["day"])


static func _today(colony: FullColony) -> int:
	return colony.day_cycle.current_day if colony.day_cycle != null else 1


# --- after the run --------------------------------------------------------------

## What decided the run, for the result screen: where the hull went, what the
## player used and, after a loss, one thing to try next time.
static func lessons(colony: FullColony, won: bool) -> PackedStringArray:
	var told := PackedStringArray()
	if colony.crisis_director != null and not colony.crisis_director.damage_by_room.is_empty():
		var damage: Dictionary = colony.crisis_director.damage_by_room
		var rooms := damage.keys()
		rooms.sort_custom(func(a: StringName, b: StringName) -> bool: return damage[a] > damage[b])
		var worst := PackedStringArray()
		for room_id: StringName in rooms.slice(0, 2):
			worst.append("%s %d" % [colony.room_name(room_id), roundi(damage[room_id])])
		told.append(_t("Most hull lost in: %s") % _t(", ").join(worst))
	if colony.hull_lost_to_rocks > 0:
		told.append(_t("Hull lost to small rocks: %d") % colony.hull_lost_to_rocks)
	if colony.ops != null:
		var given: Dictionary = colony.ops.given
		told.append(_t("Orders: %d priority rooms, %d seals, %d overtime, %d breaks") % [
			given.get(FullStationOps.FOCUS, 0), given.get(FullStationOps.SEAL, 0),
			given.get(FullStationOps.OVERTIME, 0), given.get(FullStationOps.BREAK, 0)])
	if not won:
		told.append(_t("Parts left unused: %d") % int(colony.stocks["parts"]))
		told.append(_t("Next time: ") + _advice(colony))
	return told


# The first thing that was missing, most important first.
static func _advice(colony: FullColony) -> String:
	var given: Dictionary = colony.ops.given if colony.ops != null else {}
	if colony.contact_lost_for > 0.0:
		return _t("keep an ANTENNA running and Uplink high enough in the list")
	if not colony.has_built(["recycler"]):
		return _t("build a RECYCLER first, it turns waste into parts")
	if not colony.has_built(["arm"]):
		return _t("build a SERVICE ARM early, it works while the crew sleep")
	if colony.lost_to_rocks:
		return _t("have spare power and parts when rocks come: they charge the gun and pay for blasts")
	if given.get(FullStationOps.SEAL, 0) < 3:
		return _t("right click a breached room to SEAL it while help is on the way")
	if given.get(FullStationOps.FOCUS, 0) < 3:
		return _t("click a damaged room, work there is first and faster")
	if colony.stocks["parts"] >= 8.0:
		return _t("spend the parts: build more, or save fewer so that they patch the hull")
	if colony.count_built() < 10:
		return _t("fill more slots, every arm frees somebody for repairs")
	if given.get(FullStationOps.OVERTIME, 0) < 3:
		return _t("press Q for OVERTIME when several rooms are damaged at once")
	return _t("rest the crew right before an announced wave")


# --- causes -------------------------------------------------------------------

# Why too little of a stock is made.
static func _why_no(colony: FullColony, stock: StringName) -> String:
	var makes := func(def: Dictionary) -> bool: return def.get("out", {}).has(String(stock)) and def.has("job")
	return _machine_trouble(colony, makes, "Grow bed" if stock == &"food" else "Antenna")


# The first machine picked by `makes` that is stuck, and why; "" when all work.
# A full stock only counts as stuck with `full_counts`.
static func _machine_trouble(colony: FullColony, makes: Callable, missing_name: String, full_counts: bool = false) -> String:
	var found := false
	for machine in colony.machines:
		if not makes.call(colony.definition(machine.type)):
			continue
		found = true
		if machine.reason == "" or (machine.reason == "STOCK FULL" and not full_counts):
			continue
		var text := _t(_WHY) + _machine_text(colony, machine)
		match machine.reason:
			"NO POWER":
				text += _why_no_power(colony)
			"ROOM DOWN":
				text += _t(_WHY) + _t("%s is down") % colony.room_name(machine.room_id)
		return text
	return "" if found else _t(_WHY) + _t("no %s") % _t(missing_name)


static func _why_no_power(colony: FullColony) -> String:
	var core: Dictionary = colony.config["core"]
	if colony.is_room_down(StringName(core["room"])):
		return _t(_WHY) + _t("%s is down") % colony.room_name(StringName(core["room"]))
	if colony.storm_left > 0.0:
		return _t(_WHY) + _t("solar storm")
	return _t(_WHY) + _t("power %d of %d needed") % [int(colony.power_supply), int(colony.power_demand)]


static func _machine_text(colony: FullColony, machine: FullMachine) -> String:
	return "%s %s" % [_t(colony.definition(machine.type)["name"]), state_text(machine.reason)]


static func _open_crises(colony: FullColony) -> PackedStringArray:
	var names := PackedStringArray()
	if colony.crisis_director != null:
		for crisis: FullCrisis in colony.crisis_director.active_crises.values():
			names.append(_crisis_text(colony, crisis))
	return names


static func _crisis_text(colony: FullColony, crisis: FullCrisis) -> String:
	return _t("{crisis} in {room}").format({"crisis": _t(colony.config["jobs"][String(crisis.kind)]["name"]), "room": colony.room_name(crisis.room_id)})


# --- preview parts -----------------------------------------------------------

static func _result_text(colony: FullColony, type: StringName, home: bool) -> String:
	var def := colony.definition(type)
	var out := colony.output_of(type, home)
	if out.is_empty():
		return _t(def["good"])
	var gives := PackedStringArray()
	for stock: String in out:
		gives.append(_count(out[stock], StringName(stock)))
	var takes := PackedStringArray()
	for stock: String in def.get("in", {}):
		takes.append(_count(def["in"][stock], StringName(stock)))
	return (_t("%s -> ") % _t(", ").join(takes) if not takes.is_empty() else "") + _t(", ").join(gives)


static func _bonus_text(def: Dictionary) -> String:
	if def.has("home_power"):
		return _t("+%d power") % int(def["home_power"])
	for stock: String in def.get("home_out", {}):
		return amount_text(def["home_out"][stock], StringName(stock))
	return ""


# Counts what is switched on, not what draws power this second, because machines
# that wait for crew will draw again.
static func _power_text(colony: FullColony, power: float) -> String:
	if power == 0.0:
		return _t("Needs no power")
	var used := colony.installed_use()
	var supply := colony.power_supply
	if power > 0.0:
		return _t("Power %d -> %d, %d used") % [int(supply), int(supply + power), int(used)]
	var after := used - power
	var text := _t("Uses %d power: %d -> %d of %d") % [int(-power), int(used), int(after), int(supply)]
	return text + (_t("  TOO MUCH: the lowest priority goes dark") if after > supply else "")


static func _count(amount: float, stock: StringName) -> String:
	return "%d %s" % [int(amount), _t("part") if stock == &"parts" and absf(amount) == 1.0 else stock_name(stock)]
