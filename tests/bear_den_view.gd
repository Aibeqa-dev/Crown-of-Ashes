extends "res://tests/pickup_view.gd"
## Two whole games side by side over ENet at the bear den: the bear by day, its roar, paw and slam, a thief at night,
## the den in winter and the bear cloak.
## godot --path . --fixed-fps 30 -s tests/bear_den_view.gd -- --port=24781 [--out=/folder] [--size=900x700] [--stage=day] [--zoom=1.9]   (needs a window)

const Bear = preload("res://scripts/den_bear.gd")
const Calendar = preload("res://scripts/game_calendar.gd")

var den: Vector2
var bear: Dictionary

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	if options.has("size"):
		extent = Vector2i(int(options.size.get_slice("x", 0)), int(options.size.get_slice("x", 1)))
	if options.has("out"):
		DirAccess.make_dir_recursive_absolute(options.out)
	var port := int(options.get("port", "24781"))
	host = _game("Host")
	guest = _game("Guest")
	_check(host.session.host_named("Логово", "127.0.0.1", port, "Алёна", HOST_KEY, {}, "user://den-view-%d.json" % Time.get_ticks_usec()).is_empty()
		and host.session.confirm_host_start(), "open the world")
	_check(guest.session.connect_to("127.0.0.1", port, "Ярослав", GUEST_KEY) == OK, "join it")
	await _until(func() -> bool: return guest.session.lobby_state.get("started", false), "the room is open")
	guest.session.enter_running_world()
	if not await _until(func() -> bool: return not guest.client.frame.is_empty() and not host.client.frame.is_empty(), "both play"):
		_finish()
		return
	sim = host.session.simulation
	den = Sim.position(sim.data.rescue_camps[Bear.CAMP])
	bear = sim.data.animals[Bear.ID]
	for game in [host, guest]:
		game.client.settings_view.hide()
		game.client.view.zoom_by(float(options.get("zoom", "1.6")))
		if not game.client.panel.is_empty():
			game.client.toggle_panel("")
	# --stage=day plays only one part, so that the parts can run side by side.
	for stage: String in options.get("stage", "day,night,winter").split(","):
		match stage:
			"day": await _day()
			"night": await _night()
			"winter": await _winter()
	print("BEAR_DEN_VIEW_OK" if _passed else "BEAR_DEN_VIEW_FAILED")
	quit(0 if _passed else 1)

func _heal() -> void:
	for game in [host, guest]:
		sim.data.players[game.client.own_id].merge({"health": 100.0, "stamina": 100.0}, true)

func _sees(game: Dictionary) -> bool:
	return game.client.view._entities.has("animals:" + Bear.ID) and game.client.view._entities.has("chests:" + Bear.CAMP)

func _clip(game: Dictionary) -> String:
	return game.client.view._entities["animals:" + Bear.ID].animation.current_animation

