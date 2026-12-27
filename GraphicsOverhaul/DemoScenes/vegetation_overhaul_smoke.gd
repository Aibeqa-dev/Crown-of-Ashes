extends SceneTree
## Trees must stand in their own shapes, thin out over the hero and fall in the shape in which they stood.
## godot --path . -s GraphicsOverhaul/DemoScenes/vegetation_overhaul_smoke.gd   (needs a window and Forward+)

const Sim = preload("res://scripts/simulation.gd")
const Village = preload("res://tests/winter_worlds.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const TOKEN := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

var _view: Node3D
var _frame: Dictionary
var _problems := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var sim := Sim.new()
	DirAccess.make_dir_recursive_absolute("user://graphics_overhaul")
	sim.open(Worlds.SEED, "user://graphics_overhaul/smoke_village.json")
	var hero: String = sim.login(1, TOKEN, "Мирон")
	Village.settle(sim, hero, 0.0, {"log": 6})
	sim.refresh_spatial()
	_frame = sim.snapshot(hero)
	_view = load("res://World3D.tscn").instantiate()
	root.add_child(_view)
	_view.setup(sim.world)
	_view.set_display_preferences("high", true, "E")
	await _show()
	var look := _look()
	_check(look.trees.size() > 5, "the test sees too few trees")
	_check(_count(look.trees, "/GraphicsOverhaul/") == look.trees.size(), "a tree has a foreign shape")
	_check(not look.tufts.is_empty() and look.tufts.all(func(mesh: Mesh) -> bool: return mesh == _view._terrain._grass_mesh), "the meadow is bare")
	for tree: String in _view._models._crowns:
		_check(_view._models._crowns[tree] in _shown_crowns() or not _used(tree), "leaves over the hero would not thin out: %s" % tree)
	_fell()
	_view.queue_free()
	await process_frame
	for problem in _problems:
		printerr("VEGETATION_OVERHAUL_FAILED ", problem)
	if _problems.is_empty():
		print("VEGETATION_OVERHAUL_OK %d trees and the meadow: planted, felled" % look.trees.size())
	quit(0 if _problems.is_empty() else 1)

func _show() -> void:
	for _index in 3:
		await process_frame
	_view.set_snapshot(_frame.duplicate(true), "")
	for _index in 3:
		await process_frame

## One tree falls. It has to fall in the shape in which it stood.
func _fell() -> void:
	for cell: Vector2i in _view._resources:
		var record: Dictionary = _view._resources[cell]
		if record.source != "wood":
			continue
		var before := _leaves(record.node)
		var deposits: Dictionary = _frame.deposits
		var key := "%d,%d" % [cell.x, cell.y]
		var standing: Variant = deposits.get(key)
		deposits[key] = {"left": 0, "felled_at": float(_frame.get("game_time", 0.0))}
		_view.set_snapshot(_frame.duplicate(true), "")
		var fallen: Dictionary = _view._resources.get(cell, {})
		_check(fallen.get("asset") == "tree_remains", "the felled tree does not fall")
		_check(not fallen.is_empty() and before in _all_meshes(fallen.node), "the tree changes its shape as it falls")
		if standing == null:
			deposits.erase(key)
		else:
			deposits[key] = standing
		return

func _look() -> Dictionary:
	var trees := []
	for record: Dictionary in _view._resources.values():
		if record.source == "wood":
			trees.append(_leaves(record.node))
	var tufts := []
	for chunk: Node3D in _view._terrain._chunks.values():
		var field := chunk.get_node_or_null(^"Grass") as MultiMeshInstance3D
		if field != null:
			tufts.append(field.multimesh.mesh)
	return {"trees": trees, "tufts": tufts}

static func _all_meshes(node: Node) -> Array:
	return node.find_children("*", "MeshInstance3D", true, false).map(func(part: MeshInstance3D) -> Mesh: return part.mesh)

static func _leaves(node: Node) -> Mesh:
	return _all_meshes(node)[0]

static func _count(meshes: Array, folder: String) -> int:
	return meshes.filter(func(mesh: Mesh) -> bool: return folder in mesh.resource_path).size()

func _used(tree: String) -> bool:
	return _view._resources.values().any(func(record: Dictionary) -> bool: return record.asset == tree)

func _shown_crowns() -> Array:
	var shown := []
	for record: Dictionary in _view._resources.values():
		for part: MeshInstance3D in record.node.find_children("*", "MeshInstance3D", true, false):
			for surface in part.get_surface_override_material_count():
				shown.append(part.get_surface_override_material(surface))
	return shown

func _check(passed: bool, problem: String) -> void:
	if not passed:
		_problems.append(problem)
