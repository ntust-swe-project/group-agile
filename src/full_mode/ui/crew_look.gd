## Which sheet, portrait and colours a crew member has (issue #52).
##
## Pure and static. The first three have their own art; a newcomer reuses one of
## those with other colours, as `sprite` and `hue` of the data file say.
class_name FullCrewLook
extends RefCounted

const PORTRAITS: Array[Texture2D] = [
	preload("res://assets/art/portraits/ava.webp"),
	preload("res://assets/art/portraits/ben.webp"),
	preload("res://assets/art/portraits/cleo.webp"),
]
const HUE_SHIFT := preload("res://src/full_mode/ui/hue_shift.gdshader")


## Sheet number of the person at [param index] with data [param person].
static func sprite_index(index: int, person: Dictionary) -> int:
	return int(person.get("sprite", index)) % PORTRAITS.size()


## Material that recolours [param person], or null for someone with own art. A
## portrait keeps its grey backdrop.
static func material(person: Dictionary, is_portrait: bool = false) -> ShaderMaterial:
	if not person.has("hue"):
		return null
	var made := ShaderMaterial.new()
	made.shader = HUE_SHIFT
	made.set_shader_parameter("hue", person["hue"])
	made.set_shader_parameter("keep_backdrop", 1.0 if is_portrait else 0.0)
	return made


## Adds the portrait of [param person] to [param parent] in [param rect].
static func add_portrait(parent: Node, rect: Rect2, index: int, person: Dictionary) -> TextureRect:
	var made := TextureRect.new()
	made.texture = PORTRAITS[sprite_index(index, person)]
	made.material = material(person, true)
	# Mirrored too, so two people from one picture do not look like twins.
	made.flip_h = person.has("hue")
	made.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	made.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(made)
	made.position = rect.position
	made.size = rect.size
	made.custom_minimum_size = rect.size
	return made
