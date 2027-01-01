extends Node3D
## Keeps tools in a character's hands. The clip decides what is shown: work clips bring their own tool,
## loads take both hands and a shot needs an arrow and a bent string.

const ShieldShards = preload("res://scripts/shield_shards_3d.gd")

const MODEL := "res://art/ash/tools/%s.glb"
const LEFT := ["bow", "bowl", "iron_shield", "shield", "raid_shield", "basket"]
const POLES := ["spear", "fork", "rod", "seer_staff"]
const MODELS := {"iron_shield": "shield", "hand_torch": "torch"}
const WORK := {&"Build": "hammer", &"Chop": "axe", &"Mine": "pickaxe", &"Shoot": "bow", &"Carry": "crate", &"snow/Dig": "shovel", &"snow/Eat": "bowl"}
const CALM := [&"Idle", &"Walk", &"Run"]
## In these clips the shield covers the front, whatever the wrist does. Otherwise it follows the hand.
const COVERED := [&"Idle", &"Walk", &"Run", &"Block", &"Attack", &"Hit"]
# Where the face of the shield looks, in the axes of the body: x to the left, z ahead. The fingers stay behind the boards.
const COVER_FACE := Vector3(0.14, 0.10, 1.0)
const COVER_AHEAD := 0.035
const EMPTY := [&"Death", &"water/Swim", &"water/Tread", &"snow/Sit", &"snow/Talk"]
const BOWL := "res://art/ash/loot/camp_meal.glb"
const BOWL_SCALE := 0.5
## What a hero eats, drinks or winds around the arm is the same model as on the ground.
const LOOT := "res://art/ash/loot/%s.glb"
const IN_BOWLS := ["camp_meal", "meal", "fried_eggs"]
# A tool points along +Y with the edge at +Z. In the hand it leaves on the thumb side, edge to the knuckles.
const GRIP := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
const GRIP_POINT := Vector3(0.0, -0.055, 0.0)
const NOCK := [0.10, 0.17, 0.42, 0.56]
const STRING_TIP := Vector3(0.0, 0.585, -0.108)
const TORCH_TOP := Vector3(0.0, 0.44, 0.0)
const TORCH_FLAME := Vector3(0.34, 0.52, 0.34)
const TORCH_LIGHT := Color("ff9a48")
## The torch that a hero carries for light: how far and how strongly it shines at night and at noon.
const HAND_TORCH := "hand_torch"
const HAND_TORCH_REACH := Vector2(10.0, 4.0)
const HAND_TORCH_POWER := Vector2(5.5, 0.9)
const HAND_TORCH_FALLOFF := 1.15
## The light hangs over the flame, or it would only bleach the grass at the feet.
const HAND_TORCH_LIFT := 0.65
const DYING_FLAME := 0.45

var item := ""
## Used when the character holds nothing of their own, such as the spear of a guard.
var spare := ""
var shown := ""
## Residents need both hands to crawl out of the snow.
var put_away := false
## The bandage, remedy or food that is being used.
var using := ""
## Its flame, when it is not drawn over the world but in a portrait.
var own_flame: ShaderMaterial
## A shield that stays on the left arm while the right hand fights.
var offhand := ""
## The torch in the hand is about to burn out.
var torch_low := false
## Weapons that this character shows as another model.
var looks := {}

var _rig: Skeleton3D
var _player: AnimationPlayer
var _hands: Dictionary[String, BoneAttachment3D] = {}
var _model: Node3D
var _calm := 1.0
var _strings: Array[MeshInstance3D] = []
var _arrow: Node3D
var _guard: Node3D
var _cover := 1.0
## The burning torch of a hero. It moves to the left hand while the right one swings the hammer.
var _torch: Node3D
var _left_torch: Node3D
var _burning := 0.0

## 0 at night, 1 at noon.
static var day := 0.0
static var calm := false
static var _scenes: Dictionary[String, PackedScene] = {}
static var _cord: CylinderMesh
## The living flame of the camp fires. The view shares it, so a torch burns in the same wind and fog.
static var flame: ShaderMaterial
static var _flame_card: QuadMesh

func setup(rig: Skeleton3D, player: AnimationPlayer, hands: Dictionary[String, BoneAttachment3D]) -> void:
	_rig = rig
	_player = player
	_hands = hands
	refresh()

func hold(next: String, role_tool := "") -> void:
	if item == next and spare == role_tool:
		return
	item = next
	spare = role_tool
	refresh()

func is_pole() -> bool:
	return shown in POLES

func is_calm() -> bool:
	return _clip() in CALM

func refresh() -> void:
	var clip := _clip()
	var wanted := str(looks.get(item, item)) if not item.is_empty() else spare
	if put_away:
		wanted = ""
	elif not using.is_empty():
		wanted = using
	elif clip in EMPTY:
		wanted = "" if clip != &"Death" else shown
	elif WORK.has(clip):
		var work: String = WORK[clip]
		# Iron tools stay in the hand when they fit the work.
		wanted = item if item.contains(work) else work
	_show(wanted)
	_show_left_torch(item == HAND_TORCH and clip == &"Build" and not put_away)
	_show_guard(not put_away and clip not in [&"water/Swim", &"water/Tread"])

