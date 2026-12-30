extends SceneTree
## Check the incremental fog mask and resource updates at chunk and camera boundaries.

const Fog = preload("res://scripts/fog_of_war_manager.gd")
const Scene = preload("res://World3D.tscn")
const Sim = preload("res://scripts/simulation.gd")
const World = preload("res://scripts/world_system.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not _fog_matches_cells() or not _resources_follow_view():
		printerr("SNAPSHOT_RESOURCES_FAILED")
		quit(1)
		return
	print("SNAPSHOT_RESOURCES_OK exact sight and memory, clipping, recentering, depletion and regrowth")
	quit()

func _fog_matches_cells() -> bool:
	var fog := Fog.new()
	var history := {}
	var known := {}
	var area := Rect2i(-21, -19, 54, 52)
	for step in 8:
		if step == 4:
			area.position += Vector2i(-17, 5)
		if step == 6:
			history.clear()
			known.clear()
		var sight := [Vector3i(-18 + 5 * step, -3, 15), Vector3i(16, -16 + step, 9)]
		Fog.survey(history, sight, area)
		var explored := Fog.chunks_in(history, area)
		var snapshot := {"bounds": area, "sight": sight, "explored": explored}
		if not fog.apply_snapshot(snapshot, true):
			return false
		fog.finish_texture()
		if fog.apply_snapshot(snapshot):
			return false
		var expected := Image.create(area.size.x, area.size.y, false, Image.FORMAT_RG8)
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				var tile := Vector2i(x, y)
				var visible := Fog.is_in_sight(tile, sight)
				if visible:
					known[tile] = true
				if Fog.has_explored(tile, explored) != known.has(tile):
					printerr("Unexpected exploration at ", tile, " step ", step)
					return false
				if known.has(tile):
					expected.set_pixelv(tile - area.position, Color.WHITE if visible else Color.RED)
		if expected.get_data() != fog._image.get_data() or Fog._softened(expected).get_data() != fog.texture.get_image().get_data():
			printerr("Fog image mismatch at step ", step)
			return false
	return true

func _resources_follow_view() -> bool:
	var sim := Sim.new()
	if not sim.open(1848, "user://snapshot-resources-%d.json" % Time.get_ticks_usec()).is_empty():
		return false
	var owner := sim.login(1, "snapshot-resources", "Разведчик")
	var player: Dictionary = sim.data.players[owner]
	var tree := Vector2i(player.spawn_x, player.spawn_y) + World.START_WOOD[0]
	var view := Scene.instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_process(false)
	view.snap_focus(Vector2(tree))
	sim.refresh_spatial()
	var frame := sim.snapshot(owner).duplicate(true)
	view.set_snapshot(frame, owner)
	if not view._resources.has(tree):
		return false
	var key := Sim.cell_key(tree)
	frame.deposits[key] = {"left": 0}
	view.set_snapshot(frame, owner)
	if view._resources.has(tree):
		return false
	view.snap_focus(Vector2(tree) + Vector2(40, 12))
	view.set_snapshot(frame, owner)
	view.snap_focus(Vector2(tree))
	if view._resources.has(tree):
		return false
	frame.deposits.erase(key)
	view.set_snapshot(frame, owner)
	if not view._resources.has(tree):
		return false
	var saved_fog: Dictionary = frame.fog
	frame.fog = {"bounds": saved_fog.bounds, "explored": {}, "sight": []}
	view.set_snapshot(frame, owner)
	if view._resources.has(tree):
		return false
	frame.fog = saved_fog
	view.set_snapshot(frame, owner)
	return view._resources.has(tree) and view._resources[tree].available
