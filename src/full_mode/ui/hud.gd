## Day and hull, top left: how far the run is and how much station is left.
##
## Display only. Listens to [signal Events.day_started] and
## [signal Events.integrity_changed]; day length and the total day count come
## from [FullGameConfig]. The day bar counts its own seconds, so it stops with the
## game.
extends CanvasLayer

const FRAME := Rect2(20, 16, 364, 108)
## Hull shares where the colour (and the word next to it) changes.
const WARN_BELOW := 0.6
const DANGER_BELOW := 0.3

var _day: int = 1
var _total_days: int = 0
var _day_length: float = 0.0
var _elapsed: float = 0.0
var _integrity: float = 0.0
var _integrity_max: float = 0.0
var _day_bar: FullUiMeter
var _hull_label: Label
var _hull_bar: FullUiMeter
var _style: StyleBoxFlat

@onready var _label: Label = $StatusLabel


func _ready() -> void:
	var settings := FullGameConfig.load_settings()
	if not settings.is_empty():
		_total_days = settings["total_days"]
		_day_length = settings["day_length_seconds"]
		_integrity = settings["integrity_max"]
		_integrity_max = settings["integrity_max"]
	_style = FullUiKit.style(FullUiKit.PANEL_COLOR, FullUiKit.LINE_COLOR, 2, 8, 0.0)
	var frame := Panel.new()
	frame.add_theme_stylebox_override("panel", _style)
	frame.position = FRAME.position
	frame.size = FRAME.size
	add_child(frame)
	move_child(frame, 0)
	_label.position = FRAME.position + Vector2(14, 2)
	_label.add_theme_font_size_override("font_size", 28)
	_day_bar = FullUiMeter.add_to(frame, Rect2(180, 20, 170, 8), FullUiKit.ACCENT_COLOR)
	_hull_label = FullUiKit.label_at(frame, Rect2(14, 44, 336, 36), 28)
	_hull_bar = FullUiMeter.add_to(frame, Rect2(14, 84, 336, 12))
	Events.day_started.connect(_on_day_started)
	Events.integrity_changed.connect(_on_integrity_changed)
	_refresh()


func _process(delta: float) -> void:
	_elapsed += delta
	_day_bar.ratio = _elapsed / _day_length if _day_length > 0.0 else 0.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh()


func _on_day_started(day: int) -> void:
	_day = day
	_elapsed = 0.0
	_refresh()


func _on_integrity_changed(current: float, max_value: float) -> void:
	_integrity = current
	_integrity_max = max_value
	_refresh()


func _refresh() -> void:
	_label.text = tr("Day %d / %d") % [_day, _total_days]
	var share := _integrity / _integrity_max if _integrity_max > 0.0 else 0.0
	var color := FullUiKit.GOOD_COLOR
	var word := ""
	if share < DANGER_BELOW:
		color = FullUiKit.DANGER_COLOR
		word = tr("  CRITICAL")
	elif share < WARN_BELOW:
		color = FullUiKit.WARN_COLOR
		word = tr("  damaged")
	FullUiKit.write(_hull_label, tr("Hull %d / %d%s") % [ceili(_integrity), ceili(_integrity_max), word], FullUiKit.TEXT_COLOR if word == "" else color)
	_hull_bar.ratio = share
	_hull_bar.fill = color
	_style.border_color = color if word != "" else FullUiKit.LINE_COLOR
