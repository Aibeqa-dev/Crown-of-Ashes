extends "res://tests/pickup_view.gd"
## Two whole games over ENet: each player sees and hears what troubles both heroes.
## godot --path . --fixed-fps 30 -s tests/hero_lines_view.gd -- --port=24761 [--out=/folder] [--size=1280x760]

const Looks = preload("res://art/character_sprites.gd")

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	if options.has("size"):
		extent = Vector2i(int(options.size.get_slice("x", 0)), int(options.size.get_slice("x", 1)))
	if options.has("out"):
		DirAccess.make_dir_recursive_absolute(options.out)
	host = _game("Host")
	guest = _game("Guest")
	_check(host.session.host_named("Фразы", "127.0.0.1", int(options.get("port", "24761")), "Алёна", HOST_KEY, Looks.normalized({"gender": 1, "voice": 3}),
		"user://hero-lines-view-%d.json" % Time.get_ticks_usec()).is_empty() and host.session.confirm_host_start(), "open the world")
	_check(guest.session.connect_to("127.0.0.1", int(options.get("port", "24761")), "Ярослав", GUEST_KEY) == OK, "join it")
	await _until(func() -> bool: return guest.session.lobby_state.get("started", false), "the room is open")
	guest.session.enter_running_world()
	if not await _until(func() -> bool: return not guest.client.frame.is_empty() and not host.client.frame.is_empty(), "both play"):
		_end()
		return
	sim = host.session.simulation
	Village.settle(sim, host.client.own_id, 0.0, {"log": 6})
	sim.calendar_offset = 30.0 - sim.clock
	var middle := _open_ground()
	_place(host, middle + Vector2(-1.1, 0.0))
	_place(guest, middle + Vector2(1.1, 0.0))
	var heard := {"Host": [], "Guest": []}
	for game: Dictionary in [host, guest]:
		game.client.settings_view.hide()
		game.client.view.zoom_by(4.0)
		if not game.client.panel.is_empty():
			game.client.toggle_panel("")
		game.client.view.sounds.heard.connect(func(cue: String, _place_heard: Vector2) -> void: heard[str(game.window.name)].append(cue))
	await _pass(60)
	var first: Dictionary = sim.data.players[host.client.own_id]
	var second: Dictionary = sim.data.players[guest.client.own_id]
	first.health = 25.0
	second.satiety = 20.0
	await _until(func() -> bool: return _all_say("wounded", "hungry"), "both see both lines")
	await _pass(12)
	await _shoot("lines-1")
	for title: String in heard:
		_check("voice/ann-wounded" in heard[title], "%s hears that Alyona is wounded: %s" % [title, heard[title]])
		_check(heard[title].any(func(cue: String) -> bool: return cue.begins_with("voice/") and cue.ends_with("-hungry")), title + " hears the hungry one")
	first.health = 100.0
	second.satiety = 100.0
	# Guards of a camp may be near, and a hero who falls would say nothing.
	for _index in 150:
		_keep(first, second, middle)
		await _pass(1)
	first.stamina = 3.0
	second.warmth = 25.0
	var hour := 0.0
	while not Sim.Calendar.is_night(hour):
		hour += 10.0
	sim.calendar_offset = hour + 60.0 - sim.clock
	_check(not Sim.Services.has_nearby_heat(sim, Sim.position(second)), "no fire is near")
	await _until(func() -> bool:
		_keep(first, second, middle)
		return _says(host, "tired"), "then she is tired")
	await _until(func() -> bool:
		_keep(first, second, middle)
		return _says(guest, "cold"), "and he freezes at night")
	await _pass(12)
	await _shoot("lines-2")
	_end()

func _keep(first: Dictionary, second: Dictionary, middle: Vector2) -> void:
	first.health = 100.0
	second.health = 100.0
	_place(host, middle + Vector2(-1.1, 0.0))
	_place(guest, middle + Vector2(1.1, 0.0))

func _says(game: Dictionary, kind: String) -> bool:
	return [host, guest].all(func(watcher: Dictionary) -> bool:
		return watcher.client.view._hero_lines.spoken(game.client.own_id) == kind)

func _all_say(first: String, second: String) -> bool:
	return _says(host, first) and _says(guest, second)

func _end() -> void:
	print("HERO_LINES_VIEW_OK" if _passed else "HERO_LINES_VIEW_FAILED")
	quit(0 if _passed else 1)
