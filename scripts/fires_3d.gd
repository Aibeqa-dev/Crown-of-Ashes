extends RefCounted
## Flames, smoke, sparks and light that a snapshot sets on things and people. What burns is up to the two kinds of fire.

const GroundFx = preload("res://scripts/ground_fx_3d.gd")

var _hearths: RefCounted
var _fires: Dictionary[String, Dictionary] = {}
var _low := false
var _reduced := false

func setup(hearths: RefCounted) -> void:
	_hearths = hearths

func preferences(low: bool, reduced: bool) -> void:
	_low = low
	_reduced = reduced

func count() -> int:
	return _fires.size()

## Puts out every fire that this snapshot does not name any more.
func _forget(seen: Dictionary) -> void:
	for key: String in _fires.keys():
		if not seen.has(key):
			_quench(key)

## A new root with its flames, or null while the same holder still burns.
func _light(key: String, title: String, holder: Node3D, spots: Array, seen: Dictionary, sheet := false) -> Node3D:
	seen[key] = true
	var fire: Dictionary = _fires.get(key, {})
	if not fire.is_empty() and is_instance_valid(fire.root) and fire.holder == holder:
		return null
	_quench(key)
	var root := Node3D.new()
	root.name = title
	holder.add_child(root)
	var flames: Array[MeshInstance3D] = []
	for index in spots.size():
		if _low and index % 2 == 1:
			continue
		var flame: MeshInstance3D = _hearths.blaze(root, spots[index][0], spots[index][1], sheet)
		flame.set_meta(&"size", flame.scale)
		flames.append(flame)
	_fires[key] = {"root": root, "holder": holder, "flames": flames}
	return root

func _lamp(root: Node3D, reach: float, height: float, ahead: float, haze: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("ff8b3a")
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.3
	lamp.position = Vector3(0.0, height, ahead)
	lamp.light_volumetric_fog_energy = haze
	root.add_child(lamp)
	return lamp

func _quench(key: String) -> void:
	if not _fires.has(key):
		return
	var fire: Dictionary = _fires[key]
	if is_instance_valid(fire.root):
		fire.root.queue_free()
	_fires.erase(key)
