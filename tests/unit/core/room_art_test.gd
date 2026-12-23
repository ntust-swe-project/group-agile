## Room backgrounds of story 010: every room of the data file has one, it is
## muted enough for the markers, and a room without one still draws.
extends GdUnitTestSuite

const StationView := preload("res://src/ui/station_view.gd")
const CrisisMarkers := preload("res://src/ui/crisis_markers.gd")
const AutoRepairMarkers := preload("res://src/ui/auto_repair_markers.gd")
## Pixels are read on this grid, enough to judge a whole picture.
const SAMPLE_SIZE := Vector2i(100, 46)
## Share of the pixels that must stay under the limits; small lamps may exceed them.
const SHARE := 0.95


func _map(room_id: StringName) -> StationMap:
	var map := StationMap.new()
	var data := StationMap.load_data().duplicate(true)
	if room_id != &"":
		data["rooms"] = [{"id": String(room_id), "name": "Annex", "color": "#9a9a9a", "pos": [380, 290]}]
		data["connections"] = []
		data["dorm_id"] = String(room_id)
		data["start_room"] = String(room_id)
	map.setup(data)
	return map


# Value that [constant SHARE] of the tinted pixels stay under, by [param measure].
func _high(texture: Texture2D, measure: Callable) -> float:
	var image := texture.get_image()
	if image.is_compressed():
		image.decompress()
	image.resize(SAMPLE_SIZE.x, SAMPLE_SIZE.y, Image.INTERPOLATE_BILINEAR)
	var values: Array[float] = []
	for y in SAMPLE_SIZE.y:
		for x in SAMPLE_SIZE.x:
			values.append(measure.call(image.get_pixel(x, y) * StationView.ROOM_ART_TINT))
	values.sort()
	return values[int(values.size() * SHARE)]


func _chroma(color: Color) -> float:
	return maxf(color.r, maxf(color.g, color.b)) - minf(color.r, minf(color.g, color.b))


func test_every_room_has_a_background_of_the_room_shape() -> void:
	for id in _map(&"").room_ids:
		assert_bool(StationView.ROOM_ART.has(id)).override_failure_message("no background for %s" % id).is_true()
		var size: Vector2 = StationView.ROOM_ART[id].get_size()
		assert_float(size.aspect()).is_equal_approx(StationView.ROOM_SIZE.aspect(), 0.01)


func test_backgrounds_are_darker_and_greyer_than_every_marker() -> void:
	var markers: Array = CrisisMarkers.COLORS.values() + [AutoRepairMarkers.COLOR]
	var darkest := 1.0
	var greyest := 1.0
	for color: Color in markers:
		darkest = minf(darkest, color.get_luminance())
		greyest = minf(greyest, _chroma(color))
	for id: StringName in StationView.ROOM_ART:
		var texture: Texture2D = StationView.ROOM_ART[id]
		assert_float(_high(texture, func(c: Color) -> float: return c.get_luminance())).override_failure_message("%s is too bright" % id).is_less(darkest)
		assert_float(_high(texture, _chroma)).override_failure_message("%s is too colourful" % id).is_less(greyest / 3.0)


func test_room_without_a_background_still_draws() -> void:
	assert_bool(StationView.ROOM_ART.has(&"annex")).is_false()
	var view: Control = auto_free(StationView.new())
	view.map = _map(&"annex")
	add_child(view)
	var drawn := [false]
	view.draw.connect(func() -> void: drawn[0] = true)
	await await_idle_frame()
	await await_idle_frame()
	assert_bool(drawn[0]).is_true()
	assert_bool(view.is_inside_tree()).is_true()
