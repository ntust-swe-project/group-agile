## One keyboard hint (story 012): the keys drawn as key caps, then what they do.
## Used by the start menu and the pause menu, so every hint looks the same.
extends HBoxContainer

## Size of one key cap on screen. The pictures have an empty edge of an eighth of
## their width, which [constant KEY_OVERLAP] takes back between two keys.
const KEY_SIZE := Vector2(72, 72)
const KEY_OVERLAP := -10
const TEXT_GAP := 2
const FONT_SIZE := 24
const TEXT_COLOR := Color(0.74, 0.8, 0.88)

## Key cap pictures, left to right.
@export var keys: Array[Texture2D] = []
## What the keys do.
@export var text: String = ""


func _ready() -> void:
	add_theme_constant_override("separation", TEXT_GAP)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", KEY_OVERLAP)
	add_child(row)
	for key in keys:
		var cap := TextureRect.new()
		cap.texture = key
		cap.custom_minimum_size = KEY_SIZE
		cap.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cap.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(cap)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", TEXT_COLOR)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(label)
