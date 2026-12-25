## What a meteor fight brought: one word of judgement, the numbers, and Continue.
##
## Shows the dictionary of [method FullMeteorDefence.result] and nothing else. The
## lines come in one after another, but Continue works from the start.
class_name FullDefenceCard
extends Control

const SIZE := Vector2(720, 520)
const ROW_SECONDS := 0.07
const RISE_SECONDS := 0.22
const JUDGEMENT_COLORS := {
	"Perfect": Color(0.5, 1.0, 0.68), "Solid": Color(0.55, 0.9, 1.0),
	"Rough": Color(1.0, 0.76, 0.35), "Hammered": Color(1.0, 0.52, 0.4),
}

## The player has read it.
signal continued

var colony: FullColony
var result: Dictionary = {}
## The fight, for what the gun had; null leaves those lines out.
var defence: FullMeteorDefence

var _panel: PanelContainer
var _judgement: Label
var _rows: VBoxContainer
var _tip: Label
var _button: Button
var _age: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_panel = FullUiKit.panel(self, Vector2.ZERO, SIZE, 26.0)
	# Solid, or the gun behind it looks like a stain.
	_panel.add_theme_stylebox_override("panel", FullUiKit.style(Color(FullUiKit.PANEL_COLOR, 1.0), FullUiKit.LINE_COLOR, 2, 8, 26.0))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_panel.add_child(box)
	var title := FullUiKit.label("The debris field is behind us", 22, FullUiKit.DIM_COLOR)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_judgement = FullUiKit.label("", 64)
	_judgement.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_judgement)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 6)
	_rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_rows)
	_tip = FullUiKit.label("", 20, FullUiKit.ACCENT_COLOR)
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_tip)
	_button = FullUiKit.button("Continue  [Space]", 26, 12.0)
	_button.pressed.connect(func() -> void: continued.emit())
	box.add_child(_button)


## Opens the card for [param p_result].
func open(p_result: Dictionary) -> void:
	result = p_result
	_age = 0.0
	visible = true
	_write()
	step(0.0)


## Lets the lines come in; [param delta] in real seconds.
func step(delta: float) -> void:
	_age += delta
	var share := clampf(_age / RISE_SECONDS, 0.0, 1.0)
	share = 1.0 - pow(1.0 - share, 3.0)
	_panel.modulate.a = share
	_panel.position = (FullDefenceStage.AREA - _panel.size) / 2.0 + Vector2(0.0, -60.0 + 36.0 * (1.0 - share))
	for i in _rows.get_child_count():
		(_rows.get_child(i) as Control).modulate.a = clampf((_age - RISE_SECONDS - i * ROW_SECONDS) / 0.12, 0.0, 1.0)


## The Continue button, for tests.
func continue_button() -> Button:
	return _button


## Every line as one text, for tests.
func shown_text() -> String:
	var words := PackedStringArray([_judgement.text])
	for row in _rows.get_children():
		words.append("%s %s" % [(row.get_child(0) as Label).text, (row.get_child(1) as Label).text])
	if _tip.visible:
		words.append(_tip.text)
	return "\n".join(words)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and visible:
		_write.call_deferred()


func _write() -> void:
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	FullUiKit.write(_judgement, tr(result["judgement"]), JUDGEMENT_COLORS.get(result["judgement"], FullUiKit.TEXT_COLOR))
	var clean: bool = result["breaches"].is_empty()
	_row(tr("Rocks destroyed"), tr("%d of %d") % [result["rocks_destroyed"], result["rocks_total"]])
	_row(tr("Big rocks stopped"), tr("%d of %d") % [result["big_stopped"], result["big_total"]],
			FullUiKit.GOOD_COLOR if clean else FullUiKit.WARN_COLOR)
	_row(tr("Breaches"), _breach_text(), FullUiKit.GOOD_COLOR if clean else FullUiKit.DANGER_COLOR)
	_row(tr("Hull"), "-%d" % result["hull_lost"] if result["hull_lost"] > 0 else tr("not a scratch"),
			FullUiKit.WARN_COLOR if result["hull_lost"] > 0 else FullUiKit.GOOD_COLOR)
	# What is left counts, so that comes in the colour; how it came about is on the left.
	var net: int = result["parts_gained"] - result["parts_spent"]
	var parts := tr("Parts")
	if result["parts_spent"] > 0:
		parts = tr("Parts (%d found, %d for blasts)") % [result["parts_gained"], result["parts_spent"]]
	_row(parts, "%+d" % net, FullUiKit.GOOD_COLOR if net > 0 else FullUiKit.WARN_COLOR if net < 0 else FullUiKit.TEXT_COLOR)
	if result["capsule_total"] > 0:
		var caught: bool = result["capsule_landed"] > 0
		_row(tr("Supplies"), tr("caught, food +%d") % result["food_gained"] if caught else tr("shot down"),
				FullUiKit.GOOD_COLOR if caught else FullUiKit.WARN_COLOR)
	_row(tr("Best combo"), str(result["best_combo"]))
	if defence != null:
		_row(tr("Energy (spare power %d)") % int(defence.spare_power), tr("+%.1f a second") % defence.recharge)
	if result["used_auto"]:
		_row(tr("Auto-fire"), tr("helped; it makes no combo"), FullUiKit.DIM_COLOR)
	FullUiKit.write(_tip, _advice(), FullUiKit.ACCENT_COLOR)
	_tip.visible = _tip.text != ""


# After a breach, the one thing the station can do better before the next rocks.
func _advice() -> String:
	if result["breaches"].is_empty() or defence == null:
		return ""
	if defence.spare_power < defence.config["gun"]["spare_max"]:
		return tr("Build more power: what is to spare charges the gun faster.")
	if result["parts_spent"] == 0:
		return tr("Keep parts in stock: a blast can stop a big rock at the last moment.")
	return ""


# "Dorm x2, Engine"
func _breach_text() -> String:
	var counts := {}
	for room_id: StringName in result["breaches"]:
		counts[room_id] = counts.get(room_id, 0) + 1
	if counts.is_empty():
		return tr("none")
	var words := PackedStringArray()
	for room_id: StringName in counts:
		words.append(colony.room_name(room_id) + (" x%d" % counts[room_id] if counts[room_id] > 1 else ""))
	return tr(", ").join(words)


func _row(title: String, value: String, color: Color = FullUiKit.TEXT_COLOR) -> void:
	var row := HBoxContainer.new()
	var left := FullUiKit.label(title, 24, FullUiKit.DIM_COLOR)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	row.add_child(FullUiKit.label(value, 24, color))
	_rows.add_child(row)
