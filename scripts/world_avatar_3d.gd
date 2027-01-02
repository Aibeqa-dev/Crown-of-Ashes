extends RefCounted

const Looks = preload("res://art/character_sprites.gd")
const HeldItem = preload("res://scripts/held_item_3d.gd")
const Clans = preload("res://scripts/clans.gd")
const Shorts = preload("res://scripts/shorts_3d.gd")
const Gear = preload("res://scripts/hero_gear.gd")
const LIVERY = preload("res://art/ash/livery.gdshader")
const ART := "res://art/ash/people/%s.glb"
const GEAR_ART := "res://art/ash/gear/%s.glb"
const LOOKS_ART := "res://art/ash/looks/%s"
## How the files of a man and of a woman are marked.
const SEXES := ["m", "f"]
# The armour is fitted to a head whose skin ends here, for a man and for a woman. Heroes differ with their hair.
const GEAR_CROWN := [1.589, 1.601]
# The helmets are fitted to a face that reaches this far forward. Below the jaw the neck stays where it is.
const GEAR_NOSE := 0.159
const GEAR_NECK := Vector2(1.30, 1.42)
# The neck is nowhere wider than this to each side.
const NECK_SIDE := 0.12
# These are worn over the clothes that the hero already has.
const SMALL_GEAR := ["head", "amulet", "ring_left", "ring_right"]
# With a helmet only the hair of the face is left: below the rim, in front and between the cheeks.
const HELMET_RIM := 1.519
const FACE_HAIR := Vector2(0.075, 0.030)
# Ears would stick out of a helmet.
const EARS := Vector2(0.084, 1.40)
const HERO_HEIGHT := 0.90
## Cloaks of fur hide the cape and the back.
const FURS := ["wolf_mantle", "bear_cloak"]
const STANDING_HEIGHT := 1.619
# How much the shortest and the tallest hero differ from the usual height.
const TALLER := 0.06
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
	"commander": "iron_sword", "rival": "raid_axe", "sentry": "spear", "enforcer": "iron_sword", "elshibek": "iron_sword",
	"gulzhan": "ladle",
}
# What a role carries on the left arm besides the weapon.
const OFFHAND := {"shieldman": "raid_shield"}
const RAIDER_BODY := {
	"berserker": "boss_ragna", "sapper": "miner", "armored": "commander",
	"standard_bearer": "swordsman", "drummer": "smith", "ladderman": "builder",
}
# What a role shows in place of the weapon it fights with. The rules of the fight do not change.
const WEAPON_LOOKS := {"rival": {"stone_knife": "raid_axe"}}

static var _bodies: Dictionary[String, Array] = {}
static var _dyes: Dictionary[BaseMaterial3D, Dictionary] = {}
static var _heads: Dictionary[Mesh, ArrayMesh] = {}
# Bare skin inside the boots, the gloves, the mail and the pelt. The neck stays above the collar.
const BOOT_TOP := 0.20
const GLOVE := Vector2(0.36, 0.97)
const TRUNK := 0.24
const MAIL_HEM := 0.90
const PELT_HEM := 1.25
const COLLAR := 1.32
const NECK := Vector2(0.07, 1.44)
static var _faces: Dictionary[String, ArrayMesh] = {}
static var _fits: Dictionary[Mesh, Vector2] = {}
static var _face_sheets: Dictionary[Vector3i, Texture2D] = {}
static var _cloth: Dictionary[Mesh, PackedStringArray] = {}


static func is_undressed(data: Dictionary) -> bool:
	return (int(data.get("respawns", 0)) > 0 or bool(data.get("bare", false))) and str(data.get("clothing", "")).is_empty()

## Shorts leave the chest and the arms bare, so the hero keeps the bare body.
static func wears_shorts(clothing: String) -> bool:
	return clothing == "shorts"


static func visual_scale(appearance: Dictionary = {}) -> Vector3:
	var look := Looks.normalized(appearance)
	var width := lerpf(0.88, 1.12, float(look.build) / 100.0)
	var tall := lerpf(-TALLER, TALLER, float(look.height) / 100.0)
	width *= 1.0 + tall * 0.5
	return Vector3(width, 1.0 + tall, width) * HEIGHT_SCALE


