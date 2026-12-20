extends RefCounted

const Looks = preload("res://art/character_sprites.gd")
const PART_PREFIX := "AvatarPart_"
const LOOK_META := &"world_avatar_look"
const TOOL_META := &"world_avatar_tool_mesh"
const RIG_META := &"world_avatar_rig"
const HELD_META := &"world_avatar_item"
const ORIGINAL_META := &"world_avatar_source"
const REQUIRED_BONES := [
	"Pelvis", "Chest", "Head", "ArmL", "ArmR", "ForeL", "ForeR", "PalmL", "PalmR",
	"ThighL", "ThighR", "ShinL", "ShinR", "FootL", "FootR",
]
const ITEM_BONES := {
	"axe": ["Axe"], "pickaxe": ["Pick"], "iron_pickaxe": ["Pick"], "stone_sword": ["Sword"],
	"hammer": ["Hammer"], "bow": ["Bow", "Arrow", "StringU", "StringD"], "shield": ["Guard"],
}
const HAND_ITEMS := ["axe", "pickaxe", "iron_pickaxe", "stone_sword", "stone_knife", "shovel", "bow", "shield"]

static var _tools: Dictionary[Mesh, Dictionary] = {}
static var _mosaic_material: StandardMaterial3D
static var _rounded_mesh: SphereMesh


static func appearance_key(data: Dictionary) -> String:
	var look := Looks.normalized(data.get("appearance", data))
	var clothing := str(data.get("clothing", ""))
	return "%d:%d:%d:%d:%d:%s" % [look.gender, look.build, look.skin, look.hair_style, look.hair_color,
		clothing if Looks.OUTFITS.has(clothing) else ""]


static func apply(model: Node3D, appearance: Dictionary, clothing: String) -> void:
	if not is_instance_valid(model):
		return
	var key := appearance_key({"appearance": appearance, "clothing": clothing})
	if str(model.get_meta(LOOK_META, "")) == key:
		return
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skeleton := skeletons[0] as Skeleton3D
	for bone_name: String in REQUIRED_BONES:
		if skeleton.find_bone(bone_name) < 0:
			return
	model.set_meta(RIG_META, skeleton)
	_prepare_rig_mesh(skeleton)
	for node: Node in skeleton.get_children():
		if node is BoneAttachment3D and node.name.begins_with(PART_PREFIX):
			skeleton.remove_child(node)
			node.queue_free()

	var look := Looks.normalized(appearance)
	var outfit: Dictionary = Looks.OUTFITS.get(clothing, {})
	var skin := Color(Looks.SKIN_COLORS[look.skin])
	var hair := Color(Looks.HAIR_COLORS[look.hair_color])
	var body := _material(skin)
	var face_shadow := _material(skin.darkened(0.13))
	var hair_tint := _material(hair)
	var shirt := body if outfit.is_empty() else _material(outfit.torso)
	var leggings := body if outfit.is_empty() else _material(outfit.legs)
	var shoes := body if outfit.is_empty() else _material(outfit.legs_dark)
	var build := float(look.build) / 100.0
	var gender := float(look.gender)

	var pelvis := _attach(skeleton, "Pelvis")
	var cover := _mosaic() if outfit.is_empty() else leggings
	_box(pelvis, "WaistCover", Vector3(0.50 + build * 0.15 + gender * 0.045, 0.27, 0.36 + build * 0.10),
		Vector3(0, -0.023, 0), cover)
	if not outfit.is_empty():
		_box(pelvis, "Belt", Vector3(0.51 + build * 0.15 + gender * 0.045, 0.050, 0.37 + build * 0.10),
			Vector3(0, 0.092, 0), _material(Color("806649")))

	var chest := _attach(skeleton, "Chest")
	var spread := 0.89 + build * 0.30 - gender * 0.08
	var torso := _segment(chest, "Torso", Vector3(0, -0.105, 0), Vector3(0, 0.376, 0), 0.225, 0.31, shirt)
	torso.scale = Vector3(spread, 1.0, 0.65 + build * 0.20)
	_round(chest, "Neck", Vector3(0.089, 0.080, 0.093), Vector3(0, 0.392, 0), face_shadow)

	var head := _attach(skeleton, "Head")
	_round(head, "Face", Vector3(0.190, 0.195, 0.172), Vector3(0, 0.164, 0), body)
	_round(head, "Nose", Vector3(0.043, 0.047, 0.037), Vector3(0, 0.149, 0.161), face_shadow)
	var eyes := _material(Color("2e2524"))
	for side: float in [-1.0, 1.0]:
		_round(head, "Ear", Vector3(0.029, 0.047, 0.038), Vector3(side * 0.179, 0.156, 0), face_shadow)
		_box(head, "Eye", Vector3(0.027, 0.022, 0.014), Vector3(side * 0.073, 0.188, 0.149), eyes)
	_add_hair(head, int(look.hair_style), hair_tint, _material(hair.darkened(0.14)))

	var limb_width := 0.88 + build * 0.24
	for suffix: String in ["L", "R"]:
		var arm := _attach(skeleton, "Arm" + suffix)
		var fore := _attach(skeleton, "Fore" + suffix)
		var palm := _attach(skeleton, "Palm" + suffix)
		var thigh := _attach(skeleton, "Thigh" + suffix)
		var shin := _attach(skeleton, "Shin" + suffix)
		var foot := _attach(skeleton, "Foot" + suffix)
		_round(arm, "Shoulder", Vector3(0.11, 0.101, 0.106) * limb_width, Vector3(0, 0.011, 0), shirt)
		_segment(arm, "UpperArm", Vector3(0, 0.055, 0), _offset(skeleton, "Fore" + suffix),
			0.107 * limb_width, 0.084 * limb_width, shirt, 0.018)
		_segment(fore, "Forearm", Vector3.ZERO, _offset(skeleton, "Palm" + suffix),
			0.083 * limb_width, 0.060 * limb_width, body, 0.018)
		_round(palm, "Hand", Vector3(0.073, 0.078, 0.066), Vector3(0, -0.007, 0), body)
		_segment(thigh, "UpperLeg", Vector3.ZERO, _offset(skeleton, "Shin" + suffix),
			0.120 * limb_width, 0.091 * limb_width, leggings, 0.018)
		_segment(shin, "LowerLeg", Vector3.ZERO, _offset(skeleton, "Foot" + suffix),
			0.089 * limb_width, 0.068 * limb_width, leggings, 0.018)
		_round(foot, "Foot", Vector3(0.082, 0.077, 0.132), Vector3(0, -0.075, 0.046), shoes)
	model.set_meta(LOOK_META, key)
	var held := str(model.get_meta(HELD_META, ""))
	model.remove_meta(HELD_META)
	set_held_item(model, held)


