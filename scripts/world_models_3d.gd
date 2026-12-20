extends RefCounted

const Motion = preload("res://scripts/asset_motion_3d.gd")
const Catalogue = preload("res://data/asset_catalog_3d.gd")

const RESOURCES := {
	"stone": "rock", "branch": "branch", "loose_stone": "stone", "fiber": "grass_tuft",
	"reed": "reed", "clay": "clay", "iron_ore": "ore_deposit", "cotton": "cotton_bush",
	"seeds": "wheat", "herbs": "herbs",
}
const BUILDINGS := {
	"campfire": "campfire", "shelter": "tent", "settlement_center": "town_hall",
	"house": "house", "builder_hut": "workshop", "chest": "chest", "well": "well",
	"washhouse": "hut", "player_house": "stone_house", "watchtower": "watchtower",
	"bonfire": "campfire", "carpenter": "sawmill", "smith": "smithy", "warehouse": "warehouse",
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
	"cotton": "wool", "cloth": "fabric", "clothing": "fabric", "padded_clothing": "fabric",
	"animal_fat": "fat", "seeds": "wheat", "nails": "metal_fasteners", "metal_parts": "metal_fasteners",
	"remedy": "medicine", "eggs": "eggs", "camp_meal": "bread", "meal": "bread",
	"raw_meat": "meat", "roast_meat": "meat", "pig_hide": "leather", "chicken_skin": "leather",
	"feather": "feather", "leather_clothing": "leather",
}
const TEMPORARY_MODELS := [
	"pig", "chicken", "chest", "torch", "warning_sign", "captive_cage", "grass_tuft", "cotton_bush",
	"ore_deposit", "fat", "eggs", "feather", "metal_fasteners", "parcel",
]

var _scenes: Dictionary = {}
var _meshes: Dictionary = {}
var _animal_clips: Dictionary = {}
var _cube := BoxMesh.new()
var _orb := SphereMesh.new()
var _paint := StandardMaterial3D.new()

func _init() -> void:
	_orb.radial_segments = 8
	_orb.rings = 3
	_paint.vertex_color_use_as_albedo = true
	_paint.roughness = 0.88

func instantiate_model(id: String, animated := false) -> Node3D:
	if id in TEMPORARY_MODELS:
		return _temporary_model(id)
	var key := str(int(animated)) + ":" + id
	if not _scenes.has(key):
		var path := Motion.model_path(id, animated)
		if not ResourceLoader.exists(path, "PackedScene"):
			# The fire and river from the pack were supplied only as animated GLBs.
			path = Motion.model_path(id, true)
		_scenes[key] = load(path) as PackedScene if ResourceLoader.exists(path, "PackedScene") else null
	var scene: PackedScene = _scenes[key]
	if scene != null:
		return scene.instantiate() as Node3D
	return _temporary_model("parcel")

func resource_model(source: String, terrain: String, cell: Vector2i) -> String:
	if source == "wood":
		return "pine" if terrain == "forest" and posmod(cell.x * 7 + cell.y * 13, 4) < 2 else "tree"
	return str(RESOURCES.get(source, ""))

func building_model(kind: String, built: bool) -> String:
	return str(BUILDINGS.get(kind, "hut")) if built else "site"

func resident_model(role: String) -> String:
	return str(RESIDENTS.get(role, "worker"))

func item_model(item: String) -> String:
	return str(ITEM_SUBSTITUTES.get(item, item if Catalogue.MODELS.has(item) else "parcel"))

func animal_model(kind: String) -> Node3D:
	if kind not in ["pig", "chicken"]:
		return null
	var pig := kind == "pig"
	var parts := _parts(kind)
	var model := Node3D.new()
	var body := _animal_part(model, kind, "Body", [parts[0], parts[7]] if pig else [parts[0], parts[4], parts[6], parts[7]])
	var head := Vector3(0.0, 0.49, 0.29) if pig else Vector3(0.0, 0.42, 0.12)
	_animal_part(body, kind, "Head", parts.slice(1, 7) if pig else [parts[1], parts[2], parts[3], parts[5], parts[8], parts[9]], head)
	var legs := parts.slice(8 if pig else 10)
	for index in legs.size():
		var part: Array = legs[index]
		var pivot: Vector3 = part[1] + Vector3.UP * float(part[2].y) * 0.5
		_animal_part(model, kind, "Leg%d" % index, [part], pivot)
	if not _animal_clips.has(kind):
		_animal_clips[kind] = _animal_library(legs, pig)
	var animation := AnimationPlayer.new()
	animation.root_node = NodePath("..")
	model.add_child(animation)
	animation.add_animation_library(&"", _animal_clips[kind])
	return model

