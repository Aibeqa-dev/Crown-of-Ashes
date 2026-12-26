extends RefCounted

const Looks = preload("res://art/character_sprites.gd")
const HeldItem = preload("res://scripts/held_item_3d.gd")
const Clans = preload("res://scripts/clans.gd")
const Shorts = preload("res://scripts/shorts_3d.gd")
const LIVERY = preload("res://art/ash/livery.gdshader")
const ART := "res://art/ash/people/%s.glb"
const HERO_HEIGHT := 0.90
const STANDING_HEIGHT := 1.619
const HEIGHT_SCALE := HERO_HEIGHT / STANDING_HEIGHT
# Paint used on the meshes. Player choices are applied as a ratio to it.
const SKIN_BASE := Color("d6a27d")
const HAIR_BASE := Color("493129")
# How much of a skin vertex the head must move before a villager's shirt gives it away with the head.
const NECK_WEIGHT := 0.2
# The borrowed head brings its neck along and overlaps the open neck of the body below.
const HEAD_SKIN_WEIGHT := 0.97
const PART_PREFIX := "AvatarPart_"
const LOOK_META := &"world_avatar_look"
const HELD_NODE_META := &"world_avatar_held_node"
const CLOTH_META := &"world_avatar_cloth"
const RIG_META := &"world_avatar_rig"
const HELD_META := &"world_avatar_item"
const REQUIRED_BONES := [
	"Pelvis", "Chest", "Head", "ArmL", "ArmR", "ForeL", "ForeR", "PalmL", "PalmR",
	"ThighL", "ThighR", "ShinL", "ShinR", "FootL", "FootR",
]
# What a role holds between jobs when the snapshot names no tool.
const ROLE_TOOLS := {
	"guard": "spear", "swordsman": "iron_sword", "archer": "bow", "hunter": "bow", "miner": "pickaxe", "lumberjack": "axe",
	"farmer": "fork", "smith": "hammer", "cook": "ladle", "medic": "basket", "fisher": "rod", "builder": "hammer",
	"commander": "iron_sword", "rival": "axe", "sentry": "spear", "enforcer": "iron_sword",
}
# What a role carries on the left arm besides the weapon.
const OFFHAND := {"shieldman": "raid_shield"}

static var _bodies: Dictionary[String, Array] = {}
static var _dyes: Dictionary[BaseMaterial3D, Dictionary] = {}
static var _heads: Dictionary[Mesh, ArrayMesh] = {}
static var _cloth: Dictionary[Mesh, PackedStringArray] = {}


static func is_undressed(data: Dictionary) -> bool:
	return (int(data.get("respawns", 0)) > 0 or bool(data.get("bare", false))) and str(data.get("clothing", "")).is_empty()

## Shorts leave the chest and the arms bare, so the hero keeps the bare body.
static func wears_shorts(clothing: String) -> bool:
	return clothing == "shorts"


static func visual_scale(appearance: Dictionary = {}) -> Vector3:
	var look := Looks.normalized(appearance)
	var width := lerpf(0.88, 1.12, float(look.build) / 100.0)
	return Vector3(width, 1.0, width) * HEIGHT_SCALE


static func appearance_key(data: Dictionary, role := "") -> String:
	var look := Looks.normalized(data.get("appearance", data))
	var clothing := str(data.get("clothing", ""))
	var key := "%d:%d:%d:%d:%d:%s" % [look.gender, look.build, look.skin, look.hair_style, look.hair_color,
		clothing if Looks.OUTFITS.has(clothing) else ""]
	if role.is_empty() and is_undressed(data):
		key += ":undressed"
	return key if role.is_empty() else key + ":" + role


static func apply(model: Node3D, appearance: Dictionary, clothing: String, role := "", native_props := false, undressed := false, livery := "") -> void:
	if not is_instance_valid(model):
		return
	var key := appearance_key({"appearance": appearance, "clothing": clothing, "respawns": int(undressed)}, role) + livery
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
	_hide_rig_mesh(skeleton)
	for node: Node in skeleton.get_children():
		if node.name.begins_with(PART_PREFIX):
			skeleton.remove_child(node)
			node.queue_free()

	var bare := hero and ((undressed and clothing.is_empty()) or wears_shorts(clothing))
	_body(skeleton, source, look, clothing, hero, bare, livery)
	model.set_meta(LOOK_META, key)
	skeleton.set_meta(CLOTH_META, PackedStringArray() if bare else _cloth_of(source))
	var hands: Dictionary[String, BoneAttachment3D] = {"L": _attach(skeleton, "PalmL"), "R": _attach(skeleton, "PalmR")}
	var held := HeldItem.new()
	held.name = PART_PREFIX + "Held"
	skeleton.add_child(held)
	var players := model.find_children("*", "AnimationPlayer", true, false)
	held.spare = str(ROLE_TOOLS.get(role, "")) if native_props else ""
	held.item = str(model.get_meta(HELD_META, ""))
	held.offhand = str(OFFHAND.get(role, ""))
	held.setup(skeleton, players[0] as AnimationPlayer if not players.is_empty() else null, hands)
	model.set_meta(HELD_NODE_META, held)


static func set_held_item(model: Node3D, item: String) -> void:
	if not is_instance_valid(model) or str(model.get_meta(HELD_META, "--")) == item:
		return
	var held := held_node(model)
	if held == null:
		return
	model.set_meta(HELD_META, item)
	held.hold(item, held.spare)


static func held_node(model: Node3D) -> HeldItem:
	return model.get_meta(HELD_NODE_META, null) as HeldItem if model.has_meta(HELD_NODE_META) else null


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


