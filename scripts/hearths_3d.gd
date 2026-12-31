extends RefCounted
## Signs of life in a village: smoke over the chimneys, windows that light up at dusk and living flames.
## The video card moves the smoke and the flames. The script only follows the time of day and the settings.

const SMOKE_SHADER = preload("res://art/nature/smoke.gdshader")
const HeldItem = preload("res://scripts/held_item_3d.gd")
const FLAME_SHADER = preload("res://art/nature/flame.gdshader")
const PUFFS := 14
## Mouths of the chimneys in the measures of the models. They follow k.chimney(...) in art/forge/village.py.
const CHIMNEYS := {
	"house": [Vector3(0.20, 1.62, -0.20)],
	"workshop": [Vector3(-0.22, 1.70, -0.18)],
	"hut": [Vector3(-0.16, 1.72, -0.55)],
	"infirmary": [Vector3(-0.18, 1.62, -0.22)],
	"weavery": [Vector3(0.22, 1.70, -0.22)],
	"sawmill": [Vector3(-0.70, 1.50, -0.20)],
	"smithy": [Vector3(0.40, 1.76, -0.22)],
	"smelter": [Vector3(0.42, 1.72, -0.12)],
	"bakery": [Vector3(0.62, 1.72, -0.24)],
	"stone_house": [Vector3(-0.62, 1.78, -0.32), Vector3(0.66, 1.70, -0.40)],
	"town_hall": [Vector3(-0.66, 1.62, -0.42)],
	"tavern": [Vector3(-0.55, 1.80, -0.45), Vector3(0.70, 1.70, -0.40)],
}
## A forge and an oven smoke more than a home.
const HEAVY := {"smithy": 1.5, "smelter": 1.5, "bakery": 1.3, "campfire": 0.55, "bonfire": 0.8}
## Width and height of the flame.
const FLAMES := {"campfire": Vector2(0.54, 0.52), "bonfire": Vector2(0.74, 0.72), "torch": Vector2(0.21, 0.30)}
## Their glow is a fire and not a window, so it burns by day too.
const FURNACES := ["smithy", "smelter", "bakery"]
const LAMP_COLOR := Color("ffa95c")
const LAMP_RANGE := 2.6
const LAMP_HEIGHT := 0.34
const LAMP_FADE := 26.0
const GLASS_BY_DAY := Color(0.10, 0.17, 0.42)
const GLOW_BY_DAY := 0.03
const GLOW_AT_NIGHT := 1.15

var _smoke := ShaderMaterial.new()
var _soot := ShaderMaterial.new()
var _flame := ShaderMaterial.new()
## Flames of a hearth stand before their own logs.
var _hearth := ShaderMaterial.new()
## Flames of a fire that covers the ground. They overlap, so each one is fainter.
var _sheet := ShaderMaterial.new()
var _puffs: ArrayMesh
var _card := QuadMesh.new()
## Window materials with their own color and glow. All houses of a kind share one.
var _windows: Dictionary[BaseMaterial3D, Array] = {}
var _lamps_wanted := false
var _low := false
var _calm := false
var _dusk := -1.0

func setup(terrain: Node3D, lamps: bool) -> void:
	_lamps_wanted = lamps
	_smoke.shader = SMOKE_SHADER
	_soot.shader = SMOKE_SHADER
	_soot.set_shader_parameter(&"soot", 1.0)
	_soot.set_shader_parameter(&"strength", 1.35)
	_flame.shader = FLAME_SHADER
	HeldItem.flame = _flame
	_hearth.shader = FLAME_SHADER
	_hearth.set_shader_parameter(&"forward", 0.32)
	_sheet.shader = FLAME_SHADER
	_sheet.set_shader_parameter(&"strength", 0.42)
	terrain.add_surface(_smoke)
	terrain.add_surface(_soot)
	terrain.add_surface(_flame)
	terrain.add_surface(_hearth)
	terrain.add_surface(_sheet)
	_puffs = _queue_of_puffs()
	_card.size = Vector2.ONE
	_card.center_offset = Vector3(0.0, 0.5, 0.0)
	# The shader bends the card toward the camera, beyond the box of the mesh.
	_card.custom_aabb = AABB(Vector3(-2.0, -0.2, -2.0), Vector3(4.0, 1.8, 4.0))

func preferences(low: bool, calm: bool, entities: Dictionary) -> void:
	_low = low
	_calm = calm
	HeldItem.calm = calm
	_flame.set_shader_parameter(&"pace", 0.0 if calm else 1.0)
	_hearth.set_shader_parameter(&"pace", 0.0 if calm else 1.0)
	_sheet.set_shader_parameter(&"pace", 0.0 if calm else 1.0)
	_dusk = -1.0
	for entity: Dictionary in entities.values():
		for plume: MeshInstance3D in entity.get("smoke", []):
			plume.visible = _smokes()

