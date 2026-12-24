extends RefCounted
## Skirts and cloaks swing after the body. The clips already lay the cloth over the legs, so the springs
## only add weight, lag and wind and pull it back to that shape.

const CLOTH_META := &"world_avatar_cloth"
const CHAINS := {"Skirt": 8, "Cloak": 3}
const LAST := {"Skirt": "c", "Cloak": "d"}
const STIFFNESS := {"Skirt": 4.2, "Cloak": 1.9}
const DRAG := {"Skirt": 0.42, "Cloak": 0.30}

var _rig: Skeleton3D
var _springs: SpringBoneSimulator3D
var _kinds := PackedStringArray()
var _on := false
var _limp := false

func setup(rig: Skeleton3D) -> void:
	_rig = rig

func enable(on: bool) -> void:
	_on = on
	refresh()

## Clothes can change at any time, so the chains follow the current body.
func refresh() -> void:
	if not is_instance_valid(_rig):
		return
	var kinds: PackedStringArray = _rig.get_meta(CLOTH_META, PackedStringArray())
	if kinds != _kinds:
		_kinds = kinds
		if is_instance_valid(_springs):
			_springs.queue_free()
			_springs = null
	if _springs == null and _on and not _kinds.is_empty():
		_build()
	if is_instance_valid(_springs):
		_springs.active = _on

func settle() -> void:
	if is_instance_valid(_springs):
		_springs.reset()

func wind(force: Vector3) -> void:
	if is_instance_valid(_springs) and "Cloak" in _kinds:
		_springs.external_force = force

## A fallen body no longer shapes its clothes: they drop and stay on the ground.
func go_limp() -> void:
	if not is_instance_valid(_springs) or _limp:
		return
	_limp = true
	var soil := SpringBoneCollisionPlane3D.new()
	soil.position = Vector3.UP * 0.035
	_springs.add_child(soil)
	for index in _springs.setting_count:
		_springs.set_stiffness(index, 1.6)
		_springs.set_gravity(index, 0.5)
		_springs.set_radius(index, 0.012)
		_springs.set_gravity_direction(index, Vector3.DOWN)

func _build() -> void:
	_springs = SpringBoneSimulator3D.new()
	_springs.name = "ClothSprings"
	var count := 0
	for kind in _kinds:
		count += CHAINS[kind]
	_springs.setting_count = count
	_rig.add_child(_springs)
	var index := 0
	for kind in _kinds:
		for chain: int in CHAINS[kind]:
			_springs.set_root_bone_name(index, "%s%da" % [kind, chain])
			_springs.set_end_bone_name(index, "%s%d%s" % [kind, chain, LAST[kind]])
			_springs.set_extend_end_bone(index, true)
			_springs.set_end_bone_direction(index, SkeletonModifier3D.BONE_DIRECTION_MINUS_Y)
			_springs.set_end_bone_length(index, 0.2)
			_springs.set_stiffness(index, STIFFNESS[kind])
			_springs.set_drag(index, DRAG[kind])
			index += 1
