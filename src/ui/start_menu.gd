## Start menu (story 012), the first scene of the game: one button per playable
## mode, and quit. Pressing a mode starts it.
##
## The modes come from [GameModes]; a new one needs no change here. Works with
## the mouse, and with the arrow keys, Enter and Esc through button focus.
extends Control

const MODE_CARD := preload("res://src/ui/mode_card.tscn")

## The modes to offer, in order. Set it before this scene enters the tree to show
## other modes than the ones in the data file.
var modes: Array[Dictionary] = []

@onready var _mode_list: VBoxContainer = %ModeList
@onready var _quit: Button = %QuitButton


func _ready() -> void:
	if modes.is_empty():
		modes = GameModes.load_modes()
	for mode in modes:
		var card: Button = MODE_CARD.instantiate()
		_mode_list.add_child(card)
		card.setup(mode["name"], mode["description"])
		card.pressed.connect(SceneFlow.start.bind(get_tree(), mode["scene"]))
	_quit.pressed.connect(quit)
	var first: Control = _mode_list.get_child(0) if _mode_list.get_child_count() > 0 else _quit
	first.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		quit()


## Closes the game.
func quit() -> void:
	get_tree().quit()