func _animal_part(parent: Node3D, species: String, part_name: String, parts: Array, pivot := Vector3.ZERO) -> Node3D:
	var joint := Node3D.new()
	joint.name = part_name
	joint.position = pivot
	parent.add_child(joint)
	var key := species + ":" + part_name
	if not _meshes.has(key):
		_meshes[key] = _build_mesh(parts)
	var visual := MeshInstance3D.new()
	visual.mesh = _meshes[key]
	visual.position = -pivot
	joint.add_child(visual)
	return joint

func _animal_library(legs: Array, pig: bool) -> AnimationLibrary:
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
		for index in legs.size():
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
			for index in legs.size():
				var offset := PI if index in [1, 2] else 0.0
				var amplitude := 0.0 if idle else (0.82 if running else 0.52)
				var angle := cos(phase + offset) * amplitude
				var length: float = legs[index][2].y
				var lift := maxf(0.0, sin(phase + offset)) * (0.135 if running else 0.074) if not idle else 0.0
				var center: Vector3 = legs[index][1]
				var height := length * cos(angle) - length * 0.5 + lift
				animation.rotation_track_insert_key(rotations[index], time, Quaternion(Vector3.RIGHT, angle))
				animation.position_track_insert_key(positions[index], time, center + Vector3.UP * height)
		library.add_animation(clip, animation)
	return library

func _transform_track(animation: Animation, kind: Animation.TrackType, path: NodePath) -> int:
	var track := animation.add_track(kind)
	animation.track_set_path(track, path)
	return track

func fit_model(model: Node3D, footprint: Vector2, minimum_height := 0.0) -> void:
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
	var vertical := maxf(factor, minimum_height / maxf(0.01, bounds.size.y))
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
		"pig":
			return [
				[true, Vector3(0, 0.52, -0.12), Vector3(0.84, 0.66, 1.35), "b16e5e"],
				[true, Vector3(0, 0.56, 0.49), Vector3(0.57, 0.53, 0.61), "cf917a"],
				[true, Vector3(0, 0.48, 0.77), Vector3(0.42, 0.26, 0.29), "d9a58c"],
				[true, Vector3(-0.18, 0.84, 0.49), Vector3(0.19, 0.28, 0.17), "914e4b"],
				[true, Vector3(0.18, 0.84, 0.49), Vector3(0.19, 0.28, 0.17), "914e4b"],
				[true, Vector3(-0.23, 0.64, 0.65), Vector3(0.075, 0.075, 0.07), "342526"],
				[true, Vector3(0.23, 0.64, 0.65), Vector3(0.075, 0.075, 0.07), "342526"],
				[true, Vector3(0, 0.58, -0.79), Vector3(0.14, 0.17, 0.23), "be8371"],
				[false, Vector3(-0.25, 0.18, 0.30), Vector3(0.15, 0.36, 0.16), "74453d"],
				[false, Vector3(0.25, 0.18, 0.30), Vector3(0.15, 0.36, 0.16), "74453d"],
				[false, Vector3(-0.25, 0.18, -0.49), Vector3(0.15, 0.36, 0.16), "74453d"],
				[false, Vector3(0.25, 0.18, -0.49), Vector3(0.15, 0.36, 0.16), "74453d"],
			]
		"chicken":
			return [
				[true, Vector3(0, 0.34, -0.06), Vector3(0.43, 0.34, 0.56), "e6d4a5"],
				[true, Vector3(0, 0.54, 0.16), Vector3(0.25, 0.30, 0.26), "e8dbb6"],
				[true, Vector3(0, 0.73, 0.15), Vector3(0.09, 0.18, 0.19), "ab4440"],
				[true, Vector3(0, 0.54, 0.31), Vector3(0.13, 0.10, 0.16), "d58b34"],
				[true, Vector3(0, 0.51, -0.32), Vector3(0.29, 0.29, 0.24), "674641"],
				[true, Vector3(0, 0.46, 0.22), Vector3(0.09, 0.11, 0.10), "a95348"],
				[true, Vector3(-0.19, 0.35, -0.06), Vector3(0.12, 0.24, 0.38), "bc925d"],
				[true, Vector3(0.19, 0.35, -0.06), Vector3(0.12, 0.24, 0.38), "bc925d"],
				[true, Vector3(-0.11, 0.59, 0.23), Vector3(0.045, 0.045, 0.045), "302625"],
				[true, Vector3(0.11, 0.59, 0.23), Vector3(0.045, 0.045, 0.045), "302625"],
				[false, Vector3(-0.09, 0.11, 0.02), Vector3(0.06, 0.22, 0.08), "ad7934"],
				[false, Vector3(0.09, 0.11, 0.02), Vector3(0.06, 0.22, 0.08), "ad7934"],
			]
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
