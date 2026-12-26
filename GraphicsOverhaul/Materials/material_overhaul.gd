extends Node
## Experimental PBR materials for the buildings of World3D: scanned roughness, shading of the seams, metal and slow stains.
## The models keep their shapes, UVs and painted vertex colors. Every building shares one material per surface kind.
## Removing the node gives the models their own materials back.
##
## var materials := MaterialOverhaul.attach(view)

const MaterialOverhaul = preload("res://GraphicsOverhaul/Materials/material_overhaul.gd")
const FOLDER := "res://GraphicsOverhaul/Materials/textures/%s_%s.jpg"
const STAINS = preload("res://GraphicsOverhaul/Materials/textures/stains.jpg")
const MOSSY_STAINS = preload("res://GraphicsOverhaul/Materials/textures/stains_moss.jpg")
const MOSSY := ["stone", "masonry", "thatch", "timber"]
## Strength of the relief, of the shaded seams, and the roughness of a soaked surface as a share of the dry one.
const SURFACES := {
	"timber": [1.15, 0.15, 0.62], "stone": [1.1, 0.15, 0.55], "masonry": [1.25, 0.25, 0.55],
	"plaster": [0.9, 0.10, 0.80], "thatch": [1.2, 0.20, 0.80], "metal": [1.0, 0.0, 0.75],
}
# Size of the stains in metres, and how much darker rain makes a wall.
const STAIN_SIZE := 5.5
# The stain maps average to this value in sRGB. The paint is lifted by as much, so walls do not get darker.
const STAIN_LEVEL := 0.82
const WET_TONE := 0.87
# New buildings appear rarely, so looking for them a few times a second is enough.
const SEARCH_SECONDS := 0.25

var enabled := true:
	set(value):
		if enabled == value:
			return
		enabled = value
		if enabled:
			_dress()
		else:
			_undress()

var _view: Node3D
var _materials: Dictionary[String, StandardMaterial3D] = {}
var _wet := -1.0
var _until_search := 0.0

static func attach(view: Node3D) -> Node:
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		return null
	var node := MaterialOverhaul.new()
	node.name = "MaterialOverhaul"
	node._view = view
	node.process_priority = view.process_priority + 90
	view.add_child(node)
	node._dress()
	return node

## The material of one kind of surface, also for models outside the world, or null when the kind has none.
func material_for(own: Material) -> Material:
	if not own is StandardMaterial3D or not SURFACES.has(own.resource_name):
		return null
	var kind: String = own.resource_name
	if not _materials.has(kind):
		_materials[kind] = _build(kind, own)
	return _materials[kind]

func _exit_tree() -> void:
	if enabled:
		_undress()

func _process(delta: float) -> void:
	if not enabled:
		return
	_soak(_view.weather.wet)
	_until_search -= delta
	if _until_search <= 0.0:
		_until_search = SEARCH_SECONDS
		_dress()

static func _build(kind: String, own: StandardMaterial3D) -> StandardMaterial3D:
	var look: Array = SURFACES[kind]
	# A copy of the game material, so that vertex colors and texture settings stay the same.
	var material := own.duplicate() as StandardMaterial3D
	if ResourceLoader.exists(FOLDER % [kind, "grain"]):
		material.albedo_texture = load(FOLDER % [kind, "grain"])
		material.normal_texture = load(FOLDER % [kind, "normal"])
	var maps: Texture2D = load(FOLDER % [kind, "orm"])
	material.normal_scale = look[0]
	material.roughness = 1.0
	material.roughness_texture = maps
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	if look[1] > 0.0:
		material.ao_enabled = true
		material.ao_texture = maps
		material.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		material.ao_light_affect = look[1]
	if kind == "metal":
		material.metallic = 1.0
		material.metallic_texture = maps
		material.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	else:
		material.detail_enabled = true
		material.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		material.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
		material.detail_albedo = MOSSY_STAINS if kind in MOSSY else STAINS
		material.uv2_triplanar = true
		material.uv2_world_triplanar = true
		material.uv2_scale = Vector3.ONE / STAIN_SIZE
	return material

## Wet walls are darker and shine more.
func _soak(wet: float) -> void:
	if absf(wet - _wet) < 0.01:
		return
	_wet = wet
	for kind: String in _materials:
		var material := _materials[kind]
		material.roughness = lerpf(1.0, SURFACES[kind][2], wet)
		if kind != "metal":
			var tone := lerpf(1.0, WET_TONE, wet) / STAIN_LEVEL
			material.albedo_color = Color(tone, tone, tone)

func _buildings() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for entity: Dictionary in _view._entities.values():
		if entity.group == "buildings" and is_instance_valid(entity.get("visual")):
			found.append(entity)
	return found

func _dress() -> void:
	if _view == null:
		return
	var known := _materials.size()
	for entity in _buildings():
		dress(entity.visual)
	for holder: Variant in _view.yard_things.holders.values():
		if is_instance_valid(holder):
			dress(holder)
	if _materials.size() > known:
		_wet = -1.0

## Puts the new materials on every surface that has none of its own.
func dress(model: Node) -> void:
	for visual in _parts(model):
		for surface in visual.mesh.get_surface_count():
			# A house that fades in front of the hero wears a transparent copy for a while. Leave it alone.
			if visual.get_surface_override_material(surface) != null:
				continue
			var fresh := material_for(visual.mesh.surface_get_material(surface))
			if fresh != null:
				visual.set_surface_override_material(surface, fresh)

func _undress() -> void:
	if not is_instance_valid(_view):
		return
	for holder: Variant in _view.yard_things.holders.values():
		if is_instance_valid(holder):
			_strip(holder)
	for entity in _buildings():
		_strip(entity.visual)
		# The fade remembers what to put back. It must not bring the new material back later.
		var fade: Object = entity.get("fade")
		if fade != null:
			for entry: Dictionary in fade._materials:
				if _is_fresh(entry.original):
					entry.original = null

func _strip(model: Node) -> void:
	for visual in _parts(model):
		for surface in visual.mesh.get_surface_count():
			if _is_fresh(visual.get_surface_override_material(surface)):
				visual.set_surface_override_material(surface, null)

func _is_fresh(material: Material) -> bool:
	return material is StandardMaterial3D and _materials.get(material.resource_name) == material

static func _parts(model: Node) -> Array[MeshInstance3D]:
	var parts: Array[MeshInstance3D] = []
	if model is MeshInstance3D and model.mesh != null:
		parts.append(model)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.mesh != null:
			parts.append(part)
	return parts
