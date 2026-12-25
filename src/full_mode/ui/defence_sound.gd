## Sounds of the meteor defence: one player for each sound, so a rock that breaks
## never cuts off the shot, and each comes at a slightly other pitch, so six
## shots a second do not turn into a drill. The files are made by
## tools/sfx/make_sfx.py. The M key mutes these with everything else.
class_name FullDefenceSound
extends Node

# Name -> [file, louder or softer in dB, share the pitch varies, voices].
const _SOUNDS := {
	&"shot": [preload("res://assets/audio/shot.wav"), -7.0, 0.05, 3],
	&"hit": [preload("res://assets/audio/hit.wav"), -5.0, 0.12, 3],
	&"burst": [preload("res://assets/audio/burst.wav"), -3.0, 0.12, 4],
	&"impact": [preload("res://assets/audio/impact.wav"), 0.0, 0.06, 3],
	&"blast": [preload("res://assets/audio/blast.wav"), -1.0, 0.03, 2],
	&"empty": [preload("res://assets/audio/empty.wav"), -4.0, 0.03, 1],
	&"incoming": [preload("res://assets/audio/incoming.wav"), -2.0, 0.0, 1],
	&"gain": [preload("res://assets/audio/fixed.wav"), -3.0, 0.0, 2],
	&"combo": [preload("res://assets/audio/order.wav"), -3.0, 0.0, 2],
	&"over": [preload("res://assets/audio/upgrade.wav"), -1.0, 0.0, 1],
}

var _players: Dictionary = {}
var _dice := RandomNumberGenerator.new()


func _ready() -> void:
	for id: StringName in _SOUNDS:
		var player := AudioStreamPlayer.new()
		player.stream = _SOUNDS[id][0]
		player.volume_db = FullUiSound.VOLUME_DB + _SOUNDS[id][1]
		player.max_polyphony = _SOUNDS[id][3]
		add_child(player)
		_players[id] = player


## Plays [param id], higher when [param pitch] is above 1.
func start(id: StringName, pitch: float = 1.0) -> void:
	var spread: float = _SOUNDS[id][2]
	var player: AudioStreamPlayer = _players[id]
	player.pitch_scale = pitch * _dice.randf_range(1.0 - spread, 1.0 + spread)
	player.play()