static func set_held_item(model: Node3D, item: String) -> void:
	if not is_instance_valid(model) or str(model.get_meta(HELD_META, "--")) == item:
		return
	var skeleton := model.get_meta(RIG_META, null) as Skeleton3D if model.has_meta(RIG_META) else null
	if not is_instance_valid(skeleton):
		return
	model.set_meta(HELD_META, item)
	var hand := skeleton.get_node_or_null(PART_PREFIX + "PalmR") as BoneAttachment3D
	if hand == null:
		return
	var previous := hand.get_node_or_null("EquippedItem")
	if previous != null:
		hand.remove_child(previous)
		previous.queue_free()
	var tool_bones: Array = ITEM_BONES.get(item, [])
	var baked := false
	for child in skeleton.get_children():
		if not child is MeshInstance3D or not child.has_meta(ORIGINAL_META):
			continue
		var visual := child as MeshInstance3D
		visual.hide()
		if tool_bones.is_empty():
			continue
		var source := visual.get_meta(ORIGINAL_META) as Mesh
		var meshes: Dictionary = _tools.get_or_add(source, {})
		var cache_key := str(tool_bones[0])
		if not meshes.has(cache_key):
			meshes[cache_key] = _only_tools(source, visual.skin, skeleton, tool_bones)
		var tool_mesh: ArrayMesh = meshes[cache_key]
		if tool_mesh.get_surface_count() > 0:
			visual.mesh = tool_mesh
			visual.show()
			baked = true
	if not baked and item in HAND_ITEMS:
		var asset := "pickaxe" if item == "iron_pickaxe" else item
		var path := "res://art/models/%s.glb" % asset
		if not ResourceLoader.exists(path, "PackedScene"):
			return
		var scene := load(path) as PackedScene
		var prop := scene.instantiate() as Node3D
		prop.name = "EquippedItem"
		prop.scale = Vector3.ONE * (0.74 if item == "stone_knife" else 0.66)
		prop.rotation_degrees = Vector3(14, 0, -26)
		prop.position = Vector3(0, -0.05, 0.012)
		hand.add_child(prop)


static func _attach(skeleton: Skeleton3D, bone: String) -> BoneAttachment3D:
	var attachment := BoneAttachment3D.new()
	attachment.name = PART_PREFIX + bone
	attachment.bone_name = bone
	skeleton.add_child(attachment)
	return attachment


static func _offset(skeleton: Skeleton3D, bone: String) -> Vector3:
	return skeleton.get_bone_rest(skeleton.find_bone(bone)).origin