static func appearance_key(data: Dictionary, role := "") -> String:
	var look := Looks.normalized(data.get("appearance", data))
	var clothing := str(data.get("clothing", ""))
	var key := "%d:%d:%d:%d:%d:%s" % [look.gender, look.build, look.skin, look.hair_style, look.hair_color,
		clothing if Looks.OUTFITS.has(clothing) else ""]
	if role.is_empty():
		key += ":%d:%d:%d:%d:%d" % [look.height, look.beard, look.eyes, look.paint, look.cloth]
	if role.is_empty() and is_undressed(data):
		key += ":undressed"
	if role.is_empty():
		var worn: Dictionary = data.get("gear", {})
		for slot: String in Gear.SLOTS:
			if worn.has(slot):
				key += "+" + str(worn[slot])
	return key if role.is_empty() else key + ":" + role


static func apply(model: Node3D, appearance: Dictionary, clothing: String, role := "", native_props := false, undressed := false, livery := "", gear := {}) -> void:
	if not is_instance_valid(model):
		return
	var key := appearance_key({"appearance": appearance, "clothing": clothing, "respawns": int(undressed), "gear": gear}, role) + livery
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
	var kind := _hero_body(look) if hero else role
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
	var cloth := PackedStringArray()
	if hero and not gear.is_empty():
		cloth = _armoured_body(skeleton, source, look, clothing, bare, gear)
	else:
		_body(skeleton, source, look, clothing, hero, bare, livery)
		if not bare:
			cloth = _cloth_of(source)
		if hero:
			for part: Array in _head_parts(look, false):
				_hang(skeleton, "Hair", part[0], part[1], _palette(look, clothing, true))
	model.set_meta(LOOK_META, key)
	skeleton.set_meta(CLOTH_META, cloth)
	var hands: Dictionary[String, BoneAttachment3D] = {"L": _attach(skeleton, "PalmL"), "R": _attach(skeleton, "PalmR")}
	var held := HeldItem.new()
	held.name = PART_PREFIX + "Held"
	skeleton.add_child(held)
	var players := model.find_children("*", "AnimationPlayer", true, false)
	held.spare = str(ROLE_TOOLS.get(role, "")) if native_props else ""
	held.item = str(model.get_meta(HELD_META, ""))
	held.offhand = str(OFFHAND.get(role, ""))
	held.looks = WEAPON_LOOKS.get(role, {})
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


## Loads bodies and what they hold ahead of time, so that nobody waits for a file when somebody comes into view.
static func prepare(kinds: Array, tools: Array) -> void:
	for kind: String in kinds:
		var source := _body_source(kind)
		if not source.is_empty():
			# Reading the mesh back from the graphics card stops the picture.
			_cloth_of(source)
	for tool: String in tools:
		HeldItem._scene(tool)


## A hero who falls wakes up in shorts. The bare body is cut out of the dressed one, which takes too long for a battle.
static func prepare_heroes(skeleton: Skeleton3D) -> void:
	for sex: String in SEXES:
		prepare_bare(sex)
		for style in Looks.HAIR_STYLES:
			prepare_hero(sex, style, skeleton)


static func prepare_bare(sex: String) -> void:
	var bare := _body_source("bare_" + sex)
	if not bare.is_empty():
		_cloth_of(bare)
		Shorts.worn(bare[0])


static func prepare_hero(sex: String, style: int, skeleton: Skeleton3D) -> void:
	_head_parts({"gender": int(sex == "f"), "hair_style": style, "beard": 0}, false)
	if style >= Looks.LOOSE_HAIR:
		return
	var hero := _body_source("hero_%s%d" % [sex, style])
	if hero.is_empty():
		return
	_cloth_of(hero)
	if not _heads.has(hero[0]):
		_heads[hero[0]] = _head_only(hero[0], hero[1], skeleton)


## Haircuts from LOOSE_HAIR on sit on the shaved head.
static func _hero_body(look: Dictionary) -> String:
	return "hero_%s%d" % [_sex(look), mini(look.hair_style, Looks.LOOSE_HAIR - 1)]


static func _sex(look: Dictionary) -> String:
	return "f" if look.gender == 1 else "m"


## The beard and the loose haircut of a hero as pairs of mesh and skin. A helmet hides the haircut but not the beard.
static func _head_parts(look: Dictionary, helmet: bool) -> Array[Array]:
	var kinds := PackedStringArray()
	if look.beard > 0:
		kinds.append("beard%d_%s" % [look.beard, _sex(look)])
	if look.hair_style >= Looks.LOOSE_HAIR and not helmet:
		kinds.append("hair%d_%s" % [look.hair_style, _sex(look)])
	var parts: Array[Array] = []
	for kind: String in kinds:
		var source: Array = _bodies[kind] if _bodies.has(kind) else _load_body(kind, LOOKS_ART % (kind + ".glb"))
		if not source.is_empty():
			parts.append(source)
	return parts