func _show_guard(on: bool) -> void:
	if offhand.is_empty() or on == is_instance_valid(_guard):
		return
	if not on:
		_guard.queue_free()
		_guard = null
		return
	_guard = ShieldShards.cracked() if offhand == "raid_shield_cracked" else _scene(offhand).instantiate() as Node3D
	_guard.name = "Offhand"
	_guard.transform = Transform3D(GRIP, GRIP_POINT)
	_hands.L.add_child(_guard)
	_hold_guard(0.0)

## Shows another shield, or none after the last one has split.
func change_offhand(next: String) -> void:
	offhand = next
	if is_instance_valid(_guard):
		_guard.queue_free()
	_guard = null
	refresh()

func guard_node() -> Node3D:
	return _guard if is_instance_valid(_guard) else null

func _show_left_torch(on: bool) -> void:
	if on == is_instance_valid(_left_torch):
		return
	if not on:
		_left_torch.queue_free()
		_left_torch = null
		return
	_left_torch = torch()
	_left_torch.name = "LeftTorch"
	_left_torch.transform = Transform3D(GRIP, GRIP_POINT)
	_hands.L.add_child(_left_torch)
	_torch = _left_torch
	_burn(0.0)

func _show(next: String) -> void:
	if next == shown:
		return
	shown = next
	if is_instance_valid(_model):
		_model.get_parent().remove_child(_model)
		_model.queue_free()
	_model = null
	_arrow = null
	_strings.clear()
	if next.is_empty():
		return
	var scene := _scene(MODELS.get(next, next))
	if scene == null:
		return
	_model = torch() if MODELS.get(next, next) == "torch" else scene.instantiate() as Node3D
	_model.name = "EquippedItem"
	_hands["L" if next in LEFT or next in IN_BOWLS else "R"].add_child(_model)
	if next == "bow":
		_string_bow()
	elif next == HAND_TORCH:
		_torch = _model
		_burn(0.0)
	_place(0.0)

func _process(delta: float) -> void:
	follow(delta)

func follow(delta: float) -> void:
	refresh()
	if _model != null and is_visible_in_tree():
		_place(delta)
	if is_instance_valid(_guard) and is_visible_in_tree():
		_hold_guard(delta)
	if is_instance_valid(_torch) and is_visible_in_tree():
		_burn(delta)

## The light trembles with the flame. By day it hardly shows.
func _burn(delta: float) -> void:
	_burning += delta
	var wave := 0.0 if calm else 0.08 * sin(_burning * 7.9) + 0.05 * sin(_burning * 13.3) + 0.04 * sin(_burning * 24.7)
	var share := DYING_FLAME if torch_low else 1.0
	var power := lerpf(HAND_TORCH_POWER.x, HAND_TORCH_POWER.y, day) if own_flame == null else HAND_TORCH_POWER.y
	var light := _torch.get_node("Light") as OmniLight3D
	light.omni_attenuation = HAND_TORCH_FALLOFF
	if _torch.is_inside_tree():
		light.global_position = _torch.global_transform * TORCH_TOP + Vector3.UP * HAND_TORCH_LIFT
	light.omni_range = lerpf(HAND_TORCH_REACH.x, HAND_TORCH_REACH.y, day) * lerpf(1.0, share, 0.5)
	light.light_energy = power * share * (1.0 + wave)
	var fire := _torch.get_node_or_null("Flame") as Node3D
	if fire != null:
		if own_flame != null:
			fire.material_override = own_flame
		fire.scale = TORCH_FLAME * share

# The hand carries the shield, but its face keeps looking ahead, so that everybody sees which side is covered.
func _hold_guard(delta: float) -> void:
	var wanted := 1.0 if not put_away and _clip() in COVERED else 0.0
	_cover = wanted if delta <= 0.0 else move_toward(_cover, wanted, delta * 6.0)
	var hand := _hands.L.transform.orthonormalized()
	var free := hand.basis * GRIP
	var face := COVER_FACE.normalized()
	var side := Vector3.UP.cross(face).normalized()
	var ahead := Basis(side, face.cross(side), face)
	var weight := smoothstep(0.0, 1.0, _cover)
	var turned := Basis(free.get_rotation_quaternion().slerp(ahead.get_rotation_quaternion(), weight))
	_guard.transform = hand.affine_inverse() * Transform3D(turned, hand * GRIP_POINT + face * COVER_AHEAD * weight)

