extends Node
## Experimental hills and water for World3D. The map, its cells and the ways over it stay the same, only the ground rises under them.
## Removing the node levels the land again.
##
## var relief := ReliefOverhaul.attach(view)

const ReliefOverhaul = preload("res://GraphicsOverhaul/Terrain/relief_overhaul.gd")
const WATER_SHADER = preload("res://GraphicsOverhaul/Terrain/overhaul_water.gdshader")
const Hills = preload("res://GraphicsOverhaul/Terrain/hills.gd")

var enabled := true:
	set(value):
		if enabled == value:
			return
		enabled = value
		if _view != null:
			_shape(enabled)

var _view: Node3D
var _water: ShaderMaterial
var _own_water: Shader

static func attach(view: Node3D) -> Node:
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		return null
	var node := ReliefOverhaul.new()
	node.name = "ReliefOverhaul"
	node._view = view
	node._water = view._terrain._water_material
	node._own_water = node._water.shader
	view.add_child(node)
	node._shape(true)
	return node

func _exit_tree() -> void:
	# A view that is being removed as a whole needs no level land.
	if enabled and is_instance_valid(_view) and not _view.is_queued_for_deletion() and _view.is_inside_tree():
		_shape(false)

func _shape(raised: bool) -> void:
	var terrain: Node3D = _view._terrain
	var hills: RefCounted
	if raised:
		hills = Hills.new()
		hills.setup(int(_view._world.get("_world_seed")))
	terrain.set_hills(hills)
	_water.shader = WATER_SHADER if raised else _own_water
	# Everything that lies on the ground follows it, as after a new building.
	_view._surface_revision += 1
	_view.motion.tracks.resurface()
	_view.motion.drifts.resurface(_view._occupied)
	if not _view._frame.is_empty():
		_view._sync_resources(true)
		_view._sync_entities()