static func _hang(skeleton: Skeleton3D, part_name: String, mesh: Mesh, skin: Skin, palette: Dictionary) -> void:
	var part := MeshInstance3D.new()
	part.name = PART_PREFIX + part_name
	part.mesh = mesh
	part.skin = skin
	part.skeleton = ^".."
	skeleton.add_child(part, true)
	_dye(part, palette)


static func _body_source(kind: String) -> Array:
	if RAIDER_BODY.has(kind):
		return _body_source(RAIDER_BODY[kind])
	if _bodies.has(kind):
		return _bodies[kind]
	return _load_body(kind, ART % kind)


static func _load_body(kind: String, path: String) -> Array:
	if not ResourceLoader.exists(path, "PackedScene") and kind != "worker" \
			and not path.begins_with(GEAR_ART.get_base_dir()) and not path.begins_with(LOOKS_ART.get_base_dir()):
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

	_dye(body, _palette(look, clothing, hero))
	if not Looks.OUTFITS.has(clothing) and not livery.is_empty():
		wear_livery(body, livery)
	if undressed:
		_undressed_body(skeleton, look, wears_shorts(clothing))


static func _palette(look: Dictionary, clothing: String, hero: bool) -> Dictionary:
	var palette := {
		"skin": Color(Looks.SKIN_COLORS[look.skin]) / SKIN_BASE,
		# In linear light, or grey hair turns blue and fair hair green.
		"hair": (Color(Looks.HAIR_COLORS[look.hair_color]).srgb_to_linear() / HAIR_BASE.srgb_to_linear()).linear_to_srgb(),
	}
	if hero and (look.eyes > 0 or look.paint > 0):
		palette.face = Vector3i(look.gender, look.eyes, look.paint)
	var outfit: Dictionary = Looks.OUTFITS.get(clothing, {})
	if not outfit.is_empty():
		palette.cloth = Color(outfit.torso) / Color("3b5758") if hero else Color(outfit.torso).lightened(0.33)
		palette.legs = Color(outfit.legs) / Color("443d36")
	# Plain clothes come in the colour that the hero has chosen. Leather and padding keep their own.
	if hero and look.cloth > 0 and clothing in ["", "clothing"]:
		palette.cloth = Color(Looks.CLOTH_COLORS[look.cloth]) / Color(Looks.CLOTH_COLORS[0])
	return palette


## Clothes and armour of a hero, layer by layer. A piece of armour takes the place of the clothes in its slot.
static func gear_layers(gear: Dictionary, bare: bool) -> PackedStringArray:
	var layers := PackedStringArray()
	if not bare:
		layers.append("under")
		if not gear.has("chest"):
			layers.append("vest")
			if not gear.has("shoulders"):
				layers.append("shoulders")
		if gear.get("shoulders") not in FURS:
			layers.append("cape_plate" if gear.has("chest") else "cape")
		if not gear.has("feet"):
			layers.append("shoes")
		if not gear.has("hands"):
			layers.append("wraps")
	for slot: String in Gear.SLOTS:
		if not gear.has(slot):
			continue
		var piece := str(gear[slot])
		# A necklace lies on the skin, on the clothes or on the plates.
		if slot == "amulet":
			piece += "_plate" if gear.has("chest") else ("_bare" if bare else "")
		layers.append(piece)
	return layers


## Dresses a hero who wears armour. Returns the chains of cloth that move.
static func _armoured_body(skeleton: Skeleton3D, source: Array, look: Dictionary, clothing: String, bare: bool, gear: Dictionary) -> PackedStringArray:
	var dressed := not bare and gear.keys().all(func(slot: String) -> bool: return slot in SMALL_GEAR)
	var face := MeshInstance3D.new()
	face.name = PART_PREFIX + "Body"
	face.mesh = _face_of(source[0], look, gear.has("head"), dressed, bare)
	face.skin = source[1]
	face.skeleton = ^".."
	skeleton.add_child(face)
	var palette := _palette(look, clothing, true)
	_dye(face, palette)
	var fit := _head_fit(source[0], look)
	for part: Array in _head_parts(look, gear.has("head")):
		_hang(skeleton, "Hair", _fitted(part[0], fit), part[1], palette)
	if bare:
		_undressed_body(skeleton, look, wears_shorts(clothing), gear)
	var cloth := _cloth_of(source) if dressed else PackedStringArray()
	for layer: String in gear_layers(gear, bare):
		if dressed:
			if not Gear.ITEMS.has(layer.trim_suffix("_plate")):
				continue
			# A necklace lies on top of the thick clothes, like on plates.
			if layer == str(gear.get("amulet", "")):
				layer += "_plate"
		var kind := "%s_%s" % [layer, "f" if look.gender == 1 else "m"]
		var piece: Array = _bodies[kind] if _bodies.has(kind) else _load_body(kind, GEAR_ART % kind)
		if piece.is_empty():
			continue
		var part := MeshInstance3D.new()
		part.name = PART_PREFIX + "Gear_" + layer
		part.mesh = piece[0]
		part.skin = piece[1]
		part.skeleton = ^".."
		skeleton.add_child(part)
		if not Gear.ITEMS.has(layer):
			_dye(part, palette)
		for chain: String in _cloth_of(piece):
			if chain not in cloth:
				cloth.append(chain)
	return cloth


