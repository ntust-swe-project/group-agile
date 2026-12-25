## The one look of every panel (issue #52): colours, panels, labels, buttons.
##
## Pure and static, no scene needed. A colour here is never the only cue: every
## warning also has its own word on screen.
class_name FullUiKit
extends RefCounted

const PANEL_COLOR := Color(0.055, 0.075, 0.12, 0.95)
const INSET_COLOR := Color(0.1, 0.135, 0.2)
const LINE_COLOR := Color(0.27, 0.35, 0.47)
const TEXT_COLOR := Color(1.0, 1.0, 1.0)
const DIM_COLOR := Color(0.74, 0.8, 0.88)
## Things the player can act on right now: legal slots, the selected machine.
const ACCENT_COLOR := Color(0.42, 0.82, 1.0)
const GOOD_COLOR := Color(0.55, 0.9, 0.7)
## Okabe-Ito orange, lightened so it reads as text on the dark panels.
const WARN_COLOR := Color(1.0, 0.74, 0.32)
const DANGER_COLOR := Color(1.0, 0.55, 0.42)
## Group of controls over the sky of the meteor fight: [FullDefenceView] hides them while
## the player shoots, or a shot at a rock behind one would press it.
const HIDDEN_IN_FIGHT := &"hidden_in_fight"
const BUTTON_COLORS := {
	"normal": Color(0.15, 0.205, 0.3),
	"hover": Color(0.22, 0.31, 0.44),
	"pressed": Color(0.3, 0.44, 0.6),
	"hover_pressed": Color(0.34, 0.49, 0.66),
	"disabled": Color(0.09, 0.115, 0.165),
}


## A framed box at [param at]; it grows with its content, never below [param size].
static func panel(parent: Node, at: Vector2, size: Vector2, margin: float = 12.0) -> PanelContainer:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", style(PANEL_COLOR, LINE_COLOR, 2, 8, margin))
	box.position = at
	box.custom_minimum_size = size
	parent.add_child(box)
	return box


## Flat rounded box used by every panel and button.
static func style(fill: Color, line: Color, border: int, radius: int, margin: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = line
	box.set_border_width_all(border)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(margin)
	return box


## Gives every tooltip the look of the panels. Godot's own box is see-through, so
## the text under it runs into the text of the tooltip.
static func style_tooltips() -> void:
	ThemeDB.get_default_theme().set_stylebox(&"panel", &"TooltipPanel", style(Color(PANEL_COLOR, 1.0), LINE_COLOR, 2, 6, 8.0))


static func label(text: String, font_size: int, color: Color = TEXT_COLOR) -> Label:
	var made := Label.new()
	made.text = text
	made.add_theme_font_size_override("font_size", font_size)
	made.add_theme_color_override("font_color", color)
	return made


## A label in a fixed rectangle; text that is too long ends in "..." instead of
## running into its neighbour.
static func label_at(parent: Node, rect: Rect2, font_size: int, color: Color = TEXT_COLOR,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var made := label("", font_size, color)
	made.horizontal_alignment = align
	made.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	made.clip_text = true
	made.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(made)
	made.position = rect.position
	made.size = rect.size
	return made


## Changes a label only when needed: setting an equal text or colour every frame
## would lay out the whole panel again.
static func write(target: Label, text: String, color: Color = TEXT_COLOR) -> void:
	if target.text != text:
		target.text = text
	if target.get_theme_color("font_color") != color:
		target.add_theme_color_override("font_color", color)


## No keyboard focus, so Space pauses instead of pressing the last button.
static func button(text: String, font_size: int, margin: float = 6.0) -> Button:
	var made := Button.new()
	made.text = text
	made.focus_mode = Control.FOCUS_NONE
	made.pressed.connect(func() -> void: FullUiSound.cue(made, &"click"))
	made.add_theme_font_size_override("font_size", font_size)
	made.add_theme_color_override("font_disabled_color", Color(0.62, 0.68, 0.76))
	for state: String in BUTTON_COLORS:
		var line := ACCENT_COLOR if state in ["pressed", "hover_pressed"] else LINE_COLOR
		made.add_theme_stylebox_override(state, style(BUTTON_COLORS[state], line, 1, 6, margin))
	return made


## A small square button with a triangle: the default font has no arrow glyphs.
## [param direction] is -1.0 for up and 1.0 for down.
static func arrow_button(direction: float, size: Vector2) -> Button:
	var made := button("", 14, 2.0)
	made.custom_minimum_size = size
	made.draw.connect(func() -> void:
		var middle := made.size / 2.0
		var colour := Color(0.4, 0.46, 0.55) if made.disabled else TEXT_COLOR
		made.draw_colored_polygon(PackedVector2Array([
			middle + Vector2(-6.0, -3.5 * direction),
			middle + Vector2(6.0, -3.5 * direction),
			middle + Vector2(0.0, 4.5 * direction),
		]), colour))
	return made


## "+1.5", "-0.4" or "0.0".
static func signed(value: float) -> String:
	var shown := snappedf(value, 0.1)
	return "%s%.1f" % ["+" if shown > 0.0 else "", shown + 0.0]


## [param text] with a dark outline, drawn on any [param canvas].
static func outlined(canvas: CanvasItem, at: Vector2, text: String, font_size: int, color: Color = TEXT_COLOR,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	var font := ThemeDB.fallback_font
	canvas.draw_string_outline(font, at, text, align, width, font_size, 6, Color(0, 0, 0, color.a))
	canvas.draw_string(font, at, text, align, width, font_size, color)
