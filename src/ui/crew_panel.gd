## One row per crew member (issue #52): who they are, what they do now, how tired
## and how happy they are, and what bothers them most.
##
## Display only: nobody can be given a direct order. Hovering a row lists every
## cause of the mood and what the person is good at.
class_name CrewPanel
extends Panel

const ROW_HEIGHT := 64.0
const TOP := 8.0
## Fatigue at which a person soon goes to bed, as a share.
const TIRED_FROM := 0.7

## The Colony node to read.
var colony: Colony

var _rows: Array[Dictionary] = []
var _empty: Label


func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.style(UiKit.PANEL_COLOR, UiKit.LINE_COLOR, 2, 8, 0.0))
	_empty = UiKit.label_at(self, Rect2(16, TOP, 508, ROW_HEIGHT), 17, UiKit.DIM_COLOR)


func _process(_delta: float) -> void:
	if colony.colonists == null or colony.crew.members.is_empty():
		return
	var people: Array = colony.colonists.colonists
	while _rows.size() < mini(people.size(), colony.crew.members.size()):
		_rows.append(_build_row(_rows.size()))
	for i in _rows.size():
		_refresh_row(i, people[i])
	_refresh_empty()


## Where colonist [param index] is going or how far its task is; "" for anyone
## not on a task (a resting colonist shows only the status).
static func task_detail(board: Node, index: int) -> String:
	var task: WorkTask = board.task_of(index)
	var colonist: Colonist = board.colonists.colonists[index]
	if task == null or colonist.state != Colonist.State.WORKING:
		return ""
	var room: String = TranslationServer.translate(board.map.get_room(task.room_id)["name"])
	var where: String = TranslationServer.translate("%s (%s)") % [room, PriorityPanel.kind_name(board, task.kind)]
	if colonist.mover.is_moving() or colonist.mover.room_id != task.room_id:
		return TranslationServer.translate("to %s") % where
	return "%s %d%%" % [where, roundi(100.0 * task.ratio())]


## What [param person] is best at. The first crew have a text of their own in the
## data file; for a newcomer it is a job and a speed.
static func perk_text(p_colony: Colony, person: Dictionary) -> String:
	if not person.has("trait_id"):
		return TranslationServer.translate(person.get("perk", ""))
	return "%s x%.1f" % [PriorityPanel.kind_name(p_colony.task_board, StringName(person["specialty"])), person["specialty_speed"]]


## Text of one field of row [param index], for tests.
func row_text(index: int, field: String) -> String:
	return _rows[index][field].text


## How many rows show a person.
func row_count() -> int:
	return _rows.size()


func _build_row(index: int) -> Dictionary:
	var person: Dictionary = colony.ops.profile(index)
	var row := Panel.new()
	row.add_theme_stylebox_override("panel", UiKit.style(UiKit.INSET_COLOR, UiKit.INSET_COLOR, 0, 6, 0.0))
	add_child(row)
	row.position = Vector2(8, TOP + index * ROW_HEIGHT)
	row.size = Vector2(524, ROW_HEIGHT - 4.0)
	CrewLook.add_portrait(row, Rect2(2, 2, 56, 56), index, person)
	var name_label := UiKit.label_at(row, Rect2(66, 2, 118, 28), 20)
	name_label.text = colony.colonists.colonists[index].display_name
	var trait_label := UiKit.label_at(row, Rect2(66, 30, 118, 24), 15, UiKit.DIM_COLOR)
	trait_label.text = colony.crew.trait_of(index).get("name", "")
	for line: Array in [["Tired", 3.0], ["Mood", 20.0]]:
		var caption := UiKit.label_at(row, Rect2(376, line[1], 44, 18), 14, UiKit.DIM_COLOR)
		caption.text = line[0]
	var mood := UiMeter.add_to(row, Rect2(420, 25, 96, 9))
	mood.ticks.assign([colony.config["crew"]["strained_below"] / 100.0, colony.config["crew"]["inspired_above"] / 100.0])
	return {
		"row": row,
		"name": name_label,
		"trait": trait_label,
		"status": UiKit.label_at(row, Rect2(188, 2, 184, 28), 17),
		"detail": UiKit.label_at(row, Rect2(186, 30, 190, 24), 15, UiKit.DIM_COLOR),
		"fatigue": UiMeter.add_to(row, Rect2(420, 8, 96, 9)),
		"mood": mood,
		"cause": UiKit.label_at(row, Rect2(376, 38, 144, 20), 14, UiKit.DIM_COLOR),
	}


