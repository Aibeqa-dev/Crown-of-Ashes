extends "res://tests/siege_views.gd"
## Draws a real raid that breaks into a fenced village: the numbers and bars over the fence, and the fall of a section.
## godot --path . --resolution 960x540 -s tests/building_damage_views.gd -- --out=/some/folder

const TICKS := 3

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	if out.is_empty():
		printerr("BUILDING_DAMAGE_VIEWS_FAILED pass -- --out=folder")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	wave = 4
	_begin()
	view = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_display_preferences("high", false, "E")
	RenderingServer.render_loop_enabled = false
	var before := _strength()
	_until(func() -> bool: return _strength() < before)
	var spot := Vector2.ZERO
	for building: Dictionary in sim.data.buildings.values():
		if float(building.hp) < float(sim.BUILDINGS[building.type].hit_points):
			spot = Sim.position(building)
	zoom[""] = 11.0
	await _draw("", spot, 1)
	view.set_process(false)
	var damage: Node3D = view._building_damage
	var shots := {}
	for index in 900:
		_step(TICKS)
		sim.refresh_spatial()
		var frame: Dictionary = sim.snapshot(hero)
		frame.calendar_time = Calendar.DAY_SECONDS * 2.0 + 12.0
		view.set_snapshot(frame.duplicate(true), "")
		view._process(Rules.SIM_STEP * TICKS)
		var fallen: bool = damage._marks.values().any(func(mark: Dictionary) -> bool: return mark.fallen and mark.left < damage.RUIN_SECONDS - 0.3)
		if not shots.has("fight") and damage.count() >= 2 and damage._numbers.size() >= 2:
			await _save("fight", shots)
		elif not shots.has("late") and index > 60 and damage._numbers.size() >= 2:
			await _save("late", shots)
		elif not shots.has("fall") and fallen:
			await _save("fall", shots)
		if shots.size() == 3:
			break
	print("BUILDING_DAMAGE_VIEWS_OK " if shots.size() == 3 else "BUILDING_DAMAGE_VIEWS_FAILED ", shots.keys())
	quit(0 if shots.size() == 3 else 1)

func _strength() -> float:
	return sim.data.buildings.values().reduce(func(sum: float, building: Dictionary) -> float: return sum + float(building.hp), 0.0)

func _save(id: String, shots: Dictionary) -> void:
	shots[id] = true
	RenderingServer.render_loop_enabled = true
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(id + ".png"))
	RenderingServer.render_loop_enabled = false