func _day() -> void:
	sim.calendar_offset = 60.0 - sim.clock
	for game in [host, guest]:
		sim.data.players[game.client.own_id].bag[0] = {"item": "iron_sword", "qty": 1}
		sim.intents[game.client.own_id].grace_until = INF
	_place(host, den + Vector2(-3.0, 3.0))
	_place(guest, den + Vector2(0.4, 4.6))
	await _until(func() -> bool: return _sees(host) and _sees(guest), "both see the bear and its furs")
	await _until(func() -> bool: return guest.client.frame.places[Bear.CAMP].kind == "den", "the map knows the den")
	await _pass(12)
	await _shoot("day-calm")
	_place(guest, den + Vector2(-0.6, 1.0))
	await _until(func() -> bool: return guest.client._interaction_target().get("action", "") == "open_chest", "the furs are at hand")
	guest.client.gather()
	await _pass(8)
	_check(not sim.data.rescue_camps[Bear.CAMP].chest.opened, "the bear keeps them")
	await _shoot("day-guards")
	for game in [host, guest]:
		sim.intents[game.client.own_id].erase("grace_until")
	await _until(func() -> bool: return _clip(guest) == "Howl", "the bear roars")
	await _pass(12)
	await _shoot("day-roar")
	var seen := {}
	await _until(func() -> bool:
		_heal()
		if _clip(guest) == "Attack":
			seen.paw = true
		if bear.has("cast") and float(bear.cast.at) - sim.clock < 0.45 and _clip(guest) == "Slam":
			seen.slam = true
		return seen.has("slam"), "it rears up over a mark on the ground")
	await _shoot("day-slam")
	_check(not guest.client.view._boss_marks._marks.is_empty(), "the mark is shown")
	_place(host, den + Vector2(-9.0, 9.0))
	await _until(func() -> bool:
		_heal()
		return _clip(guest) == "Attack", "the paw strikes")
	await _pass(5)
	await _shoot("day-paw")
	sim._hit_animal(sim.data.players[guest.client.own_id], Bear.ID, 1000.0, den)
	await _until(func() -> bool: return not guest.client.frame.animals.has(Bear.ID), "the bear falls")
	await _pass(24)
	await _shoot("day-dead")

func _night() -> void:
	sim.calendar_offset = 300.0 - sim.clock
	bear.merge({"state": "sleep", "x": bear.home_x, "y": bear.home_y}, true)
	var thief: String = guest.client.own_id
	_place(host, den + Vector2(-6.0, 5.0))
	_place(guest, den + Vector2(-1.0, 0.8))
	var creep := func() -> void:
		sim.intents[thief].merge({"crouch": true, "input_until": INF}, true)
	sim.intents[thief].grace_until = INF
	await _until(func() -> bool:
		creep.call()
		return _sees(guest) and _clip(guest) == "Sleep" and sim.is_crouching(thief), "the bear sleeps and the thief creeps")
	for _step in 14:
		creep.call()
		await _pass(1)
	await _shoot("night-creep")
	sim.intents[thief].erase("grace_until")
	guest.client.gather()
	await _until(func() -> bool: return sim.data.rescue_camps[Bear.CAMP].chest.opened, "the furs are taken")
	await _until(func() -> bool: return _clip(guest) == "Howl" and not guest.client.view._entities["chests:" + Bear.CAMP].visual._furs.visible, "the bear is awake, its bed is bare")
	await _pass(10)
	await _shoot("night-awake")

func _winter() -> void:
	sim.calendar_offset = Calendar.DAY_SECONDS * 6.0 + 40.0 - sim.clock
	bear.merge({"state": "sleep", "x": bear.home_x, "y": bear.home_y}, true)
	for game in [host, guest]:
		var hero: Dictionary = sim.data.players[game.client.own_id]
		hero.bag[8] = {"item": "bear_cloak", "qty": 1}
		hero.bag[9] = {"item": "bear_hide", "qty": 2}
		sim.intents[game.client.own_id].grace_until = INF
	_place(host, den + Vector2(-1.6, 6.0))
	_place(guest, den + Vector2(0.6, 6.4))
	await _until(func() -> bool: return _sees(guest) and guest.client.inventory_view.bag[8].get("item") == "bear_cloak", "the cloak is in the bag")
	guest.client.toggle_panel("inventory")
	guest.client.inventory_view.select_slot(9)
	await _pass(10)
	await _shoot("winter-bag")
	guest.client.toggle_panel("")
	for game in [host, guest]:
		sim.wear_gear(sim.data.players[game.client.own_id], 8, "shoulders")
		_check(sim.data.players[game.client.own_id].gear.get("shoulders") == "bear_cloak", "the cloak is on")
	await _until(func() -> bool: return guest.client.view._entities["players:" + host.client.own_id].visual.find_children("*Gear_bear_cloak*", "", true, false).size() > 0, "the cloak is on the shoulders")
	await _pass(30)
	await _shoot("winter-cloaks")
	guest.client.toggle_panel("map")
	await _pass(20)
	await _shoot("winter-map")