func _place(delta: float) -> void:
	var clip := _clip()
	var calm := 1.0 if clip in CALM or clip.is_empty() else 0.0
	_calm = calm if delta <= 0.0 else move_toward(_calm, calm, delta * 7.0)
	var ease := smoothstep(0.0, 1.0, _calm)
	var grip := GRIP
	if shown == "crate":
		_carry_crate()
		return
	if shown == "bowl" or shown == using:
		# It stays level whatever the wrist does.
		var palm := _hands["L" if shown == "bowl" or shown in IN_BOWLS else "R"].transform
		_model.transform = palm.affine_inverse() * Transform3D(Basis.from_scale(Vector3.ONE * BOWL_SCALE), palm * GRIP_POINT)
		return
	if MODELS.get(shown, shown) == "shield":
		# At rest the shield hangs on the forearm and faces outward.
		grip = Basis(Vector3.BACK, PI * 0.5 * ease) * grip
	elif shown == "basket":
		grip = Basis.IDENTITY
	elif shown in POLES:
		pass
	elif shown == "bow":
		grip = Basis(Vector3.RIGHT, 0.55 * ease) * grip
	else:
		grip = Basis(Vector3.RIGHT, 0.62 * ease) * grip
	_model.transform = Transform3D(grip, GRIP_POINT)
	if shown == "bow":
		_draw_string(clip)

# The crate rests on both forearms, so it follows the middle of the hands.
func _carry_crate() -> void:
	var left := _hands["L"].transform * GRIP_POINT
	var right := _hands["R"].transform * GRIP_POINT
	var chest := _rig.get_bone_global_pose(_rig.find_bone("Chest")).basis
	var at := (left + right) * 0.5 + chest * Vector3(0.0, 0.10, 0.02)
	_model.transform = _hands["R"].transform.affine_inverse() * Transform3D(chest, at)

func _string_bow() -> void:
	if _cord == null:
		_cord = CylinderMesh.new()
		_cord.top_radius = 0.0022
		_cord.bottom_radius = 0.0022
		_cord.height = 1.0
		_cord.radial_segments = 4
		_cord.rings = 1
		var fibre := StandardMaterial3D.new()
		fibre.albedo_color = Color("d8ceb0")
		_cord.material = fibre
	for _side in 2:
		var part := MeshInstance3D.new()
		part.mesh = _cord
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_model.add_child(part)
		_strings.append(part)
	var arrow := _scene("arrow")
	if arrow != null:
		_arrow = arrow.instantiate() as Node3D
		_arrow.hide()
		_model.add_child(_arrow)

func _draw_string(clip: StringName) -> void:
	var rest := Vector3(0.0, 0.0, STRING_TIP.z)
	var nock := rest
	var ready := false
	if clip == &"Shoot":
		var at := _player.current_animation_position
		ready = at > NOCK[0] and at < NOCK[3]
		if at > NOCK[1] and at < NOCK[3]:
			var space := (_hands["L"].transform * _model.transform).affine_inverse()
			nock = space * (_hands["R"].transform * Vector3(0.0, -0.075, 0.0))
			if nock.z > rest.z:
				nock = rest
	_arrow.visible = ready
	if ready:
		var ahead := (Vector3(0.0, 0.03, 0.02) - nock).normalized()
		_arrow.transform = Transform3D(Basis(Vector3.UP.cross(ahead).normalized(), ahead.cross(Vector3.UP.cross(ahead)).normalized(), ahead), nock)
	for side in 2:
		var tip := STRING_TIP * Vector3(1.0, 1.0 if side == 0 else -1.0, 1.0)
		var span := tip - nock
		var up := span.normalized()
		var x := up.cross(Vector3.BACK).normalized()
		_strings[side].transform = Transform3D(Basis(x, up * span.length(), x.cross(up)), (tip + nock) * 0.5)

## A burning torch, for a hand or in flight.
static func torch() -> Node3D:
	var model := _scene("torch").instantiate() as Node3D
	if flame != null:
		if _flame_card == null:
			_flame_card = QuadMesh.new()
			_flame_card.size = Vector2.ONE
			_flame_card.center_offset = Vector3(0.0, 0.5, 0.0)
			# The shader turns the card to the camera, beyond the box of the mesh.
			_flame_card.custom_aabb = AABB(Vector3(-2.0, -2.0, -2.0), Vector3(4.0, 4.0, 4.0))
		var fire := MeshInstance3D.new()
		fire.name = "Flame"
		fire.mesh = _flame_card
		fire.material_override = flame
		fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fire.position = TORCH_TOP
		fire.scale = TORCH_FLAME
		model.add_child(fire)
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = TORCH_LIGHT
	light.light_energy = 1.1
	light.omni_range = 3.2
	light.omni_attenuation = 1.4
	light.light_specular = 0.2
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 24.0
	light.distance_fade_length = 6.0
	light.position = TORCH_TOP + Vector3.UP * 0.25
	model.add_child(light)
	return model

func _clip() -> StringName:
	return _player.current_animation if is_instance_valid(_player) else &""

static func _scene(name_: String) -> PackedScene:
	if not _scenes.has(name_):
		var path := BOWL if name_ == "bowl" else MODEL % name_
		if not ResourceLoader.exists(path, "PackedScene"):
			path = LOOT % name_
		_scenes[name_] = load(path) as PackedScene if ResourceLoader.exists(path, "PackedScene") else null
	return _scenes[name_]