## Adds smoke, a flame and a lamp to a finished building.
func furnish(entity: Dictionary) -> void:
	var spec: String = entity.spec
	var stand := _stand(entity)
	var visual: Node3D = entity.visual
	var holder: Node3D = entity.node
	var plumes: Array[MeshInstance3D] = []
	for mouth: Vector3 in CHIMNEYS.get(spec, []):
		plumes.append(_plume(holder, stand * mouth, HEAVY.get(spec, 1.0)))
	if FLAMES.has(spec):
		_ignite(entity)
		if spec != "torch":
			plumes.append(_plume(holder, Vector3.UP * FLAMES[spec].y * 0.85, HEAVY[spec]))
	if not plumes.is_empty():
		entity.smoke = plumes
	if FLAMES.has(spec) or entity.group != "buildings":
		return
	var lit := _find_windows(visual, spec)
	if lit and _lamps_wanted and CHIMNEYS.has(spec):
		var lamp := OmniLight3D.new()
		lamp.name = "WindowLight"
		lamp.light_color = LAMP_COLOR
		# A larger house lights more of the yard.
		lamp.omni_range = maxf(LAMP_RANGE, float(entity.extent.y))
		lamp.omni_attenuation = 1.5
		lamp.light_specular = 0.1
		lamp.light_volumetric_fog_energy = 0.5
		lamp.shadow_enabled = false
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = LAMP_FADE
		lamp.distance_fade_length = 6.0
		# The front of every model looks along +Z. The lamp hangs before it and lights the yard.
		lamp.position = Vector3(0.0, LAMP_HEIGHT * float(entity.extent.y), float(entity.extent.z) * 0.5 + 0.32)
		if int(roundf(holder.rotation.y / (PI * 0.5))) % 2 != 0:
			lamp.position.z = float(entity.extent.x) * 0.5 + 0.32
		lamp.visible = false
		holder.add_child(lamp)
		entity.lamp = lamp
	_dusk = -1.0

## day: 0 at night, 1 at noon.
func update(day: float, cloud: float, entities: Dictionary, fog: RefCounted) -> void:
	HeldItem.day = day
	var dusk := clampf(1.0 - smoothstep(0.28, 0.62, day) + 0.30 * cloud, 0.0, 1.0)
	if not is_equal_approx(dusk, _dusk):
		_dusk = dusk
		for material: BaseMaterial3D in _windows:
			var own: Array = _windows[material]
			material.albedo_color = own[0] * GLASS_BY_DAY.lerp(Color.WHITE, dusk)
			material.emission_energy_multiplier = own[1] * lerpf(GLOW_BY_DAY, GLOW_AT_NIGHT, dusk)
	_smoke.set_shader_parameter(&"strength", lerpf(1.0, 0.7, dusk))
	_smoke.set_shader_parameter(&"night", dusk)
	_soot.set_shader_parameter(&"night", dusk)
	for entity: Dictionary in entities.values():
		var lamp: OmniLight3D = entity.get("lamp")
		if lamp == null:
			continue
		# Nobody knows whether a light burns in a house that is out of sight.
		lamp.visible = dusk > 0.02 and not _low and fog.is_visible(Vector2i(entity.target.round()))
		lamp.light_energy = 1.5 * dusk

func _smokes() -> bool:
	return not _low and not _calm

func _plume(holder: Node3D, at: Vector3, amount: float) -> MeshInstance3D:
	var plume := MeshInstance3D.new()
	plume.name = "Smoke"
	plume.mesh = _puffs
	plume.material_override = _smoke
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plume.position = at
	plume.scale = Vector3.ONE * amount
	plume.visible = _smokes()
	holder.add_child(plume)
	return plume

## Where the model stands once it has risen out of the ground.
static func _stand(entity: Dictionary) -> Transform3D:
	var stand: Transform3D = entity.visual.transform
	stand.origin.y = float(entity.get("rest_y", stand.origin.y))
	return stand

func _ignite(entity: Dictionary) -> void:
	var embers: Node3D = entity.visual.find_child("Embers", true, false)
	if embers == null:
		return
	var at := _stand(entity) * embers.position
	# The clip of the model moves this node, so its mesh is hidden and not the node.
	for part in embers.find_children("*", "GeometryInstance3D", true, false) + [embers]:
		if part is GeometryInstance3D:
			part.transparency = 1.0
			part.layers = 0
	var size: Vector2 = FLAMES[entity.spec]
	var flame := MeshInstance3D.new()
	flame.name = "Flame"
	flame.mesh = _card
	flame.material_override = _hearth
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.position = at - Vector3.UP * 0.03
	flame.scale = Vector3(size.x, size.y, size.x)
	entity.node.add_child(flame)
	entity.flame = flame

## A flame and smoke of a burning tree or house, in the measures of the holder.
func blaze(holder: Node3D, at: Vector3, size: Vector2, sheet := false) -> MeshInstance3D:
	var flame := MeshInstance3D.new()
	flame.name = "Blaze"
	flame.mesh = _card
	flame.material_override = _sheet if sheet else _flame
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.position = at
	flame.scale = Vector3(size.x, size.y, size.x)
	holder.add_child(flame)
	return flame

func smolder(holder: Node3D, at: Vector3, amount: float) -> MeshInstance3D:
	var plume := _plume(holder, at, amount)
	plume.material_override = _soot
	return plume

func _find_windows(visual: Node3D, spec: String) -> bool:
	var found := false
	for part: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false) + ([visual] if visual is MeshInstance3D else []):
		if part.mesh == null:
			continue
		for surface in part.mesh.get_surface_count():
			var material := part.mesh.surface_get_material(surface) as BaseMaterial3D
			if material == null or material.resource_name != "light":
				continue
			found = true
			if spec not in FURNACES and not _windows.has(material):
				_windows[material] = [material.albedo_color, material.emission_energy_multiplier]
	return found

static func _queue_of_puffs() -> ArrayMesh:
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	var corners := PackedVector2Array()
	var order := PackedInt32Array()
	for puff in PUFFS:
		var first := points.size()
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			points.append(Vector3(corner.x * 2.0 - 1.0, 1.0 - corner.y * 2.0, 0.0))
			corners.append(corner)
			colors.append(Color(float(puff) / PUFFS, fposmod(puff * 0.618034, 1.0), 0.0))
		order.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = corners
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(-5.6, -0.2, -5.6), Vector3(11.2, 3.1, 11.2))
	return mesh
