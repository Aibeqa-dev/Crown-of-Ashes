extends "res://tests/two_games.gd"
## Two whole games side by side over ENet: a moat around a house, and the guest digs one more cell of it with the mouse, and a resident helps.
## godot --path . --fixed-fps 30 -s tests/trench_view.gd -- --port=24761 [--out=/folder] [--only=135] [--size=1280x760]   (needs a window)

const Placement = preload("res://scripts/building_placement.gd")
const Trenches = preload("res://scripts/trench_system.gd")
const World = preload("res://scripts/world_system.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")

func _run() -> void:
	if not await _start("Тихо", "trench-view", 24761):
		_finish()
		return
	sim.calendar_offset = 40.0 - sim.clock
	var middle := Vector2i(Sim.position(sim.data.players[host.client.own_id]).round())
	Worlds.clear_glade(sim, middle)
	var ring := _moat()
	if not _check(ring.size() > 12, "plan a moat of %d cells" % ring.size()):
		_finish()
		return
	# The guest digs the last cell of the plan.
	var last: Vector2i = ring.pop_back()
	var stand := _beside(last, ring)
	_place(guest, Vector2(stand).lerp(Vector2(last), 0.25))
	_place(host, Vector2(_beside(stand, ring, [last])))
	var id: String = guest.client.own_id
	var bag: Array = sim.data.players[id].bag
	Pack.add(bag, "shovel", 1)
	for slot in bag.size():
		if bag[slot].get("item", "") == "shovel":
			sim.data.players[id].equipped = slot
	_clear_screens(float(options.get("zoom", "1.3")))
	await _pass(50)
	await _shoot("0-before")
	for cell in ring:
		sim.data.excavations[Sim.cell_key(cell)] = {"x": cell.x, "y": cell.y, "water": true}
	sim.world.set_trenches(Trenches.saved(sim.data))
	sim.land_changed()
	await _until(func() -> bool: return guest.client.world.trench_list().size() == ring.size() * 2, "the guest's land gets the trenches")
	await _pass(20)
	_check(guest.client.world.is_swimmable(ring[0]), "and they are water there")
	# A worker thread shapes the banks.
	await _until(func() -> bool: return [host, guest].all(func(game: Dictionary) -> bool:
		var terrain: Node3D = game.client.view._terrain
		return terrain._stale.is_empty() and terrain._job_id < 0), "both games shape the banks")
	_check(guest.client.view._terrain.height_at(Vector2(ring[0])) <= World.WATER_SURFACE_Y + 0.001, "the ground lies under the water")
	_check(host.client.view._terrain.height_at(Vector2(ring[0])) <= World.WATER_SURFACE_Y + 0.001, "on the host as well")
	_point(guest, last)
	await _pass(6)
	_check(guest.client.view.trench_works._marker != null and guest.client.view.trench_works._allowed, "the cell under the cursor is marked")
	await _shoot("1-choose")
	var spot := sim.standing_cell(Vector2(last) + (Vector2(last) - Vector2(stand)) * 3.0)
	sim.data.npcs["n_helper"] = {"owner": sim.settlement_owner(id), "name": "Лада", "x": spot.x, "y": spot.y, "health": 100.0, "role": "idle",
		"state": "idle", "carried": 0, "worked": 0, "delivered": 0, "bag": Pack.new_bag(), "tool": ""}
	guest.client.primary()
	await _until(func() -> bool: return host.client.frame.players[id].has("digging"), "the host sees the digging")
	sim.data.excavations[Sim.cell_key(last)].seconds = 13.0
	await _pass(20)
	_check(guest.client.view._entities["players:" + id].animation.current_animation == &"snow/Dig", "with its own clip")
	await _until(func() -> bool:
		sim.data.excavations[Sim.cell_key(last)].seconds = 13.0
		var helper: Dictionary = guest.client.view._entities.get("npcs:n_helper", {})
		return not helper.is_empty() and helper.animation.current_animation == &"snow/Dig", "a resident comes and digs as well")
	var hands: Node3D = Avatar.held_node(guest.client.view._entities["npcs:n_helper"].visual)
	_check(hands.shown == "shovel", "with a shovel")
	for step in 6:
		await _pass(8)
		await _shoot("2-dig-%d" % step)
	sim.data.excavations[Sim.cell_key(last)].seconds = 29.0
	await _until(func() -> bool: return guest.client.world.is_trench(last) and host.client.world.is_trench(last), "both get the new cell")
	await _pass(25)
	await _shoot("3-done")
	_check(guest.client.view._entities["players:" + id].animation.current_animation != &"snow/Dig", "the hero stops")
	_check(hands.shown != "shovel", "and the resident puts the shovel away")
	await _check_line(ring + [last])
	for game in [host, guest]:
		game.client.view.zoom_by(float(options.get("far", "0.6")))
	await _pass(30)
	await _shoot("4-moat")
	_finish()

