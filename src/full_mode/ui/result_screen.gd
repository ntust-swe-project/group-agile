## End-of-run screen (story 006): result, survived days, integrity, colonists.
##
## Display only. Hidden until [signal Events.game_ended] arrives. The numbers are
## read from [member day_cycle], [member station_integrity] and
## [member colonists], which Main injects (main.gd INJECTIONS); they are not
## usable inside [method Node._ready]. Any of them may be null, and the field
## then shows [constant MISSING] instead of failing. The text is built by the
## pure static [method summary_lines], so it can be tested without a scene.
## [codeblock]
## const RESULT_SCREEN := preload("res://src/full_mode/ui/result_screen.gd")
## var lines := RESULT_SCREEN.summary_lines(false, &"integrity_depleted", cycle, integrity, colonists)
## # ["STATION LOST", "Reason: Integrity depleted", "Days survived: 3 / 30", ...]
## [/codeblock]
extends CanvasLayer

## Shown for a field whose source is missing.
const MISSING := "—"
## First line of the summary for a win.
const TITLE_WON := "VICTORY"
## First line of the summary for a loss.
const TITLE_LOST := "STATION LOST"

## Loss reason (as in DayCycle.REASON_*) -> text shown to the player.
const REASON_TEXT := {
	FullDayCycle.REASON_INTEGRITY: "Integrity depleted",
	FullDayCycle.REASON_COLONISTS: "All colonists collapsed",
	FullDayCycle.REASON_CONTACT: "Contact with Earth lost for too long",
}

## The DayCycle node; set by Main before the first frame.
var day_cycle: Node
## The StationIntegrity node; set by Main before the first frame.
var station_integrity: Node
## The Colonists node; set by Main before the first frame.
var colonists: Node
## The StationOps node (grade and repairs); set by Main. Optional.
var ops: Node
## The Colony node (score and cause of a loss); set by Main. Optional.
var colony: Node

# How the run ended, to write the text again in another language.
var _won: bool = false
var _reason: StringName = &""

@onready var _title: Label = %TitleLabel
@onready var _body: Label = %BodyLabel
@onready var _play_again: Button = %PlayAgainButton
@onready var _to_menu: Button = %ToMenuButton


func _ready() -> void:
	visible = false
	# Nothing may ever stop this screen from starting the next run.
	process_mode = Node.PROCESS_MODE_ALWAYS
	Events.game_ended.connect(_on_game_ended)
	_play_again.pressed.connect(restart)
	_to_menu.pressed.connect(func() -> void: SceneFlow.to_menu(get_tree()))


## Lines of the result screen. Index 0 is the title ("VICTORY" or
## "STATION LOST"); a loss follows with its reason, then days survived,
## integrity and the colonists. A node that is null shows [constant MISSING].
## Days survived: the whole run when [param won], else the day in progress
## did not count. Example: [code]summary_lines(true, &"survived", cycle, null, null)[/code]
static func summary_lines(won: bool, reason: StringName, p_day_cycle: Node,
		p_integrity: Node, p_colonists: Node) -> PackedStringArray:
	var lines := PackedStringArray()
	lines.append(TITLE_WON if won else TITLE_LOST)
	if not won:
		var reason_text: String = REASON_TEXT.get(reason, String(reason))
		lines.append(_t("Reason: ") + _t(reason_text))
	lines.append(_t("Days survived: ") + _days_text(won, p_day_cycle))
	lines.append(_t("Integrity: ") + _integrity_text(p_integrity))
	lines.append_array(_colonist_lines(p_colonists))
	return lines


# tr() for the static functions.
static func _t(text: String) -> String:
	return TranslationServer.translate(text)


## Starts a new run by reloading the main scene.
func restart() -> void:
	var error := get_tree().reload_current_scene()
	if error != OK:
		push_error("ResultScreen.restart: reload_current_scene failed (%s)" % error_string(error))


