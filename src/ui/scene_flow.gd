## Moves between the start menu and a run (story 012): start a mode, play it
## again, go back to the menu.
##
## Every move loads the target scene from its file, so nothing of the last run is
## left. The menu, the pause menu and the result screen all go through here.
class_name SceneFlow
extends RefCounted

## The start menu, the first scene of the game.
const MENU_SCENE := "res://src/ui/start_menu.tscn"

## Scene of the mode being played. The default is for a game scene that was
## opened directly from the editor, without the menu.
static var game_scene := "res://src/main.tscn"
## Swaps the running scene: takes a scene path, returns an [enum Error]. Empty
## means the real scene tree; tests set their own, because a real change would
## replace the test runner.
static var changer := Callable()


## Starts a new run of the mode whose scene is [param scene_path].
static func start(tree: SceneTree, scene_path: String) -> void:
	game_scene = scene_path
	_go_to(tree, scene_path)


## Starts a new run of the mode that was just played.
static func play_again(tree: SceneTree) -> void:
	_go_to(tree, game_scene)


## Leaves the run and shows the start menu.
static func to_menu(tree: SceneTree) -> void:
	_go_to(tree, MENU_SCENE)


static func _go_to(tree: SceneTree, scene_path: String) -> void:
	# The pause menu leaves the tree paused, and pausing outlives a scene change.
	tree.paused = false
	var change := changer if changer.is_valid() else tree.change_scene_to_file
	var error: Error = change.call(scene_path)
	if error != OK:
		push_error("SceneFlow: cannot open %s (%s)" % [scene_path, error_string(error)])
