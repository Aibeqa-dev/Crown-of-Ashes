extends MultiMeshInstance3D
## Prints that people and animals press into the snow. They stay for a while, then fresh snow fills them.
## One pool draws every print, and the shader ages them, so standing prints cost no script time.
## Each client leaves its own prints. Nothing here is sent or saved.

const Terrain = preload("res://scripts/world_terrain_3d.gd")
const TRACK_SHADER = preload("res://art/nature/snow_track.gdshader")

const CAPACITY := 3072
const SECONDS := 100.0
# Snow must lie on the ground before it can hold a print.
const MIN_SNOW := 0.3
const MIN_PACE := 0.25
const MAX_PACE := 10.0
const LIFT := 0.012
const REACH := 0.07
# The clock repeats after twice the lifetime. Compatibility keeps only 16 bits of it.
const CYCLE := SECONDS * 2.0
const BOOT := 0
const HOOF := 1
const CLAW := 2
const PAW := 3
const ANIMAL_PRINTS := {"pig": HOOF, "deer": HOOF, "chicken": CLAW, "wolf": PAW, "bear": PAW}
# Half width and half length of each print, in world units.
const SIZES: Array[Vector2] = [Vector2(0.078, 0.134), Vector2(0.060, 0.066), Vector2(0.062, 0.070), Vector2(0.058, 0.066)]
const BOOT_AHEAD := 0.03

var _terrain: Terrain
var _paint := ShaderMaterial.new()
var _clock := 0.0
var _next := 0
var _live := 0
var _spots := PackedVector2Array()
var _turns := PackedFloat32Array()
var _kinds := PackedByteArray()
var _births := PackedFloat32Array()

func setup(terrain: Terrain) -> void:
	name = "SnowTracks"
	_terrain = terrain
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	_paint.shader = TRACK_SHADER
	_paint.set_shader_parameter("life_share", SECONDS / CYCLE)
	# Selection rings and previews are transparent too and must stay on top of the prints.
	_paint.render_priority = -1
	terrain.add_surface(_paint)
	var card := PlaneMesh.new()
	card.size = Vector2.ONE * 2.0
	card.material = _paint
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = card
	multimesh.instance_count = CAPACITY
	_spots.resize(CAPACITY)
	_turns.resize(CAPACITY)
	_kinds.resize(CAPACITY)
	_births.resize(CAPACITY)
	for slot in CAPACITY:
		_hide_print(slot)
	hide()

func count() -> int:
	return _live

func clear() -> void:
	while _live > 0:
		_drop_oldest()

## Presses a print when a foot passes under the body: at that moment it carries the weight and stands still.
func follow(entity: Dictionary, moved: Vector3, delta: float, snow: float) -> void:
	if snow < MIN_SNOW or entity.get("swim_pose", false):
		entity.erase("foot_reach")
		return
	var pace := Vector2(moved.x, moved.z).length() / delta
	if pace < MIN_PACE or pace > MAX_PACE:
		entity.erase("foot_reach")
		return
	if not entity.has("feet"):
		entity.feet = _find_feet(entity)
	var node: Node3D = entity.node
	var before: PackedFloat32Array = entity.get("foot_reach", PackedFloat32Array())
	var reach := PackedFloat32Array()
	for index in entity.feet.size():
		var ahead: float
		var at: Vector3
		var foot: Variant = entity.feet[index]
		if foot is int:
			var rig: Skeleton3D = entity.body_motion.get_skeleton()
			at = rig.global_transform * rig.get_bone_global_pose(foot).origin
			ahead = node.global_basis.z.dot(at - node.global_position)
		else:
			at = foot.global_position
			ahead = -foot.rotation.x
		reach.append(ahead)
		if before.size() > index and before[index] > 0.0 and ahead <= 0.0:
			var kind := BOOT
			if entity.group == "animals":
				kind = ANIMAL_PRINTS[entity.spec]
			var turn := node.global_rotation.y
			var spot := Vector2(at.x, at.z)
			if kind == BOOT:
				spot += Vector2(sin(turn), cos(turn)) * BOOT_AHEAD
				# Toes point slightly outwards.
				turn += 0.10 if index == 0 else -0.10
			press(spot, turn, kind)
	entity.foot_reach = reach

func press(spot: Vector2, turn: float, kind: int) -> void:
	if not _terrain.has_ground(spot) or _terrain.height_at(spot) < Terrain.WATER_LEVEL + 0.03:
		return
	if _live == CAPACITY:
		_drop_oldest()
	var slot := _next
	_next = (_next + 1) % CAPACITY
	_live += 1
	_spots[slot] = spot
	_turns[slot] = turn
	_kinds[slot] = kind
	_births[slot] = _clock
	_settle(slot)
	multimesh.set_instance_custom_data(slot, Color(fposmod(_clock, CYCLE) / CYCLE, float(kind), randf(), 0.0))
	show()

## Puts the prints back on the surface after building work has changed it.
func resurface() -> void:
	for step in _live:
		var slot := posmod(_next - 1 - step, CAPACITY)
		if _terrain.has_ground(_spots[slot]):
			_settle(slot)

func advance(delta: float, snow: float) -> void:
	if _live == 0:
		return
	_clock += delta
	if snow <= 0.0:
		clear()
	while _live > 0 and _clock - _births[posmod(_next - _live, CAPACITY)] >= SECONDS:
		_drop_oldest()
	_paint.set_shader_parameter("clock", fposmod(_clock, CYCLE) / CYCLE)

func _settle(slot: int) -> void:
	var spot := _spots[slot]
	var normal := Vector3(
		_terrain.height_at(spot - Vector2(REACH, 0.0)) - _terrain.height_at(spot + Vector2(REACH, 0.0)),
		2.0 * REACH,
		_terrain.height_at(spot - Vector2(0.0, REACH)) - _terrain.height_at(spot + Vector2(0.0, REACH))).normalized()
	var ahead := Vector3(sin(_turns[slot]), 0.0, cos(_turns[slot])).slide(normal).normalized()
	var size := SIZES[_kinds[slot]]
	multimesh.set_instance_transform(slot, Transform3D(
		Basis(normal.cross(ahead) * size.x, normal, ahead * size.y),
		Vector3(spot.x, _terrain.height_at(spot), spot.y) + normal * LIFT))

func _drop_oldest() -> void:
	_hide_print(posmod(_next - _live, CAPACITY))
	_live -= 1
	visible = _live > 0

func _hide_print(slot: int) -> void:
	multimesh.set_instance_transform(slot, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3.ZERO))

# People have foot bones, animals have a node for each leg.
static func _find_feet(entity: Dictionary) -> Array:
	var feet := []
	if entity.group == "animals":
		feet.assign(entity.visual.find_children("Leg*", "Node3D", true, false))
	elif entity.get("body_motion") != null:
		var rig: Skeleton3D = entity.body_motion.get_skeleton()
		for bone in ["FootL", "FootR"]:
			if rig != null and rig.find_bone(bone) >= 0:
				feet.append(rig.find_bone(bone))
	return feet
