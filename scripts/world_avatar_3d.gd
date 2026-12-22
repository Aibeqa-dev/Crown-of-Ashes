extends RefCounted

const Looks = preload("res://art/character_sprites.gd")
const BodyParts = preload("res://art/models/medieval_body_mesh.gd")
const ART := "res://art/ash/people/%s.glb"
const HERO_HEIGHT := 0.90
const STANDING_HEIGHT := 1.619
const HEIGHT_SCALE := HERO_HEIGHT / STANDING_HEIGHT
const WIDTH_SCALE := 0.79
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
	"axe": ["Axe"], "pickaxe": ["Pick"], "stone_sword": ["Sword"],
	"hammer": ["Hammer"], "bow": ["Bow", "Arrow", "StringU", "StringD"], "shield": ["Guard"],
}
const HAND_ITEMS := ["axe", "pickaxe", "stone_sword", "stone_knife", "shovel", "bow", "shield"]
const HAND_ITEM_MODELS := {
	"iron_pickaxe": "pickaxe", "iron_shovel": "shovel", "iron_sword": "stone_sword",
	"iron_knife": "stone_knife", "iron_shield": "shield",
}
const NATIVE_PROP_BONES := ["Trade", "Axe", "Pick", "Sword", "Hammer", "Bow", "Guard", "Box", "Arrow", "StringU", "StringD"]

static var _tools: Dictionary[Mesh, Dictionary] = {}
static var _bodies: Dictionary[String, Array] = {}
static var _dyes: Dictionary[BaseMaterial3D, Dictionary] = {}
static var _heads: Dictionary[Mesh, ArrayMesh] = {}


static func is_undressed(data: Dictionary) -> bool:
	return int(data.get("respawns", 0)) > 0 and str(data.get("clothing", "")).is_empty()


static func visual_scale(appearance: Dictionary = {}) -> Vector3:
	var look := Looks.normalized(appearance)
	var width := lerpf(0.88, 1.12, float(look.build) / 100.0)
	return Vector3(WIDTH_SCALE * width, 1.0, width) * HEIGHT_SCALE


static func appearance_key(data: Dictionary, role := "") -> String:
	var look := Looks.normalized(data.get("appearance", data))
	var clothing := str(data.get("clothing", ""))
	var key := "%d:%d:%d:%d:%d:%s" % [look.gender, look.build, look.skin, look.hair_style, look.hair_color,
		clothing if Looks.OUTFITS.has(clothing) else ""]
	if role.is_empty() and is_undressed(data):
		key += ":undressed"
	return key if role.is_empty() else key + ":" + role


static func apply(model: Node3D, appearance: Dictionary, clothing: String, role := "", native_props := false, undressed := false) -> void:
	if not is_instance_valid(model):
		return
	var key := appearance_key({"appearance": appearance, "clothing": clothing, "respawns": int(undressed)}, role)
	if str(model.get_meta(LOOK_META, "")) == key:
		return
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skeleton := skeletons[0] as Skeleton3D
	for bone_name: String in REQUIRED_BONES:
		if skeleton.find_bone(bone_name) < 0:
			return
	var look := Looks.normalized(appearance)
	var hero := role.is_empty()
	var kind := ("hero_%s%d" % ["f" if look.gender == 1 else "m", look.hair_style]) if hero else role
	var source := _body_source(kind)
	if source.is_empty():
		return
	model.set_meta(RIG_META, skeleton)
	_prepare_rig_mesh(skeleton)
	for node: Node in skeleton.get_children():
		if node.name.begins_with(PART_PREFIX):
			skeleton.remove_child(node)
			node.queue_free()

	_body(skeleton, source, look, clothing, hero, hero and undressed and clothing.is_empty())
	model.set_meta(LOOK_META, key)
	var held := str(model.get_meta(HELD_META, ""))
	model.remove_meta(HELD_META)
	if native_props:
		_show_tools(skeleton, NATIVE_PROP_BONES)
	else:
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
	var asset: String = HAND_ITEM_MODELS.get(item, item)
	if not _show_tools(skeleton, ITEM_BONES.get(asset, [])) and asset in HAND_ITEMS:
		var path := "res://art/models/%s.glb" % asset
		if not ResourceLoader.exists(path, "PackedScene"):
			return
		var scene := load(path) as PackedScene
		var prop := scene.instantiate() as Node3D
		prop.name = "EquippedItem"
		prop.scale = Vector3.ONE * (0.74 if asset == "stone_knife" else 0.66)
		prop.rotation_degrees = Vector3(14, 0, -26)
		prop.position = Vector3(0, -0.05, 0.012)
		hand.add_child(prop)


