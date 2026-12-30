extends "res://tests/pickup_view.gd"
## Two whole games side by side over ENet: the evening at the fire, the night and the morning of the village.
## godot --path . --fixed-fps 30 -s tests/resident_routine_view.gd -- --port=24797 [--out=/folder] [--size=900x700] [--zoom=1.8]   (needs a window)

const Routine = preload("res://scripts/resident_routine.gd")
const Motion = preload("res://scripts/snow_motion_3d.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const HOUR := Calendar.DAY_SECONDS / 24.0

var words := {}

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	if options.has("size"):
		extent = Vector2i(int(options.size.get_slice("x", 0)), int(options.size.get_slice("x", 1)))
	if options.has("out"):
		DirAccess.make_dir_recursive_absolute(options.out)
	var port := int(options.get("port", "24797"))
	host = _game("Host")
	guest = _game("Guest")
	_check(host.session.host_named("Вечер", "127.0.0.1", port, "Алёна", HOST_KEY, {}, "user://routine-view-%d.json" % Time.get_ticks_usec()).is_empty()
		and host.session.confirm_host_start(), "open the world")
	_check(guest.session.connect_to("127.0.0.1", port, "Ярослав", GUEST_KEY) == OK, "join it")
	await _until(func() -> bool: return guest.session.lobby_state.get("started", false), "the room is open")
	guest.session.enter_running_world()
	if not await _until(func() -> bool: return not guest.client.frame.is_empty() and not host.client.frame.is_empty(), "both play"):
		quit(1)
		return
	sim = host.session.simulation
	Village.settle(sim, host.client.own_id, sim.clock, {"firewood": 40, "camp_meal": 20})
	var houses: Array = sim.data.buildings.keys().filter(func(id: String) -> bool: return sim.data.buildings[id].type == "house" and not str(sim.data.buildings[id].owner).is_empty())
	var people: Array = sim.data.npcs.keys()
	for index in people.size():
		sim.data.npcs[people[index]].merge({"role": "idle", "clothing": "clothing", "home": houses[index % houses.size()]}, true)
	sim.data.first_raid.merge({"due_at": 1.0e9, "due_minute": 1 << 40}, true)
	# The fire of the village burns on an open place, so that no house hides the people.
	var owner: String = sim.settlement_owner(host.client.own_id)
	for id: String in sim.data.buildings.keys():
		if sim.data.buildings[id].type == "campfire" and sim.data.buildings[id].owner == owner:
			sim._destroy_building(id, sim.data.buildings[id], false)
	for game in [host, guest]:
		sim.intents[game.client.own_id].grace_until = INF
	var fire := _clearing()
	var hearth: String = sim.place_building(owner, "campfire", Vector2i(fire), {})
	sim.data.buildings[hearth].progress = 100.0
	sim.building_finished(sim.data.buildings[hearth])
	for game in [host, guest]:
		game.client.settings_view.hide()
		game.client.view.zoom_by(float(options.get("zoom", "1.8")))
		if not game.client.panel.is_empty():
			game.client.toggle_panel("")
		if options.has("bare"):
			game.client.layer.hide()
	_place(host, fire + Vector2(-2.0, 2.0))
	_place(guest, fire + Vector2(2.6, -1.4))
	_set_hour(20.7)
	await _until(func() -> bool: return people.all(func(id: String) -> bool: return _clip(guest, id) in Motion.SEATED and _clip(host, id) in Motion.SEATED), "all sit at the fire in both games")
	await _until(func() -> bool: return _listen(), "somebody talks in both games")
	await _pass(12)
	await _shoot("1-supper")
	if options.has("supper"):
		quit(0 if _passed else 1)
		return
	for index in 3:
		await _until(func() -> bool: return people.any(func(id: String) -> bool: return _clip(guest, id) == str([Motion.EAT, Motion.TALK, Motion.SIT][index])), "clip %d is seen" % index)
		await _pass(24)
		await _shoot("2-moment-%d" % index)
	_set_hour(22.6)
	await _until(func() -> bool: return people.any(func(id: String) -> bool: return sim.data.npcs[id].job_status == Routine.TO_BED), "they go to bed")
	await _pass(30)
	await _shoot("3-to-bed")
	_set_hour(23.5)
	await _until(func() -> bool: return guest.client.frame.npcs.is_empty() and host.client.frame.npcs.is_empty(), "the village sleeps")
	_set_hour(6.2)
	await _until(func() -> bool: return guest.client.frame.npcs.size() == people.size(), "everybody is up again")
	await _shoot("4-morning")
	# Without a roof they lie by the fire.
	for building: Dictionary in sim.data.buildings.values():
		if building.type in ["house", "shelter"]:
			building.progress = 50.0
	_set_hour(0.5)
	await _until(func() -> bool: return people.all(func(id: String) -> bool: return _clip(guest, id) == str(Motion.SLEEP)), "without a roof they lie by the fire")
	await _pass(20)
	await _shoot("5-outside")
	print("ROUTINE_VIEW_OK" if _passed else "ROUTINE_VIEW_FAILED")
	quit(0 if _passed else 1)

## The free place nearest to the village with nothing tall between it and the camera.
func _clearing() -> Vector2:
	var center := Sim.position(sim.data.settlements[sim.settlement_owner(host.client.own_id)])
	for ring in range(4, 20):
		for turn in 32:
			var place := (center + Vector2.from_angle(TAU * turn / 32.0) * ring).round()
			var free: bool = sim.data.rescue_camps.values().all(func(camp: Dictionary) -> bool: return Sim.position(camp).distance_to(place) > 7.0)
			for y in range(-3, 7):
				for x in range(-3, 6):
					var cell := Vector2i(place) + Vector2i(x, y)
					if absf(x * 0.8 - y * 0.6) < 3.0:
						free = free and not sim.footprint.has(cell) and sim.world.resource_at(cell) != "wood" and (maxi(absi(x), absi(y)) > 3 or not sim.is_obstacle(cell) and sim.can_move(Vector2(cell)))
			if free:
				return place
	_check(false, "a clearing")
	return center

func _set_hour(hour: float) -> void:
	sim.calendar_offset += fposmod(hour - Routine.minute_of_day(sim.calendar_time()) / 60.0, 24.0) * HOUR

func _listen() -> bool:
	for game in [host, guest]:
		if not game.client.view._fireside.spoken().is_empty():
			words[game.window.name] = true
	return words.size() == 2 and not guest.client.view._fireside.spoken().is_empty()

func _clip(game: Dictionary, id: String) -> String:
	var entity: Dictionary = game.client.view._entities.get("npcs:" + id, {})
	return "" if entity.is_empty() else entity.animation.current_animation
