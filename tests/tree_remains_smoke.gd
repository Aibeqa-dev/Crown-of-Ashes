extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const World = preload("res://scripts/world_system.gd")
const Scene = preload("res://World3D.tscn")
const Remains = preload("res://scripts/tree_remains_3d.gd")
const Rules = preload("res://scripts/resource_rules.gd")
const Models = preload("res://scripts/world_models_3d.gd")
const TREE_FOLDERS := ["res://art/ash/nature/%s.glb", "res://GraphicsOverhaul/Vegetation/models/%s.glb"]

var file := "user://tree-remains-smoke-%d.json" % Time.get_ticks_usec()
var view: Node3D
var viewport: SubViewport

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if not check_trunks():
		return
	var sim := Sim.new()
	if not check(sim.open(1848, file).is_empty(), "open a fresh world"):
		return
	var owner := sim.login(1, "tree-remains-check", "Лесоруб")
	var player: Dictionary = sim.data.players[owner]
	var cell := Vector2i(player.spawn_x, player.spawn_y) + World.START_WOOD[0]
	viewport = SubViewport.new()
	viewport.size = Vector2i(960, 600)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	setup_view(sim, owner, cell)
	if not check(view._resources[cell].available, "show the original living tree"):
		return
	var standing: Node3D = view._resources[cell].node
	var lowest: float = view._meshes(standing).map(func(part: MeshInstance3D) -> float:
		return (part.global_transform * part.get_aabb()).position.y).min()
	if not check(lowest < standing.global_position.y - 0.05, "the foot of a trunk goes into the ground"):
		return
	var outcome := ""
	for hit in range(6):
		outcome = sim.strike_deposit(player, cell, "wood", Rules.RULES.wood, true)
		if outcome.begins_with("tree_felled:"):
			break
	if not check(outcome.begins_with("tree_felled:") and sim.resource_left(cell, "wood") == 0, "the final strike fells the tree and depletes the source"):
		return
	var felled_at := float(sim.data.deposits[Sim.cell_key(cell)].felled_at)
	update_view(sim, owner)
	var remains: Node3D = view._resources[cell].node
	var stump: Node3D = remains.get_node("Stump")
	var tree: Node3D = remains.get_node("FallingTree")
	var mesh: MeshInstance3D = view._meshes(stump)[0]
	if not check(mesh.get_aabb().size.x < 0.90 and mesh.get_aabb().size.z < 0.80,
			"the stump no longer has the seven protruding roots"):
		return
	if not check(stump.visible and tree.visible and is_zero_approx(tree.rotation.z),
			"show the stump and start the falling tree upright"):
		return
	remains._process(Remains.FALL_SECONDS * 0.5)
	if not check(tree.rotation.z > 0.05 and tree.rotation.z < 1.5, "the tree tips over during the fall"):
		return

	sim.clock = felled_at + 2.0
	update_view(sim, owner)
	if DisplayServer.get_name() != "headless":
		view.camera.size = 7.0
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--preview="):
				viewport.get_texture().get_image().save_png(arg.trim_prefix("--preview="))
	sim.clock = felled_at + 14.9
	update_view(sim, owner)
	if not check(stump.visible and tree.visible and is_equal_approx(tree.rotation.z, PI * 0.5),
			"the stump lasts until 15 seconds and the tree lies horizontally"):
		return
	if not check(sim.save() == OK, "persist the felling time before the visual timers expire"):
		return

	var reload := Sim.new()
	if not check(reload.open(0, file).is_empty() and reload.login(1, "tree-remains-check", "Лесоруб") == owner,
			"reopen the same world and player"):
		return
	setup_view(reload, owner, cell)
	remains = view._resources[cell].node
	stump = remains.get_node("Stump")
	tree = remains.get_node("FallingTree")
	if not check(stump.visible and tree.visible and is_equal_approx(tree.rotation.z, PI * 0.5),
			"reopening during the 15 seconds restores the already-fallen pose"):
		return
	reload.clock = felled_at + Remains.STUMP_SECONDS + 0.01
	update_view(reload, owner)
	if not check(not stump.visible and tree.visible, "the stump disappears before the 15-second fallen-tree timer ends"):
		return
	reload.clock = felled_at + Remains.TOTAL_SECONDS - 0.03
	update_view(reload, owner)
	if not check(tree.visible, "the trunk remains on the ground until its full fifteen seconds pass"):
		return
	reload.clock = felled_at + Remains.TOTAL_SECONDS + 0.01
	update_view(reload, owner)
	if not check(not view._resources.has(cell) and reload.resource_left(cell, "wood") == 0,
			"both visuals disappear while regrowth is still on its original schedule"):
		return
	var has_logs := false
	for drop: Dictionary in reload.data.drops.values():
		if drop.item == "log" and Sim.position(drop).is_equal_approx(Vector2(cell)):
			has_logs = true
	if not check(has_logs, "the independently collectible logs are still present"):
		return
	print("TREE_REMAINS_OK solid trunks, trimmed roots, fall, both timers, save reload, collectible logs and regrowth")
	quit(0)

## A trunk whose faces look inward shows its far wall and ends in a hollow edge above the ground.
func check_trunks() -> bool:
	for folder: String in TREE_FOLDERS:
		for kind: String in ["tree", "birch", "pine", "spruce"]:
			for shape: String in Models.VARIANTS[kind]:
				var model: Node3D = load(folder % shape).instantiate()
				var part := model as MeshInstance3D
				if part == null:
					part = model.find_children("*", "MeshInstance3D", true, false)[0]
				var arrays := part.mesh.surface_get_arrays(0)
				var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				var outward := 0
				for index in range(0, indices.size(), 3):
					var a := points[indices[index]]
					# Godot shows the side from which the corners run clockwise.
					var face := (points[indices[index + 2]] - a).cross(points[indices[index + 1]] - a)
					outward += int(face.dot(normals[indices[index]]) > 0.0)
				model.free()
				if not check(outward > indices.size() / 3 * 0.95, "the bark faces outward: " + folder % shape):
					return false
	return true

func setup_view(sim: RefCounted, owner: String, cell: Vector2i) -> void:
	if view != null:
		viewport.remove_child(view)
		view.queue_free()
	view = Scene.instantiate()
	viewport.add_child(view)
	view.setup(sim.world)
	view.set_process(false)
	view.snap_focus(Vector2(cell))
	update_view(sim, owner)

func update_view(sim: RefCounted, owner: String) -> void:
	sim.refresh_spatial()
	view.set_snapshot(sim.snapshot(owner).duplicate(true), owner)

func check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("TREE_REMAINS_FAILED ", label)
		quit(1)
	return condition