func _refresh_row(index: int, colonist: Colonist) -> void:
	var row := _rows[index]
	var member: Crew.Member = colony.crew.members[index]
	var kind := ColonistStatus.of(colonist)
	if member.breakdown_left > 0.0:
		UiKit.write(row["status"], "!  BREAKDOWN", UiKit.DANGER_COLOR)
		UiKit.write(row["detail"], tr("back in %d s") % ceili(member.breakdown_left), UiKit.DIM_COLOR)
	else:
		UiKit.write(row["status"], "%s  %s" % [ColonistStatus.symbol(kind), ColonistStatus.label(kind)],
				UiKit.DANGER_COLOR if kind == ColonistStatus.Kind.COLLAPSED else UiKit.TEXT_COLOR)
		var detail := task_detail(colony.task_board, index)
		if detail == "" and kind == ColonistStatus.Kind.MOVING:
			detail = "going to bed"
		UiKit.write(row["detail"], detail, UiKit.DIM_COLOR)
	var fatigue := ColonistStatus.fatigue_ratio(colonist)
	row["fatigue"].ratio = fatigue
	row["fatigue"].fill = UiKit.WARN_COLOR if fatigue >= TIRED_FROM else UiKit.DIM_COLOR
	row["mood"].ratio = member.mood / 100.0
	_refresh_mood(row, index, member)


# Under the bars: the worst cause of a bad mood, or that the person is inspired.
func _refresh_mood(row: Dictionary, index: int, member: Crew.Member) -> void:
	var rules: Dictionary = colony.config["crew"]
	var worst := {}
	var lines: Array[String] = []
	for cause: Dictionary in colony.crew.mood_causes(index, colony):
		lines.append("%s %+d" % [tr(cause["text"]), roundi(cause["amount"])])
		if cause["amount"] < 0.0 and (worst.is_empty() or cause["amount"] < worst["amount"]):
			worst = cause
	var color := UiKit.GOOD_COLOR if member.mood > rules["inspired_above"] else UiKit.DIM_COLOR
	if member.mood < rules["strained_below"]:
		color = UiKit.DANGER_COLOR
	row["mood"].fill = color
	if not worst.is_empty():
		UiKit.write(row["cause"], "%s %+d" % [tr(worst["text"]), roundi(worst["amount"])], UiKit.WARN_COLOR)
	elif member.mood > rules["inspired_above"]:
		UiKit.write(row["cause"], "Inspired: faster", UiKit.GOOD_COLOR)
	else:
		UiKit.write(row["cause"], "Content", UiKit.DIM_COLOR)
	var tip := _about(index, member) + tr("\n\nMood %d\n%s") % [
		roundi(member.mood), "\n".join(lines) if not lines.is_empty() else tr("Nothing special")]
	if row["row"].tooltip_text != tip:
		row["row"].tooltip_text = tip


# Title, trait and what the person has learned.
func _about(index: int, member: Crew.Member) -> String:
	var person: Dictionary = colony.ops.profile(index)
	var trait_data := colony.crew.trait_of(index)
	var lines: Array[String] = [tr(person.get("title", ""))]
	var perk := perk_text(colony, person)
	if perk != "":
		lines.append(perk)
	if not trait_data.is_empty():
		lines.append(tr("%s: %s") % [tr(trait_data["name"]), tr(trait_data["text"])])
	var rules: Dictionary = colony.config["crew"]
	for job: StringName in member.jobs_done:
		var level := colony.crew.skill_level(index, job)
		if level > 0:
			lines.append(tr("%s level %d (+%d%%)") % [PriorityPanel.kind_name(colony.task_board, job), level, roundi(100.0 * level * rules["skill_step"])])
	return "\n".join(lines)


# The first free row says whether somebody could move in.
func _refresh_empty() -> void:
	var rules: Dictionary = colony.config["crew"]
	_empty.visible = _rows.size() < int(rules["max"])
	if not _empty.visible:
		return
	_empty.position.y = TOP + _rows.size() * ROW_HEIGHT
	if colony.beds() > _rows.size():
		UiKit.write(_empty, "Free bed: a newcomer can move in", UiKit.GOOD_COLOR)
	else:
		UiKit.write(_empty, "No free bed: a BUNK in the Dorm makes room", UiKit.DIM_COLOR)