static func _days_text(won: bool, p_day_cycle: Node) -> String:
	if p_day_cycle == null:
		return MISSING
	var survived: int = p_day_cycle.total_days if won else maxi(p_day_cycle.current_day - 1, 0)
	return "%d / %d" % [survived, p_day_cycle.total_days]


static func _integrity_text(p_integrity: Node) -> String:
	if p_integrity == null:
		return MISSING
	return "%d / %d" % [ceili(p_integrity.current), ceili(p_integrity.max_value)]


static func _colonist_lines(p_colonists: Node) -> PackedStringArray:
	var lines := PackedStringArray()
	if p_colonists == null or p_colonists.colonists.is_empty():
		lines.append(_t("Colonists: ") + MISSING)
		return lines
	lines.append(_t("Colonists:"))
	for colonist: FullColonist in p_colonists.colonists:
		lines.append(_t("  %s: %s") % [colonist.display_name, FullColonistStatus.label(FullColonistStatus.of(colonist))])
	return lines


# Grade and who repaired what, so two runs can be compared (VISION 4.4).
func _ops_lines(won: bool) -> PackedStringArray:
	var lines := PackedStringArray()
	if ops == null or day_cycle == null or station_integrity == null:
		return lines
	var survived: int = day_cycle.total_days if won else day_cycle.current_day - 1
	var points: int = colony.final_score(won, survived) if colony != null \
			else FullStationOps.score(won, survived, day_cycle.total_days, station_integrity.current / station_integrity.max_value)
	lines.append(tr("Grade: %s  (%d / 100)") % [ops.grade(points), points])
	var total: int = colony.crises_fixed if colony != null else 0
	if colony == null:
		for index: int in ops.repairs:
			total += ops.repairs[index]
	lines.append(tr("Crises fixed: %d") % total)
	return lines


# What the colony was worth at the end.
func _colony_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	if colony == null or colony.stocks.is_empty():
		return lines
	lines.append(tr("Average mood: %d   Contact: %d   Crew: %d of %d") % [
		roundi(colony.crew.average_mood()), int(colony.stocks[&"signal"]),
		colony.crew.members.size(), int(colony.config["crew"]["max"])])
	lines.append(tr("Machines: %d   Hull patches: %d") % [
		colony.machines.filter(func(machine: FullMachine) -> bool: return machine.is_built()).size(), colony.patches_done])
	return lines


# With a colony: why it ended, how good it was, and what decided it. Who was
# doing what in the last second says nothing about the run, so it is left out.
func _run_lines(won: bool, reason: StringName) -> PackedStringArray:
	var lines := PackedStringArray()
	if not won:
		lines.append(tr("Reason: ") + tr(REASON_TEXT.get(reason, String(reason))))
		# The reason already says that the hull is gone.
		lines.append(tr("Cause: ") + colony.headline().trim_prefix(tr("Hull at %d") % 0 + tr(" <- ")))
	lines.append_array(_ops_lines(won))
	lines.append(tr("Days survived: ") + _days_text(won, day_cycle))
	if won:
		lines.append(tr("Integrity: ") + _integrity_text(station_integrity))
	lines.append_array(_colony_lines())
	lines.append_array(FullColonyReport.lessons(colony, won))
	return lines


# The first result is final: DayCycle emits game_ended once, and a stray later
# emit must not rewrite the screen the player is reading.
func _on_game_ended(won: bool, reason: StringName) -> void:
	if visible:
		return
	_won = won
	_reason = reason
	_write_result(won, reason)
	visible = true
	_play_again.grab_focus()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and visible and is_node_ready():
		_write_result(_won, _reason)


func _write_result(won: bool, reason: StringName) -> void:
	var lines := summary_lines(won, reason, day_cycle, station_integrity, colonists)
	_title.text = lines[0]
	if colony != null and not colony.stocks.is_empty():
		_body.text = "\n".join(_run_lines(won, reason))
	else:
		# What people look for first: why it ended and how good it was.
		var top := lines.slice(1, 1 if won else 2)
		_body.text = "\n".join(top + _ops_lines(won) + lines.slice(1 if won else 2))
