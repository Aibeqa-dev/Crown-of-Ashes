extends SceneTree
## A guest joins a running world for the first time, over ENet: the guest wakes up, and the host sees it and plays on.
## Then the same guest leaves asleep, comes back, and later returns as an old hero.
## godot --headless --path . -s tests/prologue_guest_smoke.gd -- [--port=24733]

const Network = preload("res://scripts/network_system.gd")
const Drifts = preload("res://scripts/snow_drifts.gd")
const SnowMotion = preload("res://scripts/snow_motion_3d.gd")
const Prologue = preload("res://scripts/prologue.gd")
const Tutorial = preload("res://scripts/tutorial.gd")
const HOST_KEY := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const GUEST_KEY := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

var port := 24733
var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--port="):
			port = int(argument.trim_prefix("--port="))
	var host := _game("Host", {"lang": "ru", "skip-prologue": true})
	_check(host.session.host_named("Мир", "127.0.0.1", port, "Хозяин", HOST_KEY, {}, "user://prologue-guest-%d.json" % Time.get_ticks_usec()).is_empty()
		and host.session.confirm_host_start(), "the host opens a world")
	await _until(func() -> bool: return not host.client.frame.is_empty(), "and plays")
	_check(not host.client.prologue_view.active and not host.client.tutorial.active and host.client.hud.visible, "without the prologue when it is switched off")

	var guest := await _join("Guest")
	if guest.is_empty():
		_finish()
		return
	var id: String = guest.client.own_id
	await _until(func() -> bool: return guest.client.player_record().get("snow") == Drifts.SLEEP, "the new guest sleeps")
	_check(guest.client.prologue_view.question.visible and not guest.client.hud.visible and guest.client._modal_open(), "and is asked about the training")
	await _until(func() -> bool: return host.client.frame.players.get(id, {}).get("snow") == Drifts.SLEEP, "the host sees the sleeper")
	await _until(func() -> bool: return _clip(host, id) == SnowMotion.SLEEP, "lying on the ground")
	_check(not host.client.prologue_view.active and not host.client.frame.drops.has(Prologue.DROP_ID), "nothing changes for the host")

	guest.session.close()
	guest.window.queue_free()
	await _until(func() -> bool: return not host.client.frame.players.has(id), "the guest leaves without an answer")
	guest = await _join("Again")
	await _until(func() -> bool: return guest.client.prologue_view.active and guest.client.prologue_view.question.visible, "and is asked again after the return")
	_check(guest.client.own_id == id and guest.client.player_record().snow == Drifts.SLEEP, "as the same sleeping hero")
	guest.client.settings_view.hide()
	guest.client.prologue_view.accept_button.pressed.emit()
	guest.client.change_language("en")
	await _until(func() -> bool: return _clip(host, id) == SnowMotion.WAKE, "the host sees the guest get up")
	await _until(func() -> bool: return not guest.client.prologue_view.active, "the guest stands")
	_check(guest.client.hud.visible and guest.client.tutorial.step == "shorts" and "shorts" in guest.client.tutorial._title(), "and the training begins, in the new language: " + guest.client.tutorial._title())
	await _until(func() -> bool: return guest.client.tutorial.visible, "the card is on the screen")
	_check(guest.client.panel.is_empty(), "no window covers the first task")

	var sim: RefCounted = host.session.simulation
	var hero: Dictionary = sim.data.players[id]
	hero.merge({"x": hero.shorts.x, "y": hero.shorts.y}, true)
	await _until(func() -> bool: return guest.client.view.get_nearby_drop_id() == Prologue.DROP_ID, "the shorts are at hand")
	guest.client.gather()
	await _until(func() -> bool: return host.client.frame.players[id].clothing == "shorts", "the host sees them on the guest")
	await _until(func() -> bool: return guest.client.tutorial.step == "camera", "the next task comes")
	guest.client._pause_action("tutorial")
	_check(guest.client.tutorial.step == "shorts", "the menu starts the training again")
	await _until(func() -> bool: return guest.client.tutorial.step == "camera", "which skips what is done")

	guest.session.close()
	guest.window.queue_free()
	await _until(func() -> bool: return not host.client.frame.players.has(id), "the guest leaves in the middle")
	guest = await _join("Third")
	await _until(func() -> bool: return not guest.client.frame.is_empty() and guest.client.tutorial.active, "the training goes on")
	_check(not guest.client.prologue_view.active and guest.client.tutorial.step == "camera", "from the same task and without the prologue")
	guest.client.tutorial.stop()
	_check(Tutorial.progress(id) == Tutorial.COMPLETE and not guest.client.tutorial.visible, "until the player ends it")
	_finish()

func _finish() -> void:
	print("PROLOGUE_GUEST_OK" if _passed else "PROLOGUE_GUEST_FAILED")
	quit(0 if _passed else 1)

func _clip(game: Dictionary, id: String) -> StringName:
	var actor: Dictionary = game.client.view._entities.get("players:" + id, {})
	return actor.animation.current_animation if not actor.is_empty() else &""

func _join(title: String) -> Dictionary:
	var game := _game(title, {"lang": "ru"})
	_check(game.session.connect_to("127.0.0.1", port, "Гость", GUEST_KEY) == OK, "%s joins" % title)
	if not await _until(func() -> bool: return game.session.lobby_state.get("started", false), "the room is open"):
		return {}
	game.session.enter_running_world()
	return game if await _until(func() -> bool: return not game.client.frame.is_empty(), "the guest is in the world") else {}

func _game(title: String, options: Dictionary) -> Dictionary:
	var window := SubViewport.new()
	window.name = title
	window.size = Vector2i(1280, 800)
	window.own_world_3d = true
	root.add_child(window)
	set_multiplayer(SceneMultiplayer.new(), window.get_path())
	var session := Network.new()
	session.name = "Session"
	window.add_child(session)
	var client: Node = load("res://Client.tscn").instantiate()
	client.bind(session, options)
	window.add_child(client)
	return {"window": window, "session": session, "client": client}

func _until(done: Callable, message: String) -> bool:
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < 20000:
		if done.call():
			return _check(true, message)
		await process_frame
	return _check(false, message)

func _check(condition: bool, message: String) -> bool:
	print("  ", "ok   " if condition else "FAIL ", message)
	_passed = _passed and condition
	return condition
