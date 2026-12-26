extends RefCounted
## Parts of the animal models, in model space. world_models_3d.gd adds joints and clips.
## The GLB files are produced by art/forge/animals.py.

const PATH := "res://art/ash/animals/%s.glb"

static var _parts: Dictionary[String, Dictionary] = {}


static func pig_body() -> ArrayMesh:
	return _part("pig", "Body")


static func pig_head() -> ArrayMesh:
	return _part("pig", "Head")


static func pig_leg(center: Vector3) -> ArrayMesh:
	return _nearest_leg("pig", center)


static func chicken_body() -> ArrayMesh:
	return _part("chicken", "Body")


static func chicken_head() -> ArrayMesh:
	return _part("chicken", "Head")


static func chicken_leg(center: Vector3) -> ArrayMesh:
	return _nearest_leg("chicken", center)


static func part(kind: String, title: String) -> ArrayMesh:
	return _part(kind, title)


static func _part(kind: String, part: String) -> ArrayMesh:
	if not _parts.has(kind):
		var scene := (load(PATH % kind) as PackedScene).instantiate()
		var meshes := {}
		for visual: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			meshes[String(visual.name)] = visual.mesh
		scene.free()
		_parts[kind] = meshes
	return _parts[kind].get(part)


static func _nearest_leg(kind: String, center: Vector3) -> ArrayMesh:
	var best: ArrayMesh = _part(kind, "Leg0")
	var distance := INF
	for part: String in _parts[kind]:
		if not part.begins_with("Leg"):
			continue
		var mesh: ArrayMesh = _parts[kind][part]
		var offset := mesh.get_aabb().get_center() - center
		var away := Vector2(offset.x, offset.z).length()
		if away < distance:
			distance = away
			best = mesh
	return best
