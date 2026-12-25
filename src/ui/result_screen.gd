## End-of-run screen (story 006): result, survived days, integrity, colonists.
##
## Display only. Hidden until [signal Events.game_ended] arrives. The numbers are
## read from [member day_cycle], [member station_integrity] and
## [member colonists], which Main injects (main.gd INJECTIONS); they are not
## usable inside [method Node._ready]. Any of them may be null, and the field
## then shows [constant MISSING] instead of failing. The text is built by the
## pure static [method summary_lines], so it can be tested without a scene.
## [codeblock]
## const RESULT_SCREEN := preload("res://src/ui/result_screen.gd")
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
	DayCycle.REASON_INTEGRITY: "Integrity depleted",
	DayCycle.REASON_COLONISTS: "All colonists collapsed",
}

## Key and mouse presses do nothing for this long (real time) after the run ends.
## Meant for the running game, they would press a button here and skip this screen.
const INPUT_HOLD_MSEC := 600

## The DayCycle node; set by Main before the first frame.
var day_cycle: Node
## The StationIntegrity node; set by Main before the first frame.
var station_integrity: Node
## The Colonists node; set by Main before the first frame.
var colonists: Node
## The StationOps node (grade and repairs); set by Main. Optional.
var ops: Node
## The Colony node; set by Main in Colony mode only (story 014).
var colony: Node

var _shown_at_msec: int = 0

@onready var _title: Label = %TitleLabel
@onready var _body: Label = %BodyLabel
@onready var _play_again: Button = %PlayAgainButton
@onready var _to_menu: Button = %ToMenuButton


func _ready() -> void:
	visible = false
	Events.game_ended.connect(_on_game_ended)
	_play_again.pressed.connect(restart)
	_to_menu.pressed.connect(func() -> void: SceneFlow.to_menu(get_tree()))


func _input(event: InputEvent) -> void:
	# Presses only: a swallowed mouse release would leave the old button holding the mouse.
	if visible and event.is_pressed() and Time.get_ticks_msec() - _shown_at_msec < INPUT_HOLD_MSEC:
		get_viewport().set_input_as_handled()


## Lines of the result screen. Index 0 is the title ("VICTORY" or
## "STATION LOST"); a loss follows with its reason, then days survived,
## integrity and the colonists, in the language on screen. A node that is null
## shows [constant MISSING].
## Days survived: the whole run when [param won], else the day in progress
## did not count. Example: [code]summary_lines(true, &"survived", cycle, null, null)[/code]
static func summary_lines(won: bool, reason: StringName, p_day_cycle: Node,
		p_integrity: Node, p_colonists: Node) -> PackedStringArray:
	var lines := PackedStringArray()
	lines.append(_t(TITLE_WON if won else TITLE_LOST))
	if not won:
		lines.append(_t("Reason: ") + _t(REASON_TEXT.get(reason, String(reason))))
	lines.append(_t("Days survived: ") + _days_text(won, p_day_cycle))
	lines.append(_t("Integrity: ") + _integrity_text(p_integrity))
	lines.append_array(_colonist_lines(p_colonists))
	return lines


# tr() for the static functions.
static func _t(text: String) -> String:
	return TranslationServer.translate(text)


## Starts a new run of the same mode, from its scene file.
func restart() -> void:
	SceneFlow.play_again(get_tree())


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
	for colonist: Colonist in p_colonists.colonists:
		lines.append(_t("  %s: %s") % [colonist.display_name, ColonistStatus.label(ColonistStatus.of(colonist))])
	return lines


# Grade and repairs, so two runs can be compared (story 011).
func _ops_lines(won: bool) -> PackedStringArray:
	var lines := PackedStringArray()
	if ops == null or ops.config.is_empty() or day_cycle == null or station_integrity == null:
		return lines
	var survived: int = day_cycle.total_days if won else day_cycle.current_day - 1
	var points := StationOps.score(won, survived, day_cycle.total_days, station_integrity.current / station_integrity.max_value)
	lines.append(tr("Grade: %s  (%d / 100)") % [ops.grade(points), points])
	var by_colonists := 0
	for count: int in ops.repairs.values():
		by_colonists += count
	if colony == null:
		lines.append(tr("Repairs: %d by colonists, %d by modules") % [by_colonists, ops.module_repairs])
	else:
		lines.append(tr("Repairs: %d by colonists, %d by service arms") % [by_colonists, ops.module_repairs])
		lines.append(tr("Machines built: %d, hull patched: +%d") % [colony.built_count, colony.hull_patched])
	return lines


# The first result is final: DayCycle emits game_ended once, and a stray later
# emit must not rewrite the screen the player is reading.
func _on_game_ended(won: bool, reason: StringName) -> void:
	if visible:
		return
	var lines := summary_lines(won, reason, day_cycle, station_integrity, colonists)
	lines.append_array(_ops_lines(won))
	_title.text = lines[0]
	_body.text = "\n".join(lines.slice(1))
	visible = true
	_shown_at_msec = Time.get_ticks_msec()
	_play_again.grab_focus()
