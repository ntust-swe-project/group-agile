## Loads and validates the game modes from `assets/data/game_modes.json`
## (story 012). The start menu shows one button per playable mode.
##
## A mode that is not finished stays in the file with `available: false` and is
## not returned, so releasing it is a data change.
## [codeblock]
## for mode in GameModes.load_modes():
##     print(mode["name"], ": ", mode["description"])
## [/codeblock]
class_name GameModes
extends RefCounted

## Where the mode list lives.
const DEFAULT_PATH := "res://assets/data/game_modes.json"

## Every mode has these, as strings.
const TEXT_KEYS: Array[String] = ["id", "name", "description", "scene"]


## Returns an empty string when [param data] is a valid mode list, otherwise a
## message saying what is wrong. A mode that is not available may leave its scene
## empty. Pure: no file access, no logging.
static func validate(data: Variant) -> String:
	if not data is Dictionary or not data.get("modes") is Array:
		return "mode list must be a JSON object with a 'modes' array"
	var ids: Array[String] = []
	for mode: Variant in data["modes"]:
		if not mode is Dictionary:
			return "every mode must be a JSON object"
		for key in TEXT_KEYS:
			if not mode.get(key) is String:
				return "'%s' must be a string in every mode" % key
		if not mode.get("available") is bool:
			return "'available' must be true or false in mode '%s'" % mode["id"]
		if mode["id"] == "" or mode["id"] in ids:
			return "mode id '%s' is empty or used twice" % mode["id"]
		ids.append(mode["id"])
		if mode["available"] and (mode["name"] == "" or mode["description"] == "" or mode["scene"] == ""):
			return "available mode '%s' needs a name, a description and a scene" % mode["id"]
	return ""


## The modes of a valid [param data] the player can pick, in file order.
static func available(data: Dictionary) -> Array[Dictionary]:
	var modes: Array[Dictionary] = []
	for mode: Dictionary in data["modes"]:
		if mode["available"]:
			modes.append(mode)
	return modes


## Reads [param path] and returns the playable modes. Pushes an error and returns
## an empty array when the file is missing or fails [method validate].
static func load_modes(path: String = DEFAULT_PATH) -> Array[Dictionary]:
	if not FileAccess.file_exists(path):
		push_error("GameModes: file not found: %s" % path)
		return []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var error := validate(data)
	if error != "":
		push_error("GameModes: %s: %s" % [path, error])
		return []
	return available(data)
