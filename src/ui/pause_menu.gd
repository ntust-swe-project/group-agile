## The way out of a run (story 012): a "Menu" button in the corner, or Esc, pauses
## the game and asks whether to continue or go back to the start menu.
##
## It asks because there is no saving: going back ends the run. Keeps running
## while the tree is paused (process mode Always). Closed for good once
## [signal Events.game_ended] arrives; the result screen has its own buttons.
extends CanvasLayer

@onready var _menu_button: Button = %MenuButton
@onready var _overlay: Control = %Overlay
@onready var _continue: Button = %ContinueButton
@onready var _to_menu: Button = %ToMenuButton


func _ready() -> void:
	_overlay.visible = false
	_menu_button.pressed.connect(open)
	_continue.pressed.connect(close)
	_to_menu.pressed.connect(func() -> void: SceneFlow.to_menu(get_tree()))
	Events.game_ended.connect(_on_game_ended)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed(&"ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if is_open():
		close()
	else:
		open()


## True while the game is paused by this menu.
func is_open() -> bool:
	return _overlay.visible


## Pauses the run and shows the choice.
func open() -> void:
	_overlay.visible = true
	get_tree().paused = true
	_continue.grab_focus()


## Hides the choice and lets the run go on.
func close() -> void:
	_overlay.visible = false
	get_tree().paused = false


func _on_game_ended(_won: bool, _reason: StringName) -> void:
	close()
	visible = false
