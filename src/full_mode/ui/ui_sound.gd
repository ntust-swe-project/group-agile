## Plays the short sounds of the interface (issue #52).
##
## One node per panel; the M key mutes the whole master bus, so all of them obey.
## Every input answers with a sound: [code]click[/code] when it was accepted,
## [code]refused[/code] when it was not. [FullUiKit] buttons click by themselves.
class_name FullUiSound
extends Node

const SOUNDS := {
	&"crisis": preload("res://assets/audio/crisis.wav"),
	&"fixed": preload("res://assets/audio/fixed.wav"),
	&"order": preload("res://assets/audio/order.wav"),
	&"click": preload("res://assets/audio/click.wav"),
	&"refused": preload("res://assets/audio/refused.wav"),
	&"upgrade": preload("res://assets/audio/upgrade.wav"),
	&"win": preload("res://assets/audio/win.wav"),
	&"lose": preload("res://assets/audio/lose.wav"),
}
const VOLUME_DB := -12.0
const VOICES := 4
const _GROUP := &"ui_sound"

## The sound started last, for tests.
var last: StringName = &""

# Sound -> its player. One each, because a new stream stops the old one: a click
# would cut the alarm short.
var _players: Dictionary = {}


func _init() -> void:
	add_to_group(_GROUP)
	for sound: StringName in SOUNDS:
		var player := AudioStreamPlayer.new()
		player.stream = SOUNDS[sound]
		player.volume_db = VOLUME_DB
		player.max_polyphony = VOICES
		add_child(player)
		_players[sound] = player


## Plays [param sound], a key of [constant SOUNDS].
func start(sound: StringName) -> void:
	last = sound
	_players[sound].play()


## Cuts [param sound] short.
func stop(sound: StringName) -> void:
	_players[sound].stop()


## Plays [param sound] on any player in the tree of [param from], for controls that
## have none of their own. Silent without one, as in most tests.
static func cue(from: Node, sound: StringName) -> void:
	var player := from.get_tree().get_first_node_in_group(_GROUP) as FullUiSound if from.is_inside_tree() else null
	if player != null:
		player.start(sound)


## Mutes or unmutes everything.
static func toggle_mute() -> void:
	AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))
