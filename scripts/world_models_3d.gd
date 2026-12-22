extends RefCounted

const Animals = preload("res://art/models/medieval_animals.gd")
const Motion = preload("res://scripts/asset_motion_3d.gd")
const Catalogue = preload("res://data/asset_catalog_3d.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Canopy = preload("res://art/ash/canopy.gdshader")
const Matter = preload("res://art/nature/matter.gdshader")
const LEAVES = preload("res://art/nature/leaf_fields.png")
const FIELDS = preload("res://art/valley_fields.png")
const ASH_BUILDING_PATH := "res://art/ash/buildings/%s.glb"
const ASH_NATURE_PATH := "res://art/ash/nature/%s.glb"
const ASH_LOOT_PATH := "res://art/ash/loot/%s.glb"
const NATURE_PROPS := ["pine", "spruce", "birch", "tree", "stump", "banner", "old_camp", "ruins", "old_mine"]
const FOREST_TREES := ["pine", "spruce", "tree", "birch", "pine", "spruce"]

# Leaf color for trees whose crowns get individual leaves.
const CROWNS := {
	"pine": Color(2.10, 1.38, 1.05), "spruce": Color(1.75, 1.30, 1.15),
	"tree": Color(0.98, 0.84, 0.95), "birch": Color(0.68, 0.72, 1.0),
}
const CONIFERS := ["pine", "spruce"]
# Paint, desaturation, moss and gloss for the solid parts of nature models.
const MATTER := {
	"clay": [Color(0.88, 0.80, 0.70), 0.52, 0.0, 0.25],
	"branch": [Color(0.62, 0.66, 0.70), 0.42, 0.25, 0.0],
	"ore_deposit": [Color(1.0, 0.92, 0.86), 0.42, 0.10, 0.45],
	"rock": [Color(1.0, 1.0, 0.98), 0.12, 0.75, 0.0],
	"stone": [Color(1.35, 1.32, 1.25), 0.10, 0.20, 0.0],
	"birch": [Color(0.84, 0.84, 0.88), 0.25, 0.0, 0.0],
	"tree": [Color(1.25, 1.25, 1.25), 0.25, 0.4, 0.0],
	"pine": [Color(1.55, 1.50, 1.45), 0.20, 0.3, 0.0],
	"spruce": [Color(1.45, 1.45, 1.45), 0.25, 0.4, 0.0],
}

# Snow must not hide what the player looks for on the ground.
const SNOW_FREE := ["clay", "branch", "stone", "ore_deposit"]

const RESOURCES := {
	"stone": "rock", "branch": "branch", "loose_stone": "stone", "fiber": "grass_tuft",
	"reed": "reed", "clay": "clay", "iron_ore": "ore_deposit", "cotton": "cotton_bush",
	"seeds": "wheat", "herbs": "herbs",
}
const BUILDINGS := {
	"campfire": "campfire", "shelter": "tent", "settlement_center": "town_hall",
	"house": "house", "builder_hut": "workshop", "chest": "chest", "well": "well",
	"washhouse": "hut", "player_house": "stone_house", "watchtower": "watchtower",
	"bonfire": "bonfire", "carpenter": "sawmill", "smith": "smithy", "warehouse": "warehouse",
	"kitchen": "bakery", "herbalist": "infirmary", "tailor": "weavery", "crematorium": "smelter",
	"trader": "market", "garden": "field", "pen": "coop", "tavern": "tavern", "church": "temple",
	"floor_torch": "torch", "warning_sign": "warning_sign", "wood_fence": "palisade", "stone_fence": "stone_wall",
}
const RESIDENTS := {
	"idle": "worker", "lumberjack": "worker", "builder": "builder", "guard": "guard",
	"miner": "miner", "hunter": "hunter", "farmer": "farmer", "smith": "smith",
	"cook": "cook", "medic": "medic", "merchant": "merchant", "fisher": "fisher",
}
const ITEM_SUBSTITUTES := {
	"fiber": "reed", "rope": "reed", "plank": "wood", "iron_ore": "ore", "iron_pickaxe": "pickaxe",
	"iron_shovel": "shovel", "iron_sword": "stone_sword", "iron_knife": "stone_knife", "iron_shield": "shield",
	"cotton": "wool", "cloth": "fabric", "clothing": "fabric", "padded_clothing": "fabric",
	"animal_fat": "fat", "seeds": "wheat", "nails": "metal_fasteners", "metal_parts": "metal_fasteners",
	"remedy": "medicine", "eggs": "eggs", "camp_meal": "bread", "meal": "bread",
	"raw_meat": "meat", "roast_meat": "meat", "pig_hide": "leather", "chicken_skin": "leather",
	"feather": "feather", "leather_clothing": "leather",
}
const TEMPORARY_MODELS := [
	"chest", "torch", "warning_sign", "captive_cage", "grass_tuft", "cotton_bush",
	"ore_deposit", "fat", "eggs", "feather", "metal_fasteners", "parcel", "death_backpack",
]
const ANIMAL_SCALE := {"pig": 0.5, "chicken": 0.4}
const PIG_LEGS: Array[Vector3] = [
	Vector3(-0.25, 0.18, 0.30), Vector3(0.25, 0.18, 0.30),
	Vector3(-0.25, 0.18, -0.49), Vector3(0.25, 0.18, -0.49),
]
const CHICKEN_LEGS: Array[Vector3] = [Vector3(-0.09, 0.11, 0.02), Vector3(0.09, 0.11, 0.02)]

var _scenes: Dictionary = {}
var _meshes: Dictionary = {}
var _animal_meshes: Dictionary = {}
var _animal_clips: Dictionary = {}
var _nature_materials: Dictionary = {}
var _wet := 0.0
var _snow := 0.0
var _calm := false
var _low := false
var _cube := BoxMesh.new()
var _orb := SphereMesh.new()
var _paint := StandardMaterial3D.new()

func _init() -> void:
	_orb.radial_segments = 8
	_orb.rings = 3
	_paint.vertex_color_use_as_albedo = true
	_paint.roughness = 0.88

func set_low_detail(low: bool) -> void:
	if _low == low:
		return
	_low = low
	for material: ShaderMaterial in _nature_materials.values():
		_update_nature(material)

func climate(wet: float, snow: float, calm: bool) -> void:
	if _wet == wet and _snow == snow and _calm == calm:
		return
	_wet = wet
	_snow = snow
	_calm = calm
	for material: ShaderMaterial in _nature_materials.values():
		_update_nature(material)

func _update_nature(material: ShaderMaterial) -> void:
	material.set_shader_parameter(&"rain", _wet)
	material.set_shader_parameter(&"snow", _snow)
	if material.shader == Canopy:
		material.set_shader_parameter(&"wind", 0.0 if _calm else 1.0)
		material.set_shader_parameter(&"detail", not _low)

func _apply_nature(model: Node3D, id: String) -> void:
	for part in model.find_children("*", "MeshInstance3D", true, false) + [model]:
		var visual := part as MeshInstance3D
		if visual == null or visual.mesh == null:
			continue
		for surface in visual.mesh.get_surface_count():
			var source := visual.mesh.surface_get_material(surface) as StandardMaterial3D
			if source == null or source.albedo_texture == null:
				continue
			if not _nature_materials.has(source):
				var material: ShaderMaterial
				if source.resource_name == "foliage":
					material = _foliage(id, visual.mesh, surface)
				elif source.resource_name == "base" or id == "ore_deposit":
					material = _matter(id)
				else:
					continue
				material.set_shader_parameter(&"grain_tex", source.albedo_texture)
				_update_nature(material)
				_nature_materials[source] = material
			visual.set_surface_override_material(surface, _nature_materials[source])

func _foliage(id: String, mesh: Mesh, surface: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = Canopy
	if CROWNS.has(id):
		var points: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		var bounds := AABB(points[0], Vector3.ZERO)
		for point in points:
			bounds = bounds.expand(point)
		var tint: Color = CROWNS[id]
		material.set_shader_parameter(&"crown", 1.0)
		material.set_shader_parameter(&"needles", id in CONIFERS)
		material.set_shader_parameter(&"leaf_tex", LEAVES)
		material.set_shader_parameter(&"crown_center", bounds.get_center())
		material.set_shader_parameter(&"crown_extent", bounds.size * 0.5)
		material.set_shader_parameter(&"leaf_tint", Vector3(tint.r, tint.g, tint.b))
	return material

func _matter(id: String) -> ShaderMaterial:
	var look: Array = MATTER.get(id, [Color.WHITE, 0.0, 0.2, 0.0])
	var paint: Color = look[0]
	var material := ShaderMaterial.new()
	material.shader = Matter
	material.set_shader_parameter(&"fields", FIELDS)
	material.set_shader_parameter(&"paint", Vector3(paint.r, paint.g, paint.b))
	material.set_shader_parameter(&"fade", look[1])
	material.set_shader_parameter(&"moss", look[2])
	material.set_shader_parameter(&"gloss", look[3])
	if id in SNOW_FREE:
		material.set_shader_parameter(&"snow_cover", 0.32)
	return material

# Every tree keeps its own size. Picking and movement still use the cell.
static func tree_growth(cell: Vector2i) -> float:
	return 0.86 + 0.36 * float(posmod(hash([cell, "growth"]), 1000)) / 999.0

func _ash_scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path) as PackedScene if ResourceLoader.exists(path, "PackedScene") else null
	return _scenes[path]

func instantiate_model(id: String, animated := false) -> Node3D:
	if id in ["pig", "chicken"]:
		return animal_model(id)
	var nature := id in NATURE_PROPS or RESOURCES.find_key(id) != null
	var art_path := ASH_BUILDING_PATH % id
	if id.begins_with("loot_"):
		art_path = ASH_LOOT_PATH % id.trim_prefix("loot_")
	elif nature:
		art_path = ASH_NATURE_PATH % id
	var ash_scene := _ash_scene(art_path)
	if ash_scene != null:
		var model := ash_scene.instantiate() as Node3D
		if nature:
			_apply_nature(model, id)
		return model
	if id in TEMPORARY_MODELS:
		return _temporary_model(id)
	var key := str(int(animated)) + ":" + id
	if not _scenes.has(key):
		var fallback := "campfire" if id == "bonfire" else id
		var path := Motion.model_path(fallback, animated)
		if not ResourceLoader.exists(path, "PackedScene"):
			# The fire and river from the pack were supplied only as animated GLBs.
			path = Motion.model_path(fallback, true)
		_scenes[key] = load(path) as PackedScene if ResourceLoader.exists(path, "PackedScene") else null
	var scene: PackedScene = _scenes[key]
	if scene != null:
		return scene.instantiate() as Node3D
	return _temporary_model("parcel")

func resource_model(source: String, terrain: String, cell: Vector2i) -> String:
	if source == "wood":
		var variant := posmod(hash(cell), FOREST_TREES.size())
		if terrain == "forest":
			return FOREST_TREES[variant]
		return "birch" if variant < 2 else "tree"
	return str(RESOURCES.get(source, ""))

func building_model(kind: String, built: bool) -> String:
	return str(BUILDINGS.get(kind, "hut")) if built else "site"

func resident_model(role: String) -> String:
	return str(RESIDENTS.get(role, "worker"))

func item_model(item: String) -> String:
	if item in Items.STORABLE and _ash_scene(ASH_LOOT_PATH % item) != null:
		return "loot_" + item
	item = Items.base_item(item)
	return str(ITEM_SUBSTITUTES.get(item, item if Catalogue.MODELS.has(item) else "parcel"))

func animal_model(kind: String) -> Node3D:
	if kind not in ["pig", "chicken"]:
		return null
	var pig := kind == "pig"
	var leg_centers := PIG_LEGS if pig else CHICKEN_LEGS
	var leg_length := 0.36 if pig else 0.22
	if not _animal_meshes.has(kind):
		var meshes: Array[ArrayMesh] = []
		meshes.append(Animals.pig_body() if pig else Animals.chicken_body())
		meshes.append(Animals.pig_head() if pig else Animals.chicken_head())
		for center in leg_centers:
			meshes.append(Animals.pig_leg(center) if pig else Animals.chicken_leg(center))
		_animal_meshes[kind] = meshes
		_animal_clips[kind] = _animal_library(leg_centers, leg_length, pig)
	var meshes: Array[ArrayMesh] = _animal_meshes[kind]
	var model := Node3D.new()
	var body := _animal_part(model, "Body", meshes[0])
	var head := Vector3(0.0, 0.49, 0.29) if pig else Vector3(0.0, 0.42, 0.12)
	_animal_part(body, "Head", meshes[1], head)
	for index in leg_centers.size():
		var pivot := leg_centers[index] + Vector3.UP * leg_length * 0.5
		_animal_part(model, "Leg%d" % index, meshes[index + 2], pivot)
	var animation := AnimationPlayer.new()
	animation.root_node = NodePath("..")
	model.add_child(animation)
	animation.add_animation_library(&"", _animal_clips[kind])
	return model

func _animal_part(parent: Node3D, part_name: String, mesh: ArrayMesh, pivot := Vector3.ZERO) -> Node3D:
	var joint := Node3D.new()
	joint.name = part_name
	joint.position = pivot
	parent.add_child(joint)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.position = -pivot
	joint.add_child(visual)
	return joint

func _animal_library(leg_centers: Array[Vector3], leg_length: float, pig: bool) -> AnimationLibrary:
	var library := AnimationLibrary.new()
	for clip: StringName in [&"Idle", &"Walk", &"Run"]:
		var idle := clip == &"Idle"
		var running := clip == &"Run"
		var animation := Animation.new()
		animation.length = 2.8 if idle else (0.42 if running else 0.78)
		animation.loop_mode = Animation.LOOP_LINEAR
		var body := _transform_track(animation, Animation.TYPE_POSITION_3D, ^"Body")
		var head := _transform_track(animation, Animation.TYPE_ROTATION_3D, ^"Body/Head")
		var rotations: Array[int] = []
		var positions: Array[int] = []
		for index in leg_centers.size():
			var path := NodePath("Leg%d" % index)
			rotations.append(_transform_track(animation, Animation.TYPE_ROTATION_3D, path))
			positions.append(_transform_track(animation, Animation.TYPE_POSITION_3D, path))
		for key in range(17):
			var phase := float(key) * TAU / 16.0
			var time := float(key) * animation.length / 16.0
			var bob := sin(phase) * 0.009 if idle else (1.0 - cos(2.0 * phase)) * (0.032 if running else 0.012)
			var nod := sin(phase) * 0.08 if pig else (maxf(0.0, sin(phase - 1.2)) ** 5.0 * 0.9 if idle else sin(phase * 2.0) * 0.16)
			animation.position_track_insert_key(body, time, Vector3.UP * bob)
			animation.rotation_track_insert_key(head, time, Quaternion(Vector3.RIGHT, nod))
			for index in leg_centers.size():
				var offset := PI if index in [1, 2] else 0.0
				var amplitude := 0.0 if idle else (0.82 if running else 0.52)
				var angle := cos(phase + offset) * amplitude
				var lift := maxf(0.0, sin(phase + offset)) * (0.135 if running else 0.074) if not idle else 0.0
				var height := leg_length * cos(angle) - leg_length * 0.5 + lift
				animation.rotation_track_insert_key(rotations[index], time, Quaternion(Vector3.RIGHT, angle))
				animation.position_track_insert_key(positions[index], time, leg_centers[index] + Vector3.UP * height)
		library.add_animation(clip, animation)
	return library

func _transform_track(animation: Animation, kind: Animation.TrackType, path: NodePath) -> int:
	var track := animation.add_track(kind)
	animation.track_set_path(track, path)
	return track

func fit_model(model: Node3D, footprint: Vector2, target_height := 0.0) -> void:
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		meshes.push_front(model)
	var bounds := AABB()
	var found := false
	for visual: MeshInstance3D in meshes:
		if visual.mesh == null:
			continue
		var relative := Transform3D.IDENTITY
		var part: Node3D = visual
		while part != model:
			relative = part.transform * relative
			part = part.get_parent() as Node3D
		var part_bounds := relative * visual.mesh.get_aabb()
		bounds = bounds.merge(part_bounds) if found else part_bounds
		found = true
	if not found:
		return
	var factor := minf(1.0, minf(footprint.x / maxf(0.01, bounds.size.x), footprint.y / maxf(0.01, bounds.size.z)))
	var vertical := target_height / maxf(0.01, bounds.size.y) if target_height > 0.0 else factor
	var center := bounds.get_center()
	model.scale = Vector3(factor, vertical, factor)
	model.position = -Vector3(center.x, bounds.position.y, center.z) * model.scale

func _temporary_model(id: String) -> MeshInstance3D:
	if not _meshes.has(id):
		_meshes[id] = _build_mesh(_parts(id))
	var model := MeshInstance3D.new()
	model.mesh = _meshes[id]
	return model

# Each part specifies a primitive, its center, size, and paint color.
func _parts(id: String) -> Array:
	match id:
		"chest":
			return [
				[false, Vector3(0, 0.28, 0), Vector3(0.99, 0.56, 0.70), "74462d"],
				[false, Vector3(0, 0.55, 0), Vector3(1.03, 0.13, 0.73), "ae7342"],
				[false, Vector3(0, 0.10, 0), Vector3(1.03, 0.10, 0.73), "584337"],
				[false, Vector3(-0.33, 0.34, 0.35), Vector3(0.09, 0.49, 0.04), "4b5350"],
				[false, Vector3(0.33, 0.34, 0.35), Vector3(0.09, 0.49, 0.04), "4b5350"],
				[false, Vector3(0, 0.43, 0.37), Vector3(0.18, 0.17, 0.05), "c69a49"],
			]
		"torch":
			return [
				[true, Vector3(0, 0.10, 0), Vector3(0.55, 0.22, 0.53), "727776"],
				[false, Vector3(0, 0.68, 0), Vector3(0.13, 1.20, 0.13), "6c4a30"],
				[true, Vector3(0, 1.33, 0), Vector3(0.35, 0.66, 0.35), "dc7535"],
				[true, Vector3(0, 1.30, 0.09), Vector3(0.19, 0.43, 0.20), "fdba65"],
			]
		"warning_sign":
			return [
				[false, Vector3(0, 0.52, 0), Vector3(0.13, 1.04, 0.12), "765239"],
				[false, Vector3(0, 1.12, 0), Vector3(0.72, 0.44, 0.10), "a57a4f"],
				[false, Vector3(0, 1.19, 0.06), Vector3(0.07, 0.20, 0.02), "722b29"],
				[false, Vector3(0, 1.02, 0.06), Vector3(0.07, 0.07, 0.02), "722b29"],
			]
		"captive_cage":
			var boards: Array = [
				[false, Vector3(0, 0.07, 0), Vector3(1.60, 0.14, 1.55), "715036"],
				[false, Vector3(0, 2.06, 0), Vector3(1.68, 0.13, 1.64), "815c38"],
			]
			for offset in [-0.73, -0.38, 0.0, 0.38, 0.73]:
				for side in [-0.72, 0.72]:
					boards.append([false, Vector3(offset, 1.03, side), Vector3(0.08, 2.02, 0.09), "805848"])
			for offset in [-0.36, 0.0, 0.36]:
				for side in [-0.73, 0.73]:
					boards.append([false, Vector3(side, 1.03, offset), Vector3(0.09, 2.02, 0.09), "805848"])
			return boards
		"grass_tuft":
			return [
				[true, Vector3(-0.17, 0.17, -0.06), Vector3(0.12, 0.38, 0.13), "7b873c"],
				[true, Vector3(0.0, 0.24, 0.03), Vector3(0.11, 0.50, 0.14), "a1a156"],
				[true, Vector3(0.16, 0.16, -0.04), Vector3(0.12, 0.34, 0.13), "616e3d"],
			]
		"cotton_bush":
			return [
				[true, Vector3(0, 0.20, 0), Vector3(0.75, 0.46, 0.65), "597544"],
				[true, Vector3(-0.23, 0.42, 0.07), Vector3(0.27, 0.25, 0.27), "f0e4c8"],
				[true, Vector3(0.21, 0.39, 0.12), Vector3(0.26, 0.24, 0.28), "f4ecd6"],
				[true, Vector3(0.02, 0.53, -0.12), Vector3(0.25, 0.23, 0.27), "dad6bf"],
			]
		"ore_deposit":
			return [
				[true, Vector3(-0.14, 0.33, 0), Vector3(1.52, 0.85, 1.34), "69716c"],
				[true, Vector3(0.43, 0.31, 0.14), Vector3(0.97, 0.66, 0.91), "7c8176"],
				[true, Vector3(-0.33, 0.51, 0.47), Vector3(0.55, 0.30, 0.34), "ac724c"],
				[true, Vector3(0.13, 0.30, 0.60), Vector3(0.43, 0.33, 0.30), "a46a45"],
				[true, Vector3(0.48, 0.58, 0.20), Vector3(0.45, 0.18, 0.34), "cc9968"],
			]
		"fat":
			return [[true, Vector3(0, 0.12, 0), Vector3(0.42, 0.29, 0.32), "e1c68b"]]
		"eggs":
			return [
				[true, Vector3(-0.14, 0.12, 0.02), Vector3(0.24, 0.29, 0.21), "e5cf9f"],
				[true, Vector3(0.14, 0.12, -0.02), Vector3(0.24, 0.29, 0.21), "f0e0ba"],
			]
		"feather":
			return [
				[true, Vector3(0, 0.04, 0), Vector3(0.17, 0.08, 0.49), "e4dcc3"],
				[false, Vector3(0, 0.08, 0.06), Vector3(0.024, 0.018, 0.61), "a88c69"],
			]
		"metal_fasteners":
			return [
				[false, Vector3(-0.09, 0.07, 0.05), Vector3(0.09, 0.09, 0.33), "757f80"],
				[false, Vector3(0.08, 0.04, -0.04), Vector3(0.10, 0.07, 0.32), "9aa7a3"],
			]
		"death_backpack":
			return [
				[true, Vector3(0, 0.32, 0), Vector3(0.80, 0.67, 0.49), "916341"],
				[true, Vector3(0, 0.42, 0.12), Vector3(0.78, 0.39, 0.40), "b98651"],
				[true, Vector3(0, 0.21, 0.24), Vector3(0.50, 0.35, 0.26), "aa7647"],
				[false, Vector3(-0.19, 0.34, 0.32), Vector3(0.056, 0.32, 0.046), "553329"],
				[false, Vector3(0.19, 0.34, 0.32), Vector3(0.056, 0.32, 0.046), "553329"],
				[false, Vector3(-0.19, 0.29, 0.35), Vector3(0.082, 0.067, 0.029), "dfaf62"],
				[false, Vector3(0.19, 0.29, 0.35), Vector3(0.082, 0.067, 0.029), "dfaf62"],
				[false, Vector3(-0.12, 0.56, -0.04), Vector3(0.045, 0.13, 0.051), "614030"],
				[false, Vector3(0.12, 0.56, -0.04), Vector3(0.045, 0.13, 0.051), "614030"],
				[false, Vector3(0, 0.616, -0.04), Vector3(0.28, 0.041, 0.051), "614030"],
			]
		_:
			return [
				[false, Vector3(0, 0.20, 0), Vector3(0.58, 0.39, 0.49), "876749"],
				[false, Vector3(0, 0.40, 0), Vector3(0.12, 0.03, 0.49), "bf9b62"],
			]

func _build_mesh(parts: Array) -> ArrayMesh:
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for part: Array in parts:
		var primitive: PrimitiveMesh = _orb if part[0] else _cube
		var source := primitive.surface_get_arrays(0)
		var extent: Vector3 = part[2]
		var center: Vector3 = part[1]
		var tint := Color(part[3]).srgb_to_linear()
		var offset := positions.size()
		for vertex: Vector3 in source[Mesh.ARRAY_VERTEX]:
			positions.append(center + vertex * extent)
			colors.append(tint)
		for normal: Vector3 in source[Mesh.ARRAY_NORMAL]:
			normals.append((normal / extent).normalized())
		for index: int in source[Mesh.ARRAY_INDEX]:
			indices.append(index + offset)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _paint)
	return mesh
