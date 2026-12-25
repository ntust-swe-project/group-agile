## The `Station` node of Main (story 002): owns the room graph and shows it.
##
## The view is read-only. `colonists` is injected by Main (see main.gd
## INJECTIONS), so it is only usable after _ready; it is handed to the view
## on the first frame.
extends Node

const STATION_VIEW := preload("res://src/ui/station_view.tscn")

## Room graph loaded from the station data file.
var map: StationMap
## Set by Main before the first frame.
var colonists: Node
## The StationOps node (priority room, seals, room effects); set by Main. Optional.
var ops: Node
## The Colony node (machines in the rooms); set by Main in Colony mode only.
var colony: Colony

var _view: Control


func _ready() -> void:
	map = StationMap.new()
	map.setup(StationMap.load_data())
	_view = STATION_VIEW.instantiate()
	add_child(_view)
	# Orders can be given in a pause, so the view must show them then.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_view.map = map


func _process(_delta: float) -> void:
	_view.colonists = colonists
	_view.colony = colony if colony != null and not colony.config.is_empty() else null
	# A broken data file leaves StationOps without a panel; the view then keeps its
	# own colonist text rows.
	_view.ops = ops if ops != null and not ops.config.is_empty() else null
