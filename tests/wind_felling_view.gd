extends "res://tests/two_games.gd"
## Two whole games over ENet: the arrow on both screens and the one on the ground show where the host lets a felled tree fall,
## however the camera is turned.
## godot --path . --fixed-fps 30 -s tests/wind_felling_view.gd [-- --port=24771 --only=light,calm --out=/folder]   (pictures need a window)

const Rules = preload("res://scripts/resource_rules.gd")
const Wind = preload("res://scripts/wind.gd")
const Calendar = preload("res://scripts/game_calendar.gd")

func _run() -> void:
	extent = Vector2i(1440, 900)
	if await _start("Ветер", "wind-felling", 24771):
		_clear_screens(1.0)
		guest.client.view.zoom_by(1.7)
		var turns := {"light": 0.0, "fresh": 1.1, "gale": -2.0, "calm": 0.4}
		for level: String in options.get("only", "light,fresh,gale,calm").split(","):
			await _fell(level, turns[level])
	_finish()

func _fell(level: String, turn: float) -> void:
	var cell := _lonely_tree()
	var plate: Control = guest.client.hud.wind_plate
	for second in range(100, 40000, 3):
		var bright := Calendar.daylight(second) > 0.7 and (level == "gale" or Calendar.weather(second, sim.weather_seed()) == "clear")
		if bright and plate.level_of(Wind.steady(second, sim.weather_seed())) == level and plate.level_of(Wind.steady(second + 20, sim.weather_seed())) == level:
			sim.calendar_offset = second - sim.clock
			break
	sim.data.players[guest.client.own_id].merge({"x": cell.x - 1.0, "y": cell.y + 0.3, "health": 100.0, "stamina": 100.0}, true)
	sim.data.players[host.client.own_id].merge({"x": cell.x - 1.0, "y": cell.y - 2.5, "health": 100.0}, true)
	var woodcutter: Dictionary = sim.data.players[guest.client.own_id]
	woodcutter.bag[0] = {}
	guest.client.view.turn_by(turn)
	for game in [host, guest]:
		await _until(func() -> bool: return game.client.hud.wind_plate.level == level, "the plate shows %s wind" % level)
	await _pass(60)
	var pointer: Node3D = guest.client.view.felling_arrow
	_check(not pointer.visible, "no arrow on the ground without an axe")
	woodcutter.bag[0] = {"item": "axe", "qty": 1, "durability": 100}
	woodcutter.equipped = 0
	await _until(func() -> bool: return pointer.visible, "the arrow lies on the ground when the axe is in the hand")
	_check(pointer._shown[0] == cell and pointer.position.distance_to(Vector3(cell.x, pointer.position.y, cell.y)) < 0.01, "it belongs to the tree")
	await _pass(5)
	await _shoot(level + "-1")
	var promised: float = pointer._shown[1] / 114.0
	# The hero steps under the tree and back.
	var foot := Vector2(woodcutter.x, woodcutter.y)
	if level != "calm":
		var under := Vector2(cell) + Vector2.from_angle(promised) * 1.2
		woodcutter.merge({"x": under.x, "y": under.y}, true)
		await _until(func() -> bool: return pointer.visible and pointer._shown[2], "it turns red when the hero stands in the way")
		await _shoot(level + "-red")
		woodcutter.merge({"x": foot.x, "y": foot.y}, true)
		await _pass(30)
	promised = pointer._shown[1] / 114.0
	while not sim.strike_deposit(sim.data.players[guest.client.own_id], cell, "wood", Rules.RULES.wood, true).begins_with("tree_felled:"):
		sim.data.players[guest.client.own_id].stamina = 100.0
	var fall := Vector2.from_angle(float(sim.data.deposits[Sim.cell_key(cell)].fall))
	_check(absf(angle_difference(promised, fall.angle())) < 0.25, "the tree falls along the arrow on the ground, %.2f apart" % absf(angle_difference(promised, fall.angle())))
	for game in [host, guest]:
		var arrow: Vector2 = game.client.hud.wind_plate.dial.way
		var camera: Camera3D = game.client.view.camera
		var root_at := Vector3(cell.x, 0.0, cell.y)
		var seen := camera.unproject_position(root_at + Vector3(fall.x, 0.0, fall.y)) - camera.unproject_position(root_at)
		if level == "calm":
			_check(arrow == Vector2.ZERO and absf(fall.angle()) < 0.6, "no arrow in calm air, the tree falls away from the axe")
		else:
			_check(arrow != Vector2.ZERO and absf(arrow.angle_to(seen)) < 0.25, "the arrow points where the tree falls, %.2f apart" % absf(arrow.angle_to(seen)))
	await _pass(60)
	_check(not pointer.visible or pointer._shown[0] != cell, "the arrow goes away with the tree")
	await _shoot(level + "-2")

## A standing tree on open land. Whatever grows around it is cleared away.
func _lonely_tree() -> Vector2i:
	var middle := Vector2i(Sim.position(sim.data.players[host.client.own_id]).round())
	for ring in range(3, 60):
		for y in range(-ring, ring + 1):
			for x in range(-ring, ring + 1):
				var cell := middle + Vector2i(x, y)
				if maxi(absi(x), absi(y)) == ring and sim.storms._stands(sim, cell) and _is_open(cell):
					for spot in _around(cell):
						var kind: String = sim.world.resource_at(spot)
						if spot != cell and not kind.is_empty():
							sim.data.deposits[Sim.cell_key(spot)] = {"x": spot.x, "y": spot.y, "kind": kind, "left": 0, "regrow_at": sim.clock + 9999.0}
					return cell
	_check(false, "a lonely tree")
	return middle

func _is_open(cell: Vector2i) -> bool:
	return _around(cell).all(func(spot: Vector2i) -> bool: return sim.world.is_walkable(spot) and not sim.footprint.has(spot))

func _around(cell: Vector2i) -> Array[Vector2i]:
	var spots: Array[Vector2i] = []
	for y in range(-3, 4):
		for x in range(-3, 4):
			spots.append(cell + Vector2i(x, y))
	return spots

func _until(done: Callable, message: String) -> bool:
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < 40000:
		if done.call():
			return _check(true, message)
		await _pass(1)
	return _check(false, message)

func _shoot(id: String) -> void:
	if not options.has("out"):
		return
	for _index in 2:
		guest.window.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
	guest.window.get_texture().get_image().save_jpg(options.out.path_join(id + ".jpg"), 0.92)
