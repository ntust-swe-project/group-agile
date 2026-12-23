## One line under the station that names the worst problem and its cause, or the
## current goal when nothing is wrong (issue #52). When there is room, the next
## most urgent thing stands dimmed behind it, so a crisis never hides the goal.
##
## Display only; [method Colony.report] decides what matters most.
class_name CauseStrip
extends Panel

const TEXT_LEFT := 112.0
const TEXT_FONT_SIZE := 20
const NEXT_FONT_SIZE := 17
## Space between the two texts.
const GAP := 48.0

## The Colony node to read.
var colony: Colony
## What the player must do next while placing a machine; replaces the headline.
var instruction: String = ""

var _style: StyleBoxFlat
var _tag: Label
var _text: Label
var _next: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style = UiKit.style(UiKit.PANEL_COLOR, UiKit.LINE_COLOR, 2, 6, 0.0)
	add_theme_stylebox_override("panel", _style)
	_tag = UiKit.label_at(self, Rect2(12, 0, 100, 28), 17, UiKit.ACCENT_COLOR)
	_text = UiKit.label_at(self, Rect2(TEXT_LEFT, 0, 1756, 28), TEXT_FONT_SIZE)
	_next = UiKit.label_at(self, Rect2(TEXT_LEFT, 0, 0, 28), NEXT_FONT_SIZE, UiKit.DIM_COLOR, HORIZONTAL_ALIGNMENT_RIGHT)


func _process(_delta: float) -> void:
	var lines := colony.report(2)
	if instruction != "":
		lines = [{"tag": "BUILD", "text": instruction}]
	if lines.is_empty():
		return
	var is_problem: bool = lines[0]["tag"] == ColonyReport.PROBLEM
	var color := UiKit.WARN_COLOR if is_problem else UiKit.ACCENT_COLOR
	_style.border_color = color if is_problem else UiKit.LINE_COLOR
	UiKit.write(_tag, lines[0]["tag"], color)
	UiKit.write(_text, lines[0]["text"])
	_show_next(lines[1] if lines.size() > 1 else {})


## Tag and text as shown, for tests.
func shown_text() -> String:
	return "%s %s" % [_tag.text, _text.text]


## The dimmed second text, "" when there is none or no room for it, for tests.
func next_text() -> String:
	return _next.text if _next.visible else ""


# Whole or not at all: half a sentence would only be noise.
func _show_next(line: Dictionary) -> void:
	_next.visible = false
	if line.is_empty():
		return
	var text := tr("%s:  %s") % [tr(line["tag"]), line["text"]]
	var left := TEXT_LEFT + _width(_text.text, TEXT_FONT_SIZE) + GAP
	if left + _width(text, NEXT_FONT_SIZE) > size.x - 14.0:
		return
	UiKit.write(_next, text, UiKit.DIM_COLOR)
	_next.position.x = left
	_next.size.x = size.x - 12.0 - left
	_next.visible = true


func _width(text: String, font_size: int) -> float:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