## The head of a hero at the height that the armour is made for, with the clothes or without them.
## A helmet leaves only brows and beard of the hair.
## Beside a bare body it ends at the neck: the arms under the sleeves are wider than bare arms and would stick out.
static func _face_of(original: Mesh, look: Dictionary, helmet: bool, dressed := false, bare := false) -> ArrayMesh:
	var key := "%d:%s:%s:%s" % [original.get_instance_id(), helmet, dressed, bare]
	if _faces.has(key):
		return _faces[key]
	var fit := _head_fit(original, look)
	var result := ArrayMesh.new()
	for surface in original.get_surface_count():
		var kind := _surface_name(original, surface)
		var head := kind in ["skin", "eye", "hair"]
		if not head and not dressed:
			continue
		var arrays := original.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for index in vertices.size():
			vertices[index] = _fit(vertices[index], fit, head)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		if bare and kind == "skin":
			var neck := func(index: int) -> bool:
				return vertices[index].y > GEAR_NECK.x and absf(vertices[index].x) < NECK_SIDE
			arrays[Mesh.ARRAY_INDEX] = _faces_where(arrays[Mesh.ARRAY_INDEX], neck)
		if helmet and head and kind != "eye":
			var shown := func(index: int) -> bool:
				var place := vertices[index]
				if kind == "skin":
					return absf(place.x) < EARS.x or place.y < EARS.y
				return place.y < HELMET_RIM and absf(place.x) < FACE_HAIR.x and place.z > FACE_HAIR.y
			var kept := _faces_where(arrays[Mesh.ARRAY_INDEX], shown)
			if kept.is_empty():
				continue
			arrays[Mesh.ARRAY_INDEX] = kept
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		result.surface_set_material(result.get_surface_count() - 1, original.surface_get_material(surface))
	_faces[key] = result
	return result


## How far the head of a body must rise, as a factor, and move forward to meet the armour.
static func _head_fit(original: Mesh, look: Dictionary) -> Vector2:
	if _fits.has(original):
		return _fits[original]
	var crown := 0.0
	var nose := -INF
	for surface in original.get_surface_count():
		if _surface_name(original, surface) == "skin":
			for vertex: Vector3 in original.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				crown = maxf(crown, vertex.y)
				if vertex.y > GEAR_NECK.y:
					nose = maxf(nose, vertex.z)
	_fits[original] = Vector2(float(GEAR_CROWN[look.gender]) / crown if crown > 0.0 else 1.0,
		GEAR_NOSE - nose if nose > 0.0 else 0.0)
	return _fits[original]


static func _fit(place: Vector3, fit: Vector2, head: bool) -> Vector3:
	place.y *= fit.x
	if head:
		place.z += fit.y * smoothstep(GEAR_NECK.x, GEAR_NECK.y, place.y)
	return place


## A beard or a haircut moved together with the head that wears armour.
static func _fitted(original: Mesh, fit: Vector2) -> ArrayMesh:
	var key := "%d:fitted" % original.get_instance_id()
	if not _faces.has(key):
		var result := ArrayMesh.new()
		for surface in original.get_surface_count():
			var arrays := original.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for index in vertices.size():
				vertices[index] = _fit(vertices[index], fit, true)
			arrays[Mesh.ARRAY_VERTEX] = vertices
			result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			result.surface_set_material(result.get_surface_count() - 1, original.surface_get_material(surface))
		_faces[key] = result
	return _faces[key]


static func _faces_where(indices: PackedInt32Array, shown: Callable) -> PackedInt32Array:
	var kept := PackedInt32Array()
	for corner in range(0, indices.size(), 3):
		if shown.call(indices[corner]) and shown.call(indices[corner + 1]) and shown.call(indices[corner + 2]):
			kept.append_array([indices[corner], indices[corner + 1], indices[corner + 2]])
	return kept