static func _add_hair(head: Node3D, style: int, main: Material, dark: Material) -> void:
	if style == 4:
		return
	var cap_height: float = [0.108, 0.127, 0.106, 0.108][style]
	_round(head, "HairCap", Vector3(0.195, cap_height, 0.170), Vector3(0, 0.280, -0.011), main)
	_round(head, "HairBack", Vector3(0.169, 0.115, 0.087), Vector3(0, 0.220, -0.112), dark)
	match style:
		1:
			_round(head, "HairSwept", Vector3(0.129, 0.067, 0.106), Vector3(0.071, 0.351, 0.028), main)
		2:
			for side: float in [-1.0, 0.0, 1.0]:
				_round(head, "HairCurl", Vector3(0.068, 0.065, 0.067), Vector3(side * 0.092, 0.309, 0.117), main)
		3:
			for side: float in [-1.0, 1.0]:
				_round(head, "HairSide", Vector3(0.069, 0.165, 0.114), Vector3(side * 0.144, 0.140, -0.065), dark)


static func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.91
	return material


static func _mosaic() -> StandardMaterial3D:
	if _mosaic_material != null:
		return _mosaic_material
	var pixels := Image.create(24, 16, false, Image.FORMAT_RGB8)
	for y in pixels.get_height():
		for x in pixels.get_width():
			var index := posmod(x * 7 + y * 13 + (x * y >> 2), Looks.MOSAIC_COLORS.size())
			pixels.set_pixel(x, y, Color(Looks.MOSAIC_COLORS[index]))
	_mosaic_material = _material(Color.WHITE)
	_mosaic_material.albedo_texture = ImageTexture.create_from_image(pixels)
	_mosaic_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return _mosaic_material


static func _part(parent: Node3D, label: String, mesh: Mesh, center: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.material_override = material
	node.position = center
	parent.add_child(node, true)
	return node


static func _round(parent: Node3D, label: String, radii: Vector3, center: Vector3, material: Material) -> void:
	if _rounded_mesh == null:
		_rounded_mesh = SphereMesh.new()
		_rounded_mesh.radial_segments = 8
		_rounded_mesh.rings = 3
	var node := _part(parent, label, _rounded_mesh, center, material)
	node.scale = radii * 2.0


static func _box(parent: Node3D, label: String, size: Vector3, center: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_part(parent, label, mesh, center, material)


static func _segment(parent: Node3D, label: String, first: Vector3, last: Vector3,
		start_radius: float, end_radius: float, material: Material, overlap := 0.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 8
	mesh.rings = 0
	mesh.height = first.distance_to(last) + overlap * 2.0
	mesh.bottom_radius = start_radius
	mesh.top_radius = end_radius
	var node := _part(parent, label, mesh, (first + last) / 2.0, material)
	node.quaternion = Quaternion(Vector3.UP, (last - first).normalized())
	return node


static func _prepare_rig_mesh(skeleton: Skeleton3D) -> void:
	if skeleton.has_meta(TOOL_META):
		return
	for node in skeleton.get_children():
		if node is MeshInstance3D and node.mesh != null:
			node.set_meta(ORIGINAL_META, node.mesh)
			node.hide()
	skeleton.set_meta(TOOL_META, true)


static func _only_tools(source: Mesh, skin: Skin, skeleton: Skeleton3D, tool_bones: Array) -> ArrayMesh:
	var tools := ArrayMesh.new()
	if skin == null:
		return tools
	var tool_binds := {}
	for index in skin.get_bind_count():
		var bone := String(skin.get_bind_name(index))
		if bone.is_empty() and skin.get_bind_bone(index) >= 0:
			bone = skeleton.get_bone_name(skin.get_bind_bone(index))
		if bone in tool_bones:
			tool_binds[index] = true
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		if arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_WEIGHTS] == null:
			continue
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var tool_vertices := PackedByteArray()
		tool_vertices.resize(vertices.size())
		for vertex in vertices.size():
			var tool_weight := 0.0
			for entry in range(vertex * 4, vertex * 4 + 4):
				if tool_binds.has(bones[entry]):
					tool_weight += weights[entry]
			tool_vertices[vertex] = int(tool_weight > 0.98)
		var selected := PackedInt32Array()
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var length := indices.size() if not indices.is_empty() else vertices.size()
		for entry in range(0, length, 3):
			var a := indices[entry] if not indices.is_empty() else entry
			var b := indices[entry + 1] if not indices.is_empty() else entry + 1
			var c := indices[entry + 2] if not indices.is_empty() else entry + 2
			if tool_vertices[a] and tool_vertices[b] and tool_vertices[c]:
				selected.append(a)
				selected.append(b)
				selected.append(c)
		if not selected.is_empty():
			arrays[Mesh.ARRAY_INDEX] = selected
			tools.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			tools.surface_set_material(tools.get_surface_count() - 1, source.surface_get_material(surface))
	return tools
