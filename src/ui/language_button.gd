## Switches between Chinese and English (story 013). Shows the name of the other
## language, so somebody who cannot read this one still finds it.
##
## The start menu has one, and the pause menu has one that stays on screen during
## a run. The choice and saving it are in [Language].
extends Button


func _ready() -> void:
	# A language is shown by its own name, never translated.
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	pressed.connect(Language.toggle)
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh()


func _refresh() -> void:
	text = Language.other_name()
