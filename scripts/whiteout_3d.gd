extends MeshInstance3D
## The white of the black winter. Snow in the air hides everything beyond a few steps around the middle of the picture,
## except for the glow of fires and the eyes of wolves. The shader covers the picture, see art/nature/whiteout.gdshader.

const SHADER = preload("res://art/nature/whiteout.gdshader")
const FIELDS = preload("res://art/valley_fields.png")
## Over the world, its water and its smoke, but below the flakes near the camera.
const PRIORITY := 90
## Share of the sunlight that the blizzard swallows.
const GLOOM := 0.55
const MOST_FIRES := 12
const FIRE_REACH := {"campfire": 3.2, "bonfire": 4.6, "torch": 2.2}
## A fire fades between these distances, so that far camps do not shine through the storm.
const FIRE_RANGE := Vector2(9.0, 20.0)
const SEARCH_SECONDS := 0.4
## The pattern of the snow repeats after this many cells.
const LOOP := 400.0
## Cells a second that the white drifts in the strongest wind.
const PACE := 9.0
## The middle between the eyes in the measures of the wolf model, and the size of the card with both.
const EYES := Vector3(0.0, 0.92, 0.68)
const EYE_SIZE := Vector2(0.50, 0.20)

var calm := false
var _material := ShaderMaterial.new()
var _eyes := ShaderMaterial.new()
var _travelled := Vector2.ZERO
var _until_search := 0.0

func _init() -> void:
	name = "Whiteout"
	top_level = true
	visible = false
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	mesh = quad
	custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material.shader = SHADER
	_material.render_priority = PRIORITY
	_material.set_shader_parameter(&"fields", FIELDS)
	material_override = _material
	_eyes.shader = preload("res://art/nature/wolf_eyes.gdshader")
	_eyes.render_priority = PRIORITY + 1

## strength: the long blizzard from 0 to 1. day: 0 at night, 1 at noon.
func advance(delta: float, strength: float, day: float, center: Vector2, wind: Vector2, entities: Dictionary) -> void:
	visible = strength > 0.0
	if not visible:
		_until_search = 0.0
		return
	if not calm:
		_travelled += wind * PACE * delta
		_travelled = Vector2(fposmod(_travelled.x, LOOP), fposmod(_travelled.y, LOOP))
	_material.set_shader_parameter(&"strength", strength)
	_material.set_shader_parameter(&"day", day)
	_material.set_shader_parameter(&"center", center)
	_material.set_shader_parameter(&"travelled", _travelled)
	if wind.length() > 0.05:
		_material.set_shader_parameter(&"way", wind.normalized())
	_eyes.set_shader_parameter(&"strength", strength)
	_until_search -= delta
	if _until_search <= 0.0:
		_until_search = SEARCH_SECONDS
		_find_fires(center, entities)
		_open_eyes(entities)

## The nearest burning fires, as place, reach and brightness.
func _find_fires(center: Vector2, entities: Dictionary) -> void:
	var fires: Array[Vector4] = []
	var levels: Dictionary[Vector4, float] = {}
	for entity: Dictionary in entities.values():
		var fire: Variant = entity.get("fire")
		if not is_instance_valid(fire) or not fire.visible:
			continue
		var at := Vector2(entity.node.position.x, entity.node.position.z)
		var shine := 1.0 - smoothstep(FIRE_RANGE.x, FIRE_RANGE.y, at.distance_to(center))
		if shine > 0.0:
			var place := Vector4(at.x, at.y, FIRE_REACH.get(entity.spec, FIRE_REACH.torch), shine)
			fires.append(place)
			levels[place] = entity.node.position.y
	fires.sort_custom(func(a: Vector4, b: Vector4) -> bool:
		return Vector2(a.x, a.y).distance_squared_to(center) < Vector2(b.x, b.y).distance_squared_to(center))
	var count := mini(fires.size(), MOST_FIRES)
	fires.resize(MOST_FIRES)
	var heights := PackedFloat32Array()
	for place in fires:
		heights.append(levels.get(place, 0.0))
	_material.set_shader_parameter(&"fires", PackedVector4Array(fires))
	_material.set_shader_parameter(&"fire_levels", heights)
	_material.set_shader_parameter(&"fire_count", count)

## The eyes of a wolf shine through the snow before anybody sees the wolf itself.
func _open_eyes(entities: Dictionary) -> void:
	for entity: Dictionary in entities.values():
		if entity.get("spec") != "wolf" or entity.has("storm_eyes"):
			continue
		var head: Node3D = entity.visual.find_child("Head", true, false)
		if head == null:
			continue
		var pair := MeshInstance3D.new()
		var card := QuadMesh.new()
		card.size = EYE_SIZE
		pair.mesh = card
		pair.material_override = _eyes
		pair.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pair.position = EYES - head.position
		head.add_child(pair)
		entity.storm_eyes = pair