static func _show_tools(skeleton: Skeleton3D, tool_bones: Array) -> bool:
	var baked := false
	var cache_key := ",".join(tool_bones)
	for child in skeleton.get_children():
		if not child is MeshInstance3D or not child.has_meta(ORIGINAL_META):
			continue
		var visual := child as MeshInstance3D
		visual.hide()
		if tool_bones.is_empty():
			continue
		var source := visual.get_meta(ORIGINAL_META) as Mesh
		var meshes: Dictionary = _tools.get_or_add(source, {})
		if not meshes.has(cache_key):
			meshes[cache_key] = _only_bones(source, visual.skin, skeleton, tool_bones)
		var tool_mesh: ArrayMesh = meshes[cache_key]
		if tool_mesh.get_surface_count() > 0:
			visual.mesh = tool_mesh
			visual.show()
			baked = true
	return baked


static func _attach(skeleton: Skeleton3D, bone: String) -> BoneAttachment3D:
	var attachment := BoneAttachment3D.new()
	attachment.name = PART_PREFIX + bone
	attachment.bone_name = bone
	skeleton.add_child(attachment)
	return attachment


static func _body_source(kind: String) -> Array:
	if _bodies.has(kind):
		return _bodies[kind]
	var path := ART % kind
	if not ResourceLoader.exists(path, "PackedScene") and kind != "worker":
		return _body_source("worker")
	var packed := load(path) as PackedScene if ResourceLoader.exists(path, "PackedScene") else null
	if packed == null:
		return []
	var scene := packed.instantiate()
	for mesh: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh != null and mesh.skin != null:
			_bodies[kind] = [mesh.mesh, mesh.skin]
			break
	scene.free()
	return _bodies.get(kind, [])


# Keep the original rig for action clips, tool bones and swimming.
static func _body(skeleton: Skeleton3D, source: Array, look: Dictionary, clothing: String, hero: bool, undressed: bool) -> void:
	var body := MeshInstance3D.new()
	body.name = PART_PREFIX + "Body"
	var original: Mesh = source[0]
	if undressed:
		if not _heads.has(original):
			_heads[original] = _only_bones(original, source[1], skeleton, ["Head"])
		body.mesh = _heads[original]
	else:
		body.mesh = original
	body.skin = source[1]
	body.skeleton = ^".."
	skeleton.add_child(body)
	_attach(skeleton, "PalmR")

	var outfit: Dictionary = Looks.OUTFITS.get(clothing, {})
	var palette := {
		"skin": Color(Looks.SKIN_COLORS[look.skin]) / Color("d49b75"),
		"hair": Color(Looks.HAIR_COLORS[look.hair_color]) / Color("493129"),
	}
	if not outfit.is_empty():
		palette.cloth = Color(outfit.torso) / Color("3b5758") if hero else Color(outfit.torso).lightened(0.33)
		palette.legs = Color(outfit.legs) / Color("443d36")
	for index in body.mesh.get_surface_count():
		var material := body.mesh.surface_get_material(index) as BaseMaterial3D
		if material == null or not palette.has(material.resource_name):
			continue
		var tint: Color = palette[material.resource_name]
		var colors: Dictionary = _dyes.get_or_add(material, {})
		if not colors.has(tint):
			var dyed := material.duplicate() as BaseMaterial3D
			dyed.albedo_color = tint
			colors[tint] = dyed
		body.set_surface_override_material(index, colors[tint])
	if undressed:
		_undressed_body(skeleton, look)