# All bodies share the rig with the clips, swimming and cloth.
static func _body(skeleton: Skeleton3D, source: Array, look: Dictionary, clothing: String, hero: bool, undressed: bool, livery := "") -> void:
	var body := MeshInstance3D.new()
	body.name = PART_PREFIX + "Body"
	var original: Mesh = source[0]
	if undressed:
		if not _heads.has(original):
			_heads[original] = _head_only(original, source[1], skeleton)
		body.mesh = _heads[original]
	else:
		body.mesh = original
	body.skin = source[1]
	body.skeleton = ^".."
	skeleton.add_child(body)

	var outfit: Dictionary = Looks.OUTFITS.get(clothing, {})
	var palette := {
		"skin": Color(Looks.SKIN_COLORS[look.skin]) / SKIN_BASE,
		"hair": Color(Looks.HAIR_COLORS[look.hair_color]) / HAIR_BASE,
	}
	if not outfit.is_empty():
		palette.cloth = Color(outfit.torso) / Color("3b5758") if hero else Color(outfit.torso).lightened(0.33)
		palette.legs = Color(outfit.legs) / Color("443d36")
	_dye(body, palette)
	if outfit.is_empty() and not livery.is_empty():
		wear_livery(body, livery)
	if undressed:
		_undressed_body(skeleton, look, wears_shorts(clothing))


## Redyes the cloth of a person, flag or awning in the color of a clan. An empty clan restores it.
static func wear_livery(body: MeshInstance3D, clan: String, surface := "cloth") -> void:
	for index in body.mesh.get_surface_count():
		var material := body.mesh.surface_get_material(index) as BaseMaterial3D
		if material == null or material.resource_name != surface:
			continue
		if clan.is_empty():
			body.set_surface_override_material(index, null)
			continue
		var liveries: Dictionary = _dyes.get_or_add(material, {})
		if not liveries.has(clan):
			var dyed := ShaderMaterial.new()
			dyed.shader = LIVERY
			dyed.set_shader_parameter("dye", Clans.color(clan))
			dyed.set_shader_parameter("grain", material.albedo_texture)
			dyed.set_shader_parameter("relief", material.normal_texture)
			dyed.set_shader_parameter("relief_depth", material.normal_scale)
			dyed.set_shader_parameter("crimson_only", material.resource_name == "base")
			liveries[clan] = dyed
		body.set_surface_override_material(index, liveries[clan])


static func _dye(body: MeshInstance3D, palette: Dictionary) -> void:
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


# The bare body shares the rig, so it bends with every clip.
static func _undressed_body(skeleton: Skeleton3D, look: Dictionary, shorts: bool) -> void:
	var source := _body_source("bare_f" if look.gender == 1 else "bare_m")
	if source.is_empty():
		return
	var bare := MeshInstance3D.new()
	bare.name = PART_PREFIX + "Bare"
	bare.mesh = source[0]
	bare.skin = source[1]
	bare.skeleton = ^".."
	skeleton.add_child(bare)
	_dye(bare, {"skin": Color(Looks.SKIN_COLORS[look.skin]) / SKIN_BASE})
	if shorts:
		var cloth := MeshInstance3D.new()
		cloth.name = PART_PREFIX + "Shorts"
		cloth.mesh = Shorts.worn(source[0])
		cloth.skin = source[1]
		cloth.skeleton = ^".."
		skeleton.add_child(cloth)


static func _hide_rig_mesh(skeleton: Skeleton3D) -> void:
	for node in skeleton.get_children():
		if node is MeshInstance3D and not node.name.begins_with(PART_PREFIX):
			node.hide()


## Chains of cloth joints that the body really uses, such as "Skirt" and "Cloak".
static func _cloth_of(source: Array) -> PackedStringArray:
	var mesh: Mesh = source[0]
	if _cloth.has(mesh):
		return _cloth[mesh]
	var skin: Skin = source[1]
	var found := PackedStringArray()
	var used := {}
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		for entry in bones.size():
			if weights[entry] > 0.05:
				used[bones[entry]] = true
	for index: int in used:
		var kind := String(skin.get_bind_name(index)).left(5)
		if kind in ["Skirt", "Cloak"] and kind not in found:
			found.append(kind)
	_cloth[mesh] = found
	return found


## The head of a hero with the neck and every strand of hair. Beards and long hair hang on the neck and chest bones.
static func _head_only(source: Mesh, skin: Skin, skeleton: Skeleton3D) -> ArrayMesh:
	var result := ArrayMesh.new()
	if skin == null:
		return result
	var head := {}
	var head_and_neck := {}
	for index in skin.get_bind_count():
		var bone := String(skin.get_bind_name(index))
		if bone.is_empty() and skin.get_bind_bone(index) >= 0:
			bone = skeleton.get_bone_name(skin.get_bind_bone(index))
		if bone == "Head":
			head[index] = true
		if bone in ["Head", "Neck"]:
			head_and_neck[index] = true
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		if arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_WEIGHTS] == null:
			continue
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var material := source.surface_get_material(surface)
		var paint := material.resource_name if material != null else ""
		var selected_binds := head_and_neck if paint == "skin" else head
		var needed := HEAD_SKIN_WEIGHT if paint == "skin" else 0.98
		var selected_vertices := PackedByteArray()
		selected_vertices.resize(vertices.size())
		for vertex in vertices.size():
			var selected_weight := 0.0
			for entry in range(vertex * 4, vertex * 4 + 4):
				if selected_binds.has(bones[entry]):
					selected_weight += weights[entry]
			selected_vertices[vertex] = int(paint == "hair" or selected_weight > needed)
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
