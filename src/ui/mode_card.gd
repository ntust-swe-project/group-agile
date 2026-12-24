## One mode on the start menu (story 012): its name, one line on how it plays,
## and an arrow while it is selected, so the selection is not shown by colour alone.
extends Button

@onready var _name: Label = %NameLabel
@onready var _description: Label = %DescriptionLabel
@onready var _arrow: Polygon2D = %Arrow


func _ready() -> void:
	_arrow.visible = has_focus()
	focus_entered.connect(func() -> void: _arrow.visible = true)
	focus_exited.connect(func() -> void: _arrow.visible = false)
	# One selection for mouse and keyboard: pointing at a card selects it.
	mouse_entered.connect(grab_focus)


## Shows [param mode_name] and [param description].
func setup(mode_name: String, description: String) -> void:
	_name.text = mode_name
	_description.text = description