## A bare body without what closed armour hides, so that no heel or shoulder sticks out.
static func _bare_beside(original: Mesh, gear: Dictionary) -> ArrayMesh:
	var booted := gear.has("feet")
	var gloved := gear.has("hands")
	# The lowest covered place of the trunk.
	var trunk := INF
	if gear.get("chest") == "iron_armor":
		trunk = MAIL_HEM
	elif gear.get("shoulders") in FURS:
		trunk = PELT_HEM
	var helmeted := gear.has("head")
	var key := "%d:%s:%s:%s:%s" % [original.get_instance_id(), booted, gloved, trunk, helmeted]
	if _faces.has(key):
		return _faces[key]
	var result := ArrayMesh.new()
	for surface in original.get_surface_count():
		var arrays := original.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var shown := func(index: int) -> bool:
			var place := vertices[index]
			if booted and place.y < BOOT_TOP:
				return false
			if helmeted and place.y > GEAR_NECK.y:
				return false
			var side := absf(place.x)
			if gloved and side > GLOVE.x and place.y < GLOVE.y:
				return false
			return side > TRUNK or place.y < trunk or place.y > (COLLAR if side < NECK.x else NECK.y)
		var kept := _faces_where(arrays[Mesh.ARRAY_INDEX], shown)
		if kept.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = kept
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		result.surface_set_material(result.get_surface_count() - 1, original.surface_get_material(surface))
	_faces[key] = result
	return result


static func _surface_name(mesh: Mesh, surface: int) -> String:
	var material := mesh.surface_get_material(surface)
	return material.resource_name if material != null else ""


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
			dyed.set_shader_parameter("painted_sheet", material.roughness_texture != null)
			liveries[clan] = dyed
		body.set_surface_override_material(index, liveries[clan])


static func _dye(body: MeshInstance3D, palette: Dictionary) -> void:
	for index in body.mesh.get_surface_count():
		var material := body.mesh.surface_get_material(index) as BaseMaterial3D
		if material == null or not palette.has(material.resource_name):
			continue
		var tint: Color = palette[material.resource_name]
		var face: Vector3i = palette.get("face", Vector3i.ZERO) if material.resource_name == "skin" else Vector3i.ZERO
		var key: Variant = tint if face == Vector3i.ZERO else [tint, face]
		var colors: Dictionary = _dyes.get_or_add(material, {})
		if not colors.has(key):
			var dyed := material.duplicate() as BaseMaterial3D
			dyed.albedo_color = tint
			if face != Vector3i.ZERO:
				# Paint lies over the skin, so the tone of the skin does not change it.
				dyed.detail_enabled = true
				dyed.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MIX
				dyed.detail_albedo = _face_sheet(face)
				dyed.detail_normal = material.normal_texture
			colors[key] = dyed
		body.set_surface_override_material(index, colors[key])


## Eye colour and paint of a face in one see-through sheet: gender, eyes and paint.
static func _face_sheet(face: Vector3i) -> Texture2D:
	if _face_sheets.has(face):
		return _face_sheets[face]
	var sheet: Image = null
	var file := LOOKS_ART % ("hero_%s_" % ("f" if face.x == 1 else "m"))
	if face.z > 0:
		sheet = _picture(file + "paint_%d.webp" % face.z)
	if face.y > 0:
		var iris := _picture(file + "iris.webp")
		var spot := iris.get_used_rect()
		var tint := Color(Looks.EYE_COLORS[face.y])
		for y in range(spot.position.y, spot.end.y):
			for x in range(spot.position.x, spot.end.x):
				var pixel := iris.get_pixel(x, y)
				if pixel.a > 0.0:
					iris.set_pixel(x, y, Color(pixel.r * tint.r, pixel.g * tint.g, pixel.b * tint.b, pixel.a))
		if sheet == null:
			sheet = iris
		else:
			sheet.blend_rect(iris, spot, spot.position)
	sheet.fix_alpha_edges()
	sheet.generate_mipmaps()
	_face_sheets[face] = ImageTexture.create_from_image(sheet)
	return _face_sheets[face]


static func _picture(path: String) -> Image:
	var picture := (load(path) as Texture2D).get_image()
	if picture.is_compressed():
		picture.decompress()
	picture.clear_mipmaps()
	picture.convert(Image.FORMAT_RGBA8)
	return picture


# The bare body shares the rig, so it bends with every clip.
static func _undressed_body(skeleton: Skeleton3D, look: Dictionary, shorts: bool, gear := {}) -> void:
	var source := _body_source("bare_f" if look.gender == 1 else "bare_m")
	if source.is_empty():
		return
	var bare := MeshInstance3D.new()
	bare.name = PART_PREFIX + "Bare"
	bare.mesh = source[0] if gear.is_empty() else _bare_beside(source[0], gear)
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
