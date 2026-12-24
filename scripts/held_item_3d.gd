extends Node3D
## Keeps tools in a character's hands. The clip decides what is shown: work clips bring their own tool,
## loads take both hands and a shot needs an arrow and a bent string.

const MODEL := "res://art/ash/tools/%s.glb"
const LEFT := ["bow", "iron_shield", "shield", "basket"]
const POLES := ["spear", "fork", "rod", "seer_staff"]
const MODELS := {"iron_shield": "shield"}
const WORK := {&"Build": "hammer", &"Chop": "axe", &"Mine": "pickaxe", &"Shoot": "bow", &"Carry": "crate"}
const CALM := [&"Idle", &"Walk", &"Run"]
const EMPTY := [&"Death", &"water/Swim", &"water/Tread"]
# A tool points along +Y with the edge at +Z. In the hand it leaves on the thumb side, edge to the knuckles.
const GRIP := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
const GRIP_POINT := Vector3(0.0, -0.055, 0.0)
const NOCK := [0.10, 0.17, 0.42, 0.56]
const STRING_TIP := Vector3(0.0, 0.585, -0.108)

var item := ""
## Used when the character holds nothing of their own, such as the spear of a guard.
var spare := ""
var shown := ""
## Residents need both hands to crawl out of the snow.
var put_away := false

var _rig: Skeleton3D
var _player: AnimationPlayer
var _hands: Dictionary[String, BoneAttachment3D] = {}
var _model: Node3D
var _calm := 1.0
var _strings: Array[MeshInstance3D] = []
var _arrow: Node3D

static var _scenes: Dictionary[String, PackedScene] = {}
static var _cord: CylinderMesh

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
	var wanted := item if not item.is_empty() else spare
	if put_away:
		wanted = ""
	elif clip in EMPTY:
		wanted = "" if clip != &"Death" else shown
	elif WORK.has(clip):
		var work: String = WORK[clip]
		# Iron tools stay in the hand when they fit the work.
		wanted = item if item.contains(work) else work
	_show(wanted)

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
	_model = scene.instantiate() as Node3D
	_model.name = "EquippedItem"
	_hands["L" if next in LEFT else "R"].add_child(_model)
	if next == "bow":
		_string_bow()
	_place(0.0)

func _process(delta: float) -> void:
	refresh()
	if _model != null and is_visible_in_tree():
		_place(delta)

func _place(delta: float) -> void:
	var clip := _clip()
	var calm := 1.0 if clip in CALM or clip.is_empty() else 0.0
	_calm = calm if delta <= 0.0 else move_toward(_calm, calm, delta * 7.0)
	var ease := smoothstep(0.0, 1.0, _calm)
	var grip := GRIP
	if shown == "crate":
		_carry_crate()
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

func _clip() -> StringName:
	return _player.current_animation if is_instance_valid(_player) else &""

static func _scene(name_: String) -> PackedScene:
	if not _scenes.has(name_):
		var path := MODEL % name_
		_scenes[name_] = load(path) as PackedScene if ResourceLoader.exists(path, "PackedScene") else null
	return _scenes[name_]
