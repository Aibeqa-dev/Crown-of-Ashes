extends Node
## Experimental look of the residents in World3D: men and women with their own faces, hair, clothes, height and way of standing.
## It uses the bodies the game already has. Roles keep their clothes, because the player tells the trades apart by them.
## Removing the node lets the game dress everyone again.
##
## var people := PeopleOverhaul.attach(view)

const PeopleOverhaul = preload("res://GraphicsOverhaul/People/people_overhaul.gd")
const StandingPoses = preload("res://GraphicsOverhaul/People/standing_poses.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const Looks = preload("res://art/character_sprites.gd")
const Motion = preload("res://scripts/asset_motion_3d.gd")
const SEARCH_SECONDS := 0.25
const DRESSED := &"people_overhaul"
const OWN_SCALE := &"people_overhaul_scale"
const OWN_IDLE := &"people_overhaul_idle"
const STANCE := &"people_overhaul_stance"
# Men whose names end like the names of women.
const MEN := ["Савва", "Никита", "Илья", "Фома", "Лука", "Кузьма", "Данила", "Savva", "Nikita", "Ilya", "Foma", "Luka"]
## Plant dyes: madder, woad, weld, walnut, moss, undyed wool, rust and lichen.
const DYES: Array[Color] = [
	Color("5e2c26"), Color("33465a"), Color("76602f"), Color("453529"), Color("414c2f"), Color("706654"), Color("66432a"), Color("4c3d4b"),
]
const LEGWEAR: Array[Color] = [Color("443d36"), Color("5c5040"), Color("3a3f45"), Color("6b5a44")]
# Paint of the cloth on the shared bodies.
const TUNIC_BASE := Color("3b5758")
const SHIRT_BASE := Color("8d8577")
const LEGS_BASE := Color("443d36")
const WAIST := 0.94
# A stronger tint would make the seams and hems glow.
const MOST_TINT := 1.9
const GOWN := 1.75
const GOWN_WIDTH := 0.80

static var _parts: Dictionary[String, Mesh] = {}

var enabled := true:
	set(value):
		if enabled == value:
			return
		enabled = value
		if _view == null:
			return
		for entity in _residents():
			if enabled:
				_dress(entity)
			else:
				_undress(entity)

var _view: Node3D
var _until_search := 0.0
## Hair color and dye by resident.
var _colors_of: Dictionary[String, Vector2i] = {}

static func attach(view: Node3D) -> Node:
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		return null
	var node := PeopleOverhaul.new()
	node.name = "PeopleOverhaul"
	node._view = view
	node.process_priority = view.process_priority + 70
	view.add_child(node)
	var model: Node3D = view._models.instantiate_model("worker", true)
	var player := Motion.player_for(model)
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	if player != null and player.has_animation(&"Idle") and not rigs.is_empty():
		StandingPoses.prepare(rigs[0], player.get_animation(&"Idle"))
	model.free()
	return node

func _exit_tree() -> void:
	if enabled:
		for entity in _residents():
			_undress(entity)

func _process(delta: float) -> void:
	if not enabled:
		return
	_until_search -= delta
	if _until_search > 0.0:
		return
	_until_search = SEARCH_SECONDS
	for entity in _residents():
		_dress(entity)

func _residents() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for entity: Dictionary in _view._entities.values():
		if entity.group == "npcs" and is_instance_valid(entity.get("visual")) and entity.visual.has_meta(Avatar.LOOK_META):
			found.append(entity)
	return found

func _dress(entity: Dictionary) -> void:
	var model: Node3D = entity.visual
	var data: Dictionary = _view._frame.get("npcs", {}).get(entity.id, {})
	if data.is_empty():
		return
	# The game rewrites the look when the role or the clothes change.
	var look := str(model.get_meta(Avatar.LOOK_META))
	if str(model.get_meta(DRESSED, "")) != look:
		model.set_meta(DRESSED, look)
		_clothe(entity, data)
	_stand(entity)

func _undress(entity: Dictionary) -> void:
	var model: Node3D = entity.visual
	if not model.has_meta(DRESSED):
		return
	model.remove_meta(DRESSED)
	if model.has_meta(OWN_SCALE):
		model.scale = model.get_meta(OWN_SCALE)
		model.remove_meta(OWN_SCALE)
	if model.has_meta(OWN_IDLE):
		_set_idle(entity.animation, model.get_meta(OWN_IDLE))
		model.remove_meta(OWN_IDLE)
		model.remove_meta(STANCE)
	# With both notes gone the game dresses the person with its next snapshot.
	model.remove_meta(Avatar.LOOK_META)
	entity.look = ""

static func is_woman(name: String) -> bool:
	return name.right(1) in ["а", "я", "a"] and name not in MEN

## Hair and dye of a resident. Neighbors of the same sex get another dye as long as there are enough of them.
func _colors(id: String) -> Vector2i:
	if _colors_of.has(id):
		return _colors_of[id]
	var npcs: Dictionary = _view._frame.get("npcs", {})
	var ids := npcs.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	for other: String in ids:
		if _colors_of.has(other):
			continue
		var woman := is_woman(str(npcs[other].get("name", "")))
		var free := range(DYES.size())
		for known: String in _colors_of:
			if free.size() > 1 and npcs.has(known) and is_woman(str(npcs[known].get("name", ""))) == woman:
				free.erase(_colors_of[known].y)
		var seed_value := absi(hash([other, "look"]))
		_colors_of[other] = Vector2i(seed_value / 19 % Looks.HAIR_COLORS.size(), free[seed_value / 11 % free.size()])
	return _colors_of[id]

func _clothe(entity: Dictionary, data: Dictionary) -> void:
	var model: Node3D = entity.visual
	var skeleton: Skeleton3D = model.get_meta(Avatar.RIG_META)
	var body := skeleton.get_node_or_null(Avatar.PART_PREFIX + "Body") as MeshInstance3D
	if body == null:
		return
	var seed_value := absi(hash([entity.id, "look"]))
	var woman := is_woman(str(data.get("name", "")))
	var look := Looks.normalized(_view._resident_look(entity.id))
	look.gender = int(woman)
	look.hair_style = seed_value % Looks.HAIR_STYLES
	var colors := _colors(entity.id)
	look.hair_color = colors.x
	if not model.has_meta(OWN_SCALE):
		model.set_meta(OWN_SCALE, model.scale)
		var height := lerpf(0.94, 1.0, float(seed_value / 7 % 100) / 99.0) if woman else lerpf(0.98, 1.06, float(seed_value / 7 % 100) / 99.0)
		model.scale = Avatar.visual_scale(look) * height
	var role := "lumberjack" if data.get("role") == "lumberjack" else str(entity.spec)
	var dye := DYES[colors.y]
	var legs := LEGWEAR[seed_value / 13 % LEGWEAR.size()]
	if role == "guard":
		return
	if role != "worker" and ResourceLoader.exists(Avatar.ART % role, "PackedScene"):
		# Trades are told apart by their clothes, so only the shade differs.
		if str(data.get("clothing", "")).is_empty():
			Avatar._dye(body, {"cloth": Color.WHITE.lerp(_ratio(dye, Color("77705f")), 0.45), "legs": _ratio(legs, LEGS_BASE)})
		return
	var hero := Avatar._body_source("hero_%s%d" % ["f" if woman else "m", look.hair_style])
	var worker := Avatar._body_source("worker")
	if hero.is_empty() or worker.is_empty():
		return
	var tones := {"skin": Color(Looks.SKIN_COLORS[look.skin]) / Avatar.SKIN_BASE, "hair": Color(Looks.HAIR_COLORS[look.hair_color]) / Avatar.HAIR_BASE}
	var tunic := woman or seed_value / 17 % 2 == 0
	if str(data.get("clothing", "")).is_empty():
		tones.cloth = _ratio(dye, TUNIC_BASE if tunic else SHIRT_BASE)
		tones.legs = _ratio(legs, LEGS_BASE)
	else:
		var outfit: Dictionary = Looks.OUTFITS.get(data.clothing, {})
		if not outfit.is_empty():
			tones.cloth = Color(outfit.torso) / TUNIC_BASE if tunic else Color(outfit.torso).lightened(0.33)
			tones.legs = Color(outfit.legs) / LEGS_BASE
	for index in body.get_surface_override_material_count():
		body.set_surface_override_material(index, null)
	if tunic:
		body.mesh = _part("gown" if woman else "tunic", hero, skeleton)
		body.skin = hero[1]
	else:
		body.mesh = _part("shirt", worker, skeleton)
		body.skin = worker[1]
		var head := MeshInstance3D.new()
		head.name = Avatar.PART_PREFIX + "Head"
		head.mesh = _part("head", hero, skeleton)
		head.skin = hero[1]
		head.skeleton = ^".."
		skeleton.add_child(head)
		Avatar._dye(head, tones)
	Avatar._dye(body, tones)
	skeleton.set_meta(Avatar.CLOTH_META, Avatar._cloth_of([body.mesh, body.skin]))

## The tint that turns one paint into another. Light mixes in linear values, and the material takes the tint in sRGB.
static func _ratio(wanted: Color, base: Color) -> Color:
	var to := wanted.srgb_to_linear()
	var from := base.srgb_to_linear()
	var ratio := Vector3(to.r / from.r, to.g / from.g, to.b / from.b)
	# A dye that is too bright gets darker as a whole. Cutting one channel would turn yellow into green.
	ratio *= minf(1.0, MOST_TINT / maxf(ratio.x, maxf(ratio.y, ratio.z)))
	return Color(ratio.x, ratio.y, ratio.z).linear_to_srgb()

## A body of the game without what a villager would not wear. Made once per body.
static func _part(kind: String, source: Array, skeleton: Skeleton3D) -> Mesh:
	var key := "%s:%s" % [kind, source[0].get_instance_id()]
	if not _parts.has(key):
		_parts[key] = Avatar._head_only(source[0], source[1], skeleton) if kind == "head" \
			else _tailor(source[0], source[1], kind)
	return _parts[key]

## Takes off the cloak of a hero, or the head of a worker. A gown reaches further down.
static func _tailor(source: Mesh, skin: Skin, kind: String) -> ArrayMesh:
	var cloak := {}
	var skirt := {}
	var head := {}
	for bind in skin.get_bind_count():
		var bone := String(skin.get_bind_name(bind))
		if bone.begins_with("Cloak"):
			cloak[bind] = true
		elif bone.begins_with("Skirt"):
			skirt[bind] = true
		elif bone == "Head":
			head[bind] = true
	var result := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var material := source.surface_get_material(surface)
		var name := material.resource_name if material != null else ""
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var gone := PackedByteArray()
		gone.resize(vertices.size())
		for vertex in vertices.size():
			var share := Vector3.ZERO
			for entry in range(vertex * 4, vertex * 4 + 4):
				var bind := bones[entry]
				share += Vector3(float(cloak.has(bind)), float(head.has(bind)), float(skirt.has(bind))) * weights[entry]
			if kind == "shirt":
				gone[vertex] = int(share.y > (Avatar.NECK_WEIGHT if name == "skin" else 0.98))
				continue
			gone[vertex] = int(share.x > 0.3)
			if kind == "gown" and name == "cloth" and share.z > 0.02 and vertices[vertex].y < WAIST:
				var loose := clampf(share.z * 1.5, 0.0, 1.0)
				var depth := (WAIST - vertices[vertex].y) * lerpf(1.0, GOWN, loose)
				var width := lerpf(1.0, GOWN_WIDTH, loose * smoothstep(0.15, 0.6, depth))
				vertices[vertex] = Vector3(vertices[vertex].x * width, maxf(0.10, WAIST - depth), vertices[vertex].z * width)
		var kept := PackedInt32Array()
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for entry in range(0, indices.size(), 3):
			var lost := gone[indices[entry]] + gone[indices[entry + 1]] + gone[indices[entry + 2]]
			if lost < (3 if kind == "shirt" else 1):
				kept.append_array(indices.slice(entry, entry + 3))
		if kept.is_empty():
			continue
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_INDEX] = kept
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		result.surface_set_material(result.get_surface_count() - 1, material)
	return result