## The guest draws a line away from the moat with the mouse, and the resident digs it without further orders.
func _check_line(moat: Array) -> void:
	var line: Array[Vector2i] = []
	for cell: Vector2i in moat:
		for side in World.DIRECTIONS:
			var way: Array[Vector2i] = []
			for step in range(1, 5):
				way.append(cell + side * step)
			if line.is_empty() and way.all(_is_free) and Vector2(way[3]).distance_to(Sim.position(sim.data.players[guest.client.own_id])) < 9.0:
				line = way
	if not _check(not line.is_empty(), "find room for a line"):
		return
	_point(guest, line[0])
	_click(guest, MOUSE_BUTTON_LEFT, true)
	_check(guest.client.trench_drag_start == line[0], "a press begins the line")
	_point(guest, line[3])
	await _pass(8)
	_check(guest.client.view.trench_works._marked == line and guest.client.view.trench_works._allowed, "the line is shown while it is drawn")
	await _shoot("5-draw")
	_click(guest, MOUSE_BUTTON_LEFT, false)
	await _until(func() -> bool: return host.client.view.trench_works._planned.size() == 12, "both games show the marks")
	_check(sim.trenches.plan_list().size() == 12, "the host knows them")
	await _until(func() -> bool: return sim.data.npcs.n_helper.state == "auto_dig" and sim.data.npcs.n_helper.get("working", false), "the resident goes to the line")
	await _pass(45)
	await _shoot("6-line")
	_point(guest, line[2])
	_click(guest, MOUSE_BUTTON_RIGHT, true)
	await _until(func() -> bool: return host.client.view.trench_works._plan == null and guest.client.view.trench_works._plan == null, "the right button takes the marks back")

func _click(game: Dictionary, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = game.client.pointer_position
	game.client._unhandled_input(event)

## Builds a house with room for a ring around it and leads a channel from the ring to natural water.
## The last cell of the ring comes last.
func _moat() -> Array[Vector2i]:
	var start := Vector2i(Sim.position(sim.data.players[host.client.own_id]).round())
	var size: Vector2i = Sim.BUILDINGS.house.footprint
	for reach in range(0, 14):
		for turn in 24:
			var corner := start + Vector2i((Vector2.from_angle(TAU * turn / 24.0) * reach).round())
			var plot := Rect2i(corner - Vector2i.ONE * 3, size + Vector2i.ONE * 6)
			var ring: Array[Vector2i] = []
			var free := true
			for y in range(plot.position.y, plot.end.y):
				for x in range(plot.position.x, plot.end.x):
					var cell := Vector2i(x, y)
					free = free and _is_free(cell)
					if plot.grow(-1).has_point(cell) and not plot.grow(-2).has_point(cell):
						ring.append(cell)
			var channel := _channel(ring) if free else ([] as Array[Vector2i])
			if channel.is_empty():
				continue
			var id: String = sim.place_building(sim.settlement_owner(host.client.own_id), "house", corner, {})
			sim.data.buildings[id].progress = 100.0
			sim.building_finished(sim.data.buildings[id])
			print("house at ", corner, ", channel of ", channel.size())
			return channel + ring
	return []

func _is_free(cell: Vector2i) -> bool:
	return sim.can_build_at(cell) and not sim.is_obstacle(cell)

func _channel(ring: Array[Vector2i]) -> Array[Vector2i]:
	var best: Array[Vector2i] = []
	for from: Vector2i in ring:
		for side: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
			var line: Array[Vector2i] = []
			for step in range(1, 7):
				var cell := from + side * step
				if sim.world.is_swimmable(cell) and not line.is_empty() and (best.is_empty() or line.size() < best.size()):
					best = line
				if cell in ring or not _is_free(cell):
					break
				line.append(cell)
	return best

func _beside(cell: Vector2i, wet: Array[Vector2i], also: Array = []) -> Vector2i:
	for reach: Vector2i in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-2, 0), Vector2i(0, -2)]:
		var there := cell + reach
		if there not in wet and there not in also and sim.can_move(Vector2(there)) and not sim.is_obstacle(there):
			return there
	return cell

func _point(game: Dictionary, cell: Vector2i) -> void:
	game.client.pointer_position = game.client.view.camera.unproject_position(game.client.view._ground(Vector2(cell)))
