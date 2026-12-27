extends SceneTree
## Draws a siege into PNG files: the ram at the gate, the catapult behind its crew and a stone in the air.
## godot --path . --resolution 960x540 -s tests/siege_views.gd -- --out=/some/folder [--only=ram,catapult,stone,wreck] [--quality=high]

const Sim = preload("res://scripts/simulation.gd")
const Engines = preload("res://scripts/siege_engines.gd")
const Rules = preload("res://scripts/raid_rules.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const KEY := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const REACH := 7

var out := ""
var view: Node3D
var sim: RefCounted
var hero := ""
var wave := 3
var zoom := {"ram": 5.5, "catapult": 5.5, "stone": 14.0, "wreck": 5.0}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var only := PackedStringArray(["ram", "catapult", "stone", "wreck"])
	var quality := "high"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
		elif argument.begins_with("--only="):
			only = argument.trim_prefix("--only=").split(",")
		elif argument.begins_with("--quality="):
			quality = argument.trim_prefix("--quality=")
	if out.is_empty():
		printerr("SIEGE_VIEWS_FAILED pass -- --out=folder")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	for id in only:
		_begin()
		if view != null:
			view.queue_free()
			await process_frame
		view = load("res://World3D.tscn").instantiate()
		root.add_child(view)
		view.setup(sim.world)
		view.set_display_preferences(quality, false, "E")
		if id == "ram":
			_until(func() -> bool: return float(_engine("ram").get("swing_until", 0.0)) > sim.clock)
			await _draw(id, Sim.position(_engine("ram")), 3)
		elif id == "wreck":
			_until(func() -> bool: return _engine("ram").get("state", "") == "advance" and Sim.position(_engine("ram")).distance_to(_middle()) < 14.0)
			var spot := Sim.position(_engine("ram"))
			await _draw("", spot, 2)
			for key: String in sim.data.bandits.keys():
				if sim.data.bandits[key].variant == "ram":
					sim.raid.hit(key, 100000.0, spot, true)
			await _draw(id, spot, 14)
		else:
			_until(func() -> bool: return not sim.data.first_raid.get("stones", []).is_empty())
			if id == "stone":
				_step(9)
				var stone: Dictionary = sim.data.first_raid.stones[0]
				await _draw(id, (Vector2(stone.from[0], stone.from[1]) + Vector2(stone.spots[0][0], stone.spots[0][1])) * 0.5, 2)
			else:
				await _draw(id, Sim.position(_engine("catapult")), 2)
		print("view %s %.0f s" % [id, Time.get_ticks_msec() * 0.001])
	print("SIEGE_VIEWS_OK ", out)
	quit(0)

func _begin() -> void:
	sim = Sim.new()
	sim.open(Worlds.SEED, out.path_join("world.json"))
	hero = sim.login(1, KEY, "Мирон")
	Worlds.settle(sim, hero, wave, "oakwood")
	var middle := Vector2i(_middle())
	var owner: String = sim.settlement_owner(hero)
	for x in range(-REACH, REACH + 1):
		for y in range(-REACH, REACH + 1):
			var cell := middle + Vector2i(x, y)
			if maxi(absi(x), absi(y)) == REACH and sim.can_build_at(cell, false):
				var id: String = sim.place_building(owner, "wood_fence", cell, {})
				sim.data.buildings[id].progress = 100.0
				sim.building_finished(sim.data.buildings[id])
				if x == 0 or y == 0:
					sim.data.buildings[id].gate_axis = "x" if x == 0 else "z"
					sim.data.buildings[id].gate_open = false
	# The defenders stay away, so that the picture shows the engines.
	for id: String in sim.data.npcs.keys():
		sim.data.npcs.erase(id)
	sim.clock += float(sim.data.first_raid.due_at) - sim.calendar_time() + 0.1
	sim.raid.advance(0.0)

func _until(done: Callable) -> void:
	for _index in 1600:
		if done.call():
			return
		_step(1)
	printerr("SIEGE_VIEWS the moment did not come")

func _step(count: int) -> void:
	for _index in count:
		sim.clock += Rules.SIM_STEP
		sim.raid.advance(Rules.SIM_STEP)

func _middle() -> Vector2:
	return Sim.position(sim.data.settlements[sim.settlement_owner(hero)])

func _engine(kind: String) -> Dictionary:
	for bandit: Dictionary in sim.data.bandits.values():
		if bandit.variant == kind:
			return bandit
	return {}

func _draw(id: String, spot: Vector2, frames: int) -> void:
	var player: Dictionary = sim.data.players[hero]
	player.x = spot.x + 2.5
	player.y = spot.y + 3.0
	sim.refresh_spatial()
	var frame: Dictionary = sim.snapshot(hero)
	frame.calendar_time = Calendar.DAY_SECONDS * 2.0 + 12.0
	view.reset_zoom()
	view.zoom_by(view._zoom / float(zoom.get(id, 5.5)))
	view.camera.size = view._zoom
	view.snap_focus(spot)
	view.set_snapshot(frame.duplicate(true), "")
	# A slow frame must not carry the stone to the ground.
	view._siege_stones.set_process(false)
	for index in frames:
		await process_frame
	if id.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(id + ".png"))