func _stand(entity: Dictionary) -> void:
	var model: Node3D = entity.visual
	var player: AnimationPlayer = entity.animation
	if not is_instance_valid(player) or not player.has_animation(&"Idle") or entity.spec == "guard":
		return
	var held := Avatar.held_node(model)
	var armed := held != null and not (held.item.is_empty() and held.spare.is_empty())
	var stance := "%s%d" % [armed, absi(hash([entity.id, "stance"]))]
	if str(model.get_meta(STANCE, "")) == stance:
		return
	model.set_meta(STANCE, stance)
	if not model.has_meta(OWN_IDLE):
		model.set_meta(OWN_IDLE, player.get_animation(&"Idle"))
	_set_idle(player, StandingPoses.clip(model.get_meta(Avatar.RIG_META), model.get_meta(OWN_IDLE), armed, absi(hash([entity.id, "stance"]))))

static func _set_idle(player: AnimationPlayer, clip: Animation) -> void:
	if not is_instance_valid(player):
		return
	var library := Motion.local_library(player, &"")
	var standing := player.current_animation == &"Idle"
	if library.has_animation(&"Idle"):
		library.remove_animation(&"Idle")
	library.add_animation(&"Idle", clip)
	if standing:
		player.play(&"Idle", 0.3)
		player.seek(fmod(float(player.get_instance_id() % 997), clip.length), true)
