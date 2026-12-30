extends "res://tests/pickup_view.gd"
## Two whole games side by side over ENet at the camp of Elshibek: he waits, fights, sits down, answers a click and gets up.
## godot --path . --fixed-fps 30 -s tests/elshibek_view.gd -- --port=24791 [--out=/folder] [--size=900x700] [--zoom=1.9]   (needs a window)

const Elshibek = preload("res://scripts/elshibek.gd")
const ID := Elshibek.CAMP + "_bandit_1"

var enemy: Dictionary
var heard := {"Host": [], "Guest": []}

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	if options.has("size"):
		extent = Vector2i(int(options.size.get_slice("x", 0)), int(options.size.get_slice("x", 1)))
	if options.has("out"):
		DirAccess.make_dir_recursive_absolute(options.out)
	var port := int(options.get("port", "24791"))
	host = _game("Host")
	guest = _game("Guest")
	_check(host.session.host_named("Елшибек", "127.0.0.1", port, "Алёна", HOST_KEY, {}, "user://elshibek-view-%d.json" % Time.get_ticks_usec()).is_empty()
		and host.session.confirm_host_start(), "open the world")
	_check(guest.session.connect_to("127.0.0.1", port, "Ярослав", GUEST_KEY) == OK, "join it")
	await _until(func() -> bool: return guest.session.lobby_state.get("started", false), "the room is open")
	guest.session.enter_running_world()
	if not await _until(func() -> bool: return not guest.client.frame.is_empty() and not host.client.frame.is_empty(), "both play"):
		_finish()
		return
	sim = host.session.simulation
	sim.calendar_offset = 60.0 - sim.clock
	enemy = sim.data.bandits[ID]
	for game in [host, guest]:
		var name: String = game.window.name
		game.client.settings_view.hide()
		game.client.view.zoom_by(float(options.get("zoom", "1.9")))
		if not game.client.panel.is_empty():
			game.client.toggle_panel("")
		sim.data.players[game.client.own_id].bag[0] = {"item": "iron_sword", "qty": 1}
		sim.intents[game.client.own_id].grace_until = INF
		game.client.view.sounds.heard.connect(func(cue: String, _place: Vector2) -> void:
			if cue.begins_with("voice/elshibek"):
				heard[name].append(cue.get_slice("-", 1)))
	var post := Sim.position(enemy)
	# First a walk away, then up to him: his greeting belongs to whoever comes near.
	for game in [host, guest]:
		_place(game, _free(post, 12.0, 0.0))
	await _until(func() -> bool: return _entity(host).size() > 0 and _entity(guest).size() > 0, "both see him from afar")
	await _pass(30)
	_check(not heard.Guest.has("greet"), "he is silent from afar")
	for game in [host, guest]:
		_place(game, _free(post, 8.0, 0.0))
	await _until(func() -> bool: return heard.Guest.has("greet") and heard.Host.has("greet"), "he speaks to those who come near")
	_place(host, _free(post, 3.2, 0.6))
	_place(guest, _free(post, 2.4, 2.2))
	await _until(func() -> bool: return _entity(host).size() > 0 and _entity(guest).size() > 0, "both see him")
	await _pass(24)
	await _shoot("1-waits")
	for game in [host, guest]:
		sim.intents[game.client.own_id].grace_until = 0.0
	await _until(func() -> bool:
		_heal()
		return _clip(guest) == "Attack" and heard.Guest.has("fight"), "he fights and shouts")
	await _pass(3)
	await _shoot("2-fights")
	enemy.health = 1.0
	sim._hit_bandit(sim.data.players[guest.client.own_id], ID, 5.0, Sim.position(enemy), true)
	await _until(func() -> bool: return _clip(guest) == "snow/Sit" and _clip(host) == "snow/Sit", "he sits down")
	_heal()
	await _pass(30)
	_check(not _entity(guest).get("dying", false), "he does not fall dead")
	await _shoot("3-sits")
	# A click on him, exactly as the player does it.
	_place(guest, _free(Sim.position(enemy), 1.4, 1.2))
	await _pass(20)
	var view: Node = guest.client.view
	_check(view.bandit_at_point(Sim.position(enemy)) == ID, "the pointer finds him on the ground")
	guest.client._act_on({"action": "talk", "id": ID})
	await _until(func() -> bool: return heard.Guest.has("sitting") and heard.Host.has("sitting"), "both hear his answer")
	await _shoot("3-talks")
	await _until(func() -> bool: return enemy.state == "rise", "an hour passes")
	await _pass(12)
	await _shoot("4-gets-up")
	await _until(func() -> bool:
		_heal()
		return _clip(guest) == "Attack", "he fights again")
	for name: String in heard:
		_check(["greet", "fight", "beaten", "sitting", "again"].all(func(line: String) -> bool: return heard[name].has(line)), name + " hears all five lines: " + str(heard[name]))
	for game in [host, guest]:
		sim.intents[game.client.own_id].grace_until = INF
	guest.client.toggle_panel("map")
	await _pass(20)
	await _shoot("5-map")
	print("ELSHIBEK_VIEW_OK" if _passed else "ELSHIBEK_VIEW_FAILED")
	quit(0 if _passed else 1)

func _free(middle: Vector2, radius: float, start: float) -> Vector2:
	for turn in 24:
		var place := middle + Vector2.from_angle(start + TAU * turn / 24.0) * radius
		if sim.can_move(place) and not sim.is_obstacle(Vector2i(place.round())):
			return place
	return middle

func _heal() -> void:
	for game in [host, guest]:
		sim.data.players[game.client.own_id].merge({"health": 100.0, "stamina": 100.0}, true)

func _entity(game: Dictionary) -> Dictionary:
	return game.client.view._entities.get("bandits:" + ID, {})

func _clip(game: Dictionary) -> String:
	return "" if _entity(game).is_empty() else _entity(game).animation.current_animation