static func _undressed_body(skeleton: Skeleton3D, look: Dictionary) -> void:
	var skin := Color(Looks.SKIN_COLORS[look.skin])
	var linen := Color("bda77d")
	var torso := BodyParts.new()
	torso.loft([
		Vector4(-0.13, 0.19, 0.13, 0.0),
		Vector4(0.02, 0.205, 0.124, 0.0),
		Vector4(0.22, 0.246, 0.155, 0.0),
		Vector4(0.34, 0.287, 0.139, 0.0),
		Vector4(0.41, 0.137, 0.10, 0.0),
	], skin)
	torso.oval(Vector3(0, 0.395, 0), Vector3(0.085, 0.12, 0.076), skin)
	if look.gender == 1:
		torso.loft([Vector4(0.17, 0.242, 0.149, 0.0), Vector4(0.26, 0.28, 0.162, 0.0),
			Vector4(0.334, 0.299, 0.145, 0.0)], linen)
	torso.attach_to(_attach(skeleton, "Chest"))
	var wrap := BodyParts.new()
	wrap.loft([
		Vector4(-0.093, 0.20, 0.126, 0.0),
		Vector4(-0.033, 0.233, 0.144, 0.0),
		Vector4(0.07, 0.238, 0.151, 0.0),
		Vector4(0.154, 0.207, 0.138, 0.0),
	], linen)
	wrap.attach_to(_attach(skeleton, "Pelvis"))
	for side: String in ["L", "R"]:
		_add_undressed_limb(skeleton, "Arm" + side, "Fore" + side, 0.080, 0.058, skin)
		_add_undressed_limb(skeleton, "Fore" + side, "Palm" + side, 0.060, 0.038, skin)
		_add_undressed_limb(skeleton, "Shin" + side, "Foot" + side, 0.077, 0.053, skin)
		var thigh := BodyParts.new()
		thigh.sleeve(Vector3(0, -0.10, 0), Vector3(0, -0.316, 0.015), 0.086, 0.070, 1.0, skin)
		thigh.sleeve(Vector3(0, 0.023, 0), Vector3(0, -0.13, 0.008), 0.094, 0.086, 1.06, linen)
		thigh.attach_to(_attach(skeleton, "Thigh" + side))
		var foot := BodyParts.new()
		foot.oval(Vector3(0, -0.057, 0.045), Vector3(0.065, 0.058, 0.11), skin)
		foot.attach_to(_attach(skeleton, "Foot" + side))
		var hand := BodyParts.new()
		hand.oval(Vector3(0, -0.036, 0), Vector3(0.043, 0.065, 0.039), skin)
		var palm := skeleton.get_node_or_null(PART_PREFIX + "Palm" + side)
		hand.attach_to(palm if palm != null else _attach(skeleton, "Palm" + side))


static func _add_undressed_limb(skeleton: Skeleton3D, first: String, last: String, upper: float, lower: float, color: Color) -> void:
	var endpoint := skeleton.get_bone_rest(skeleton.find_bone(last)).origin
	var limb := BodyParts.new()
	limb.sleeve(Vector3.ZERO, endpoint, upper, lower, 1.0, color)
	limb.attach_to(_attach(skeleton, first))


static func _prepare_rig_mesh(skeleton: Skeleton3D) -> void:
	if skeleton.has_meta(TOOL_META):
		return
	for node in skeleton.get_children():
		if node is MeshInstance3D and node.mesh != null and not node.name.begins_with(PART_PREFIX):
			node.set_meta(ORIGINAL_META, node.mesh)
			node.hide()
	skeleton.set_meta(TOOL_META, true)


static func _only_bones(source: Mesh, skin: Skin, skeleton: Skeleton3D, bone_names: Array) -> ArrayMesh:
	var result := ArrayMesh.new()
	if skin == null:
		return result
	var selected_binds := {}
	for index in skin.get_bind_count():
		var bone := String(skin.get_bind_name(index))
		if bone.is_empty() and skin.get_bind_bone(index) >= 0:
			bone = skeleton.get_bone_name(skin.get_bind_bone(index))
		if bone in bone_names:
			selected_binds[index] = true
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		if arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_WEIGHTS] == null:
			continue
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var selected_vertices := PackedByteArray()
		selected_vertices.resize(vertices.size())
		for vertex in vertices.size():
			var selected_weight := 0.0
			for entry in range(vertex * 4, vertex * 4 + 4):
				if selected_binds.has(bones[entry]):
					selected_weight += weights[entry]
			selected_vertices[vertex] = int(selected_weight > 0.98)
		var selected := PackedInt32Array()
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var length := indices.size() if not indices.is_empty() else vertices.size()
		for entry in range(0, length, 3):
			var a := indices[entry] if not indices.is_empty() else entry
			var b := indices[entry + 1] if not indices.is_empty() else entry + 1
			var c := indices[entry + 2] if not indices.is_empty() else entry + 2
			if selected_vertices[a] and selected_vertices[b] and selected_vertices[c]:
				selected.append(a)
				selected.append(b)
				selected.append(c)
		if not selected.is_empty():
			arrays[Mesh.ARRAY_INDEX] = selected
			result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			result.surface_set_material(result.get_surface_count() - 1, source.surface_get_material(surface))
	return result
