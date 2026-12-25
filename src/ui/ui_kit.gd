## Colours and small builders of the Colony mode panels (story 014).
##
## Pure and static. A colour here is never the only cue: every warning also has its
## own word on screen.
class_name UiKit
extends RefCounted

const PANEL_COLOR := Color(0.055, 0.075, 0.12, 0.95)
const LINE_COLOR := Color(0.27, 0.35, 0.47)
const TEXT_COLOR := Color.WHITE
const DIM_COLOR := Color(0.74, 0.8, 0.88)
## What the player can act on right now: legal slots, the selected machine.
const ACCENT_COLOR := Color(0.42, 0.82, 1.0)
const GOOD_COLOR := Color(0.55, 0.9, 0.7)
## Okabe-Ito orange, lightened so it reads as text on the dark panels.
const WARN_COLOR := Color(1.0, 0.74, 0.32)
const BUTTON_COLORS := {
	"normal": Color(0.15, 0.205, 0.3),
	"hover": Color(0.22, 0.31, 0.44),
	"pressed": Color(0.3, 0.44, 0.6),
	"hover_pressed": Color(0.34, 0.49, 0.66),
	"disabled": Color(0.09, 0.115, 0.165),
}


## Flat rounded box used by every panel and button.
static func style(fill: Color, line: Color, border: int, radius: int, margin: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = line
	box.set_border_width_all(border)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(margin)
	return box


## A framed box of a fixed size.
static func panel(parent: Node, rect: Rect2) -> Panel:
	var made := Panel.new()
	made.add_theme_stylebox_override("panel", style(PANEL_COLOR, LINE_COLOR, 2, 8, 0.0))
	parent.add_child(made)
	made.position = rect.position
	made.size = rect.size
	return made


## A label in a fixed rectangle; text that is too long ends in "..." instead of
## running into its neighbour.
static func label(parent: Node, rect: Rect2, font_size: int, color: Color = TEXT_COLOR,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var made := Label.new()
	made.add_theme_font_size_override("font_size", font_size)
	made.add_theme_color_override("font_color", color)
	made.horizontal_alignment = align
	made.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	made.clip_text = true
	made.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(made)
	made.position = rect.position
	made.size = rect.size
	return made


## Changes a label only when needed: setting an equal colour every frame would lay
## out the whole panel again.
static func write(target: Label, text: String, color: Color = TEXT_COLOR) -> void:
	target.text = text
	if target.get_theme_color("font_color") != color:
		target.add_theme_color_override("font_color", color)


## No keyboard focus, so Space pauses instead of pressing the last button.
static func button(parent: Node, rect: Rect2, font_size: int) -> Button:
	var made := Button.new()
	made.focus_mode = Control.FOCUS_NONE
	made.add_theme_font_size_override("font_size", font_size)
	for state: String in BUTTON_COLORS:
		var line := ACCENT_COLOR if state in ["pressed", "hover_pressed"] else LINE_COLOR
		made.add_theme_stylebox_override(state, style(BUTTON_COLORS[state], line, 2, 6, 6.0))
	parent.add_child(made)
	made.position = rect.position
	made.size = rect.size
	return made


## "+1.5", "-0.4" or "0.0".
static func signed(value: float) -> String:
	var shown := snappedf(value, 0.1)
	return "%s%.1f" % ["+" if shown > 0.0 else "", shown + 0.0]
