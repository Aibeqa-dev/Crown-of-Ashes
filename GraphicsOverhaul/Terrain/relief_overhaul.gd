extends Node
## Hills of World3D. The map, its cells and the ways over it stay the same, only the ground rises under them.

const ReliefOverhaul = preload("res://GraphicsOverhaul/Terrain/relief_overhaul.gd")
const Hills = preload("res://GraphicsOverhaul/Terrain/hills.gd")

static func attach(view: Node3D) -> Node:
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		return null
	var node := ReliefOverhaul.new()
	node.name = "ReliefOverhaul"
	view.add_child(node)
	var hills := Hills.new()
	hills.setup(int(view._world.get("_world_seed")))
	view._terrain.set_hills(hills)
	# Everything that lies on the ground follows it, as after a new building.
	view._surface_revision += 1
	view.motion.tracks.resurface()
	view.motion.drifts.resurface(view._occupied)
	if not view._frame.is_empty():
		view._sync_resources(true)
		view._sync_entities()
	return node
