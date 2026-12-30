extends RefCounted
## Lets people see whoever swims below a bridge: its deck is see-through for that time.

const BuildingFade = preload("res://scripts/building_fade_3d.gd")
## Swimmers farther away than this are not hidden by the deck.
const NEAR := 9.0

var _node: Node3D
var _meshes: Array[MeshInstance3D] = []
var _half := 0.0
var _reach := 0.0
var _fade: BuildingFade
## The snow on the planks, which would hide the swimmer as well.
var _overlays: Array[Material] = []
var _shadows: Array[GeometryInstance3D.ShadowCastingSetting] = []

## The bridge leads from `node` along its Z axis for `reach`, and is `width` wide.
func _init(node: Node3D, width: float, reach: float) -> void:
	_node = node
	_half = width * 0.5
	_reach = reach
	_meshes.assign(node.find_children("*", "MeshInstance3D", true, false))
	_fade = BuildingFade.new(_meshes, false, 1)

func advance(swimmers: Array[Vector3], toward_camera: Vector3, delta: float, immediate: bool) -> void:
	var hides := swimmers.any(func(at: Vector3) -> bool: return _hides(at, toward_camera))
	if _fade.is_solid():
		if not hides:
			return
		_overlays.assign(_meshes.map(func(mesh: MeshInstance3D) -> Material: return mesh.material_overlay))
		_shadows.assign(_meshes.map(func(mesh: MeshInstance3D) -> int: return mesh.cast_shadow))
		for mesh in _meshes:
			mesh.material_overlay = null
			# The swimmer is dark enough in the water without the shadow of the planks.
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fade.update(hides, delta, immediate)
	if _fade.is_solid():
		for index in _meshes.size():
			_meshes[index].material_overlay = _overlays[index]
			_meshes[index].cast_shadow = _shadows[index]

## Gives the bridge its own materials back at once.
func restore() -> void:
	advance([], Vector3.UP, 0.0, true)

func is_solid() -> bool:
	return _fade.is_solid()

func _hides(at: Vector3, toward_camera: Vector3) -> bool:
	var there := _node.to_local(at)
	if absf(there.x) <= _half and there.z >= 0.0 and there.z <= _reach:
		return true
	return at.distance_squared_to(_node.global_position) < NEAR * NEAR and _fade.obscures(at, toward_camera)
