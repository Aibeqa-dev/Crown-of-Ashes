extends SceneTree
## Shows the wind, a struck tree and a fire on a ready village and checks what the view makes of them.
## godot --path . --fixed-fps 30 -s tests/wind_view_smoke.gd -- [--out=/folder] [--quality=high] [--only=calm,wind]   (needs a window)

const Sim = preload("res://scripts/simulation.gd")
const Wind = preload("res://scripts/wind.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Village = preload("res://tests/winter_worlds.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Overhaul = preload("res://GraphicsOverhaul/graphics_overhaul.gd")
const TOKEN := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const STATES := ["calm", "wind", "people", "bolt", "fire", "fallen", "autumn"]

var sim: Sim
var view: Node3D
var hero: String
var options := {}
var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	sim = Sim.new()
	sim.open(Worlds.SEED, "user://wind-view-%d.json" % Time.get_ticks_usec())
	hero = sim.login(1, TOKEN, "Мирон")
	Village.settle(sim, hero, 0.0, {"log": 6})
	view = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_display_preferences(options.get("quality", "high"), false, "E")
	Overhaul.apply(view)
	for state: String in options.get("only", ",".join(PackedStringArray(STATES))).split(","):
		print("%.0f s, %s" % [Time.get_ticks_msec() * 0.001, state])
		if state != "calm":
			_calendar(2 * Calendar.DAY_SECONDS + 12.0)
			await _frames(3, 13.0)
		await call("_show_" + state)
	print("%.0f s" % (Time.get_ticks_msec() * 0.001))
	print("WIND_VIEW_OK" if _passed else "WIND_VIEW_FAILED")
	view.queue_free()
	view = null
	sim = null
	await process_frame
	quit(0 if _passed else 1)

func _show_calm() -> void:
	_calendar(_windiest(2, "clear", true))
	await _frames(20, 13.0)
	_check(view.weather.wind.length() < 0.2, "Calm air")
	await _shoot("calm")
	await _frames(3, 6.0, Vector2(_trees()[0]))
	await _shoot("straight")

func _show_wind() -> void:
	_calendar(_windiest(2, "storm"))
	await _frames(45, 13.0)
	_check(view.weather.wind.length() > 0.8, "A storm blows")
	_check(view._leaves._torn.emitting, "Leaves fly in summer storms")
	await _shoot("wind")
	await _frames(3, 6.0, Vector2(_trees()[0]))
	await _shoot("bent")

func _show_people() -> void:
	_calendar(_windiest(2, "storm"))
	var wind := Wind.at(sim.calendar_time(), sim.weather_seed())
	var start := _open_ground()
	var index := 0
	var side := wind.normalized().orthogonal()
	for npc: Dictionary in sim.data.npcs.values():
		var place := start + side * (0.8 + 0.8 * (index / 2)) * (1.0 if index % 2 == 0 else -1.0)
		npc.x = place.x
		npc.y = place.y
		index += 1
	sim.data.players[hero].merge({"x": start.x, "y": start.y}, true)
	var enemies: Array = sim.data.bandits.values().slice(0, 2)
	for enemy: Dictionary in enemies:
		var place := start - wind.normalized() * 1.2 + side * 0.8 * enemies.find(enemy)
		enemy.x = place.x
		enemy.y = place.y
	for step in 40:
		# Everyone walks into the wind.
		for record: Dictionary in sim.data.npcs.values() + enemies + [sim.data.players[hero]]:
			record.x = float(record.x) - wind.normalized().x * 0.045
			record.y = float(record.y) - wind.normalized().y * 0.045
		await _frames(2, 3.2, start - wind.normalized() * (0.045 * step), step > 37)
	var shielded := 0
	var enemies_shielded := 0
	for entity: Dictionary in view._entities.values():
		if entity.has("body_motion"):
			shielded += int(entity.body_motion._shield > 0.5)
			enemies_shielded += int(entity.group == "bandits" and entity.body_motion._shield > 0.5)
	if options.get("quality", "high") != "low":
		_check(shielded >= 3, "People shield their faces: %d" % shielded)
		_check(enemies_shielded >= 2, "Enemies shield their faces: %d" % enemies_shielded)
	await _shoot("people")
	view._turn = PI * 0.75
	view._yaw = view._turn
	await _frames(2, 1.7, sim.position(sim.data.players[hero]))
	await _shoot("face")
	view._turn = 0.0
	view._yaw = 0.0

func _show_bolt() -> void:
	_calendar(_windiest(2, "storm"))
	await _frames(6, 11.0, Vector2(_trees()[0]))
	sim.storms.strike(sim, Vector2(_trees()[0]))
	await _frames(1, 11.0, Vector2(_trees()[0]))
	_check(view.find_children("Lightning", "Node3D", true, false).size() == 1, "A bolt is seen")
	await _shoot("bolt")
	await _frames(20, 11.0, Vector2(_trees()[0]))
	_check(view.find_children("Lightning*", "Node3D", true, false).is_empty(), "The bolt is gone")

func _show_fire() -> void:
	_calendar(_windiest(2, "clear"))
	var trees := _trees()
	for index in 4:
		sim.storms.ignite(sim, trees[index])
	var house := ""
	for id: String in sim.data.buildings:
		if sim.data.buildings[id].type == "house" and not str(sim.data.buildings[id].owner).is_empty():
			house = id
			sim.storms.ignite_building(sim, id)
			break
	for entry: Dictionary in sim.data.deposits.values():
		if entry.has("burning"):
			entry.burning = sim.clock - 11.0
			entry.burns = 30.0
	await _frames(60, 13.0, Vector2(trees[0]))
	# The larger village leaves few trees near by, and some of them stand beyond the edge of the picture.
	var near := trees.slice(0, 4).filter(func(cell: Vector2i) -> bool: return view._resources.has(cell))
	var lit: int = near.filter(func(cell: Vector2i) -> bool: return view._wildfire._fires.has(sim.cell_key(cell))).size()
	_check(near.size() >= 2 and lit == near.size(), "The trees near by are shown burning: %d of %d" % [lit, near.size()])
	await _shoot("fire")
	await _frames(4, 13.0, sim.position(sim.data.buildings[house]))
	_check(view._wildfire._fires.has("buildings:" + house), "The house is shown burning")
	for id: String in sim.data.buildings:
		if sim.data.buildings[id].has("burning"):
			await _frames(30, 6.5, sim.position(sim.data.buildings[id]))
			await _shoot("house")
			sim.data.buildings[id].erase("burning")

func _show_fallen() -> void:
	_calendar(_windiest(2, "clear"))
	var trees := _trees()
	sim.storms.topple_tree(sim, trees[0], 0.0)
	sim.storms._fell(sim, trees[1], 0.0, true)
	await _frames(12, 8.0, Vector2(trees[0]))
	await _shoot("falling")
	await _frames(45, 8.0, Vector2(trees[0]))
	var remains: Node3D = view._resources[trees[0]].node
	_check((-remains.basis.x.normalized()).distance_to(Vector3.RIGHT) < 0.01, "The tree lies where the wind pushed it")
	await _shoot("fallen")

func _show_autumn() -> void:
	_calendar(_windiest(5, "clear"))
	await _frames(70, 11.0, Vector2(_trees()[0]))
	_check(view._leaves._loose.emitting, "Leaves fall in an autumn breeze")
	await _shoot("autumn")

func _frames(count: int, size: float, middle := Vector2.INF, drawn := true) -> void:
	var focus := sim.position(sim.data.settlements.values()[0]) if middle == Vector2.INF else middle
	for index in count:
		sim.clock += 1.0 / 30.0
		sim.wind = Wind.at(sim.calendar_time(), sim.weather_seed())
		if index % 3 == 0 or count < 3:
			sim.refresh_spatial()
			view.set_snapshot(sim.snapshot(hero).duplicate(true), "")
		view._zoom = size
		view.camera.size = size
		view.snap_focus(focus)
		# Only the last frames are drawn, the rest just let time pass.
		RenderingServer.render_loop_enabled = drawn and index >= count - 3
		await process_frame

func _shoot(id: String) -> void:
	if not options.has("out"):
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(options.out)
	root.get_texture().get_image().save_png(str(options.out).path_join(id + ".png"))

func _calendar(second: float) -> void:
	sim.calendar_offset = second - sim.clock

## The second of the day with the strongest or the weakest wind in this weather.
func _windiest(day: int, weather: String, calmest := false) -> float:
	var best := INF if calmest else 0.0
	var found := 0.0
	# The clear part of the day before the rain. Storms come in the afternoon.
	for second in range(8, 70 if weather == "clear" else 240):
		var at := day * Calendar.DAY_SECONDS + second
		var strength := Wind.strength(at, sim.weather_seed())
		if Calendar.weather(at, sim.weather_seed()) == weather and (strength < best if calmest else strength > best):
			best = strength
			found = at
	return found

## Standing trees, the nearest to the village first.
func _trees() -> Array[Vector2i]:
	var middle := Vector2i(sim.position(sim.data.settlements.values()[0]).round())
	var found: Array[Vector2i] = []
	for y in range(-16, 17):
		for x in range(-16, 17):
			if sim.storms._stands(sim, middle + Vector2i(x, y)) and Vector2(x, y).length() > 7.0 and view.fog.is_visible(middle + Vector2i(x, y)):
				found.append(middle + Vector2i(x, y))
	found.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.distance_squared_to(found[0]) < b.distance_squared_to(found[0]))
	return found

func _open_ground() -> Vector2:
	var middle := Vector2i(sim.position(sim.data.settlements.values()[0]).round())
	for ring in range(4, 20):
		for y in range(-ring, ring + 1):
			for x in range(-ring, ring + 1):
				var free := true
				for down in range(-3, 4):
					for right in range(-3, 4):
						var cell := middle + Vector2i(x + right, y + down)
						free = free and sim.can_move(Vector2(cell)) and sim._obstacle_radius(cell) <= 0.0 and not sim.footprint.has(cell)
				if free:
					return Vector2(middle + Vector2i(x, y))
	return Vector2(middle)

func _check(condition: bool, message: String) -> void:
	print("  ", "ok   " if condition else "FAIL ", message)
	_passed = _passed and condition
