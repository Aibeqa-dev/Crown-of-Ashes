extends SceneTree
## A new player from the first second: the question, the hero who gets up, the shorts and the whole training.
## The player here is a robot that knows nothing. It walks to the mark, presses the framed button and the keys on the card.
## godot --path . --fixed-fps 30 -s tests/prologue_view.gd -- [--out=/folder] [--film] [--lang=en] [--decline] [--seed=1848] [--until=axe] [--only=03,08] [--effects=medium]   (needs a window)

const Network = preload("res://scripts/network_system.gd")
const Drifts = preload("res://scripts/snow_drifts.gd")
const Tutorial = preload("res://scripts/tutorial.gd")
const SnowMotion = preload("res://scripts/snow_motion_3d.gd")
const KEY := "cccccccccccccccccccccccccccccccccccccccccccccccc"
# Frames, at 30 per second, before a task that nobody can finish counts as a failure.
const PATIENCE := 1500

var options := {}
var session: Node
var client: Node
var sim: RefCounted
var held := {}
var filmed := 0
var frames := 0
var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	if options.has("out"):
		DirAccess.make_dir_recursive_absolute(options.out)
	# Drawing the world is slow without a video card, so it is drawn only for the pictures.
	root.disable_3d = true
	session = Network.new()
	session.name = "Session"
	root.add_child(session)
	client = load("res://Client.tscn").instantiate()
	client.bind(session, {"lang": options.get("lang", "ru")})
	root.add_child(client)
	if options.has("effects"):
		client.settings.values.effects = options.effects
		client._sync_preferences()
	_check(session.host_solo(_say("Алёна", "Alena") if options.has("woman") else _say("Ярослав", "Yaroslav"), KEY, {"gender": int(options.has("woman"))},
		"user://prologue-%d.json" % Time.get_ticks_usec(), int(options.get("seed", "1848"))).is_empty(), "open the world")
	client.joining = true
	await _until(func() -> bool: return is_instance_valid(client.view), "the world is built")
	_check(client.prologue_view.visible and client.prologue_view._eyes.visible, "the world does not flash up before the question")
	await _until(func() -> bool: return not client.frame.is_empty(), "the hero is in the world")
	sim = session.simulation
	var id: String = client.own_id
	await _pass(12)
	_check(client.prologue_view.question.visible, "the game asks about the training")
	_check(client.player_record().get("snow") == Drifts.SLEEP and client.player_record().get("bare", false), "meanwhile the hero sleeps in underwear")
	_check(not client.hud.visible and client.panel.is_empty() and not client.tutorial.visible, "nothing else is on the screen")
	await _shoot("01-vopros")
	await _pass(45)
	(client.prologue_view.decline_button if options.has("decline") else client.prologue_view.accept_button).pressed.emit()
	await _pass(44)
	await _shoot("02-glaza")
	await _pass(12)
	var hero: Dictionary = client.view._entities["players:" + id]
	_check(hero.animation.current_animation == SnowMotion.SLEEP, "the hero lies: %s" % hero.animation.current_animation)
	var lying := Vector2(sim.data.players[id].x, sim.data.players[id].y)
	await _until(func() -> bool: return client.player_record().get("snow") == Drifts.WAKE, "wakes up")
	for shot in 5:
		await _pass(20)
		await _shoot("03-vstaet-%d" % shot)
	_check(hero.animation.current_animation == SnowMotion.WAKE, "and gets up: %s" % hero.animation.current_animation)
	await _until(func() -> bool: return not client.prologue_view.active, "the hero stands")
	_check(client.hud.visible and lying == Vector2(sim.data.players[id].x, sim.data.players[id].y), "in the same place, with the usual screen")
	_check(client.tutorial.active and client.tutorial.step == "shorts" and client.tutorial.brief == options.has("decline"), "the first task is the shorts")
	await _pass(30)
	await _shoot("04-shorty")
	var steps: Array = ["shorts"] if options.has("decline") else Tutorial.STEPS
	for step: String in steps:
		if not client.tutorial.active or step == options.get("until", ""):
			break
		if client.tutorial.step != step:
			continue
		await _play(step)
	if options.has("decline"):
		_check(not client.tutorial.active and Tutorial.progress(id) == Tutorial.DECLINED, "no training follows")
	elif not options.has("until"):
		_check(not client.tutorial.active and Tutorial.progress(id) == Tutorial.COMPLETE, "the training is over")
	_check(client.player_record().get("clothing") == "shorts", "the shorts are on")
	await _pass(30)
	await _shoot("99-konec")
	_release()
	print("PROLOGUE_VIEW_OK" if _passed else "PROLOGUE_VIEW_FAILED")
	quit(0 if _passed else 1)

# Does what the card says until the task changes.
func _play(step: String) -> void:
	var tutorial: Control = client.tutorial
	var shown := {}
	var waited := 0
	var number := "%02d-%s" % [5 + Tutorial.STEPS.find(step), step]
	while tutorial.active and tutorial.step == step and waited < PATIENCE:
		waited += 1
		if waited == 24 or (not shown.has(client.panel) and waited > 24):
			await _pass(8)
			shown[client.panel] = true
			await _shoot(number + ("-" + client.panel if not client.panel.is_empty() else ""))
		if waited <= 24 or tutorial._cheer > 0.0:
			_release()
			await _pass(1)
			continue
		await _obey(step, waited)
	_release()
	_check(waited < PATIENCE, "%s, %d s" % [step, waited / 30])

func _obey(step: String, waited: int) -> void:
	var tutorial: Control = client.tutorial
	var control: Control = tutorial._control()
	var target: Dictionary = tutorial._target()
	if control != null and control.is_visible_in_tree():
		_release()
		if step == "hold_axe" or step in ["chop", "mine"]:
			await _tap(client.settings.key("hotbar_%d" % (tutorial._slot_of(["axe"] if step != "mine" else ["pickaxe"]) + 1)))
		else:
			await _click(control.get_global_rect().get_center())
		await _pass(20)
	elif not target.is_empty() and client.panel.is_empty():
		_check(target.place.distance_to(client.player_position()) < 60.0, "near enough") if waited == 25 else null
		if target.place.distance_to(client.player_position()) > 1.95:
			_walk(_way_to(target.place) - client.player_position())
			await _pass(3)
		else:
			_release()
			await _tap(client.settings.key("interact"))
			await _pass(14)
	else:
		_release()
		if step in Tutorial.OUTDOORS and not client.panel.is_empty():
			await _tap(client.settings.key(client.panel))
			await _pass(10)
			return
		match step:
			"camera":
				client.view.zoom_by(1.012)
				client.view.turn_by(0.012)
				await _pass(1)
			"fight":
				var middle := Vector2(root.get_visible_rect().size) * 0.5
				await _click(middle + Vector2(120, 0))
				await _pass(24)
				await _mouse(MOUSE_BUTTON_RIGHT, true, middle)
				await _pass(24)
				await _mouse(MOUSE_BUTTON_RIGHT, false, middle)
			"axe", "saw", "pickaxe", "hold_axe": await _tap(client.settings.key("inventory"))
			"map", "build":
				await _tap(client.settings.key(step))
				await _pass(30)
			"advice":
				await _pass(60)
				await _click(tutorial._next.get_global_rect().get_center())
		await _pass(10)

# The next cell on the way around trees and rocks to a place from which the hand reaches the target.
func _way_to(target: Vector2) -> Vector2:
	var here: Vector2 = client.player_position()
	var from := Vector2i(here.round())
	var best: Array[Vector2i] = []
	for y in range(-2, 3):
		for x in range(-2, 3):
			var goal := Vector2i(target.round()) + Vector2i(x, y)
			if Vector2(goal).distance_to(target) > 1.85 or not sim.can_move(Vector2(goal)) or sim.is_obstacle(goal):
				continue
			var way: Array[Vector2i] = sim.find_way(from, goal, {}, 1500)
			if not way.is_empty() and (best.is_empty() or way.size() < best.size()):
				best = way
	if best.is_empty():
		return target
	return Vector2(best[1] if best[0] == from and best.size() > 1 else best[0])

func _walk(way: Vector2) -> void:
	var up: Vector2 = client.view.heading()
	var right: Vector2 = client.view.screen_direction_to_map(Vector2.RIGHT)
	way = way.normalized()
	for pair: Array in [["move_up", way.dot(up)], ["move_down", -way.dot(up)], ["move_right", way.dot(right)], ["move_left", -way.dot(right)]]:
		_hold(client.settings.key(pair[0]), pair[1] > 0.38)

func _hold(code: int, down: bool) -> void:
	if held.get(code, false) == down:
		return
	held[code] = down
	var event := InputEventKey.new()
	event.physical_keycode = code as Key
	event.keycode = code as Key
	event.pressed = down
	Input.parse_input_event(event)

func _release() -> void:
	for code: int in held:
		_hold(code, false)

func _tap(code: int) -> void:
	_hold(code, true)
	await _pass(2)
	_hold(code, false)

func _click(at: Vector2) -> void:
	await _mouse(MOUSE_BUTTON_LEFT, true, at)
	await _pass(1)
	await _mouse(MOUSE_BUTTON_LEFT, false, at)

func _mouse(button: MouseButton, down: bool, at: Vector2) -> void:
	# Events come in the pixels of the window.
	var place := root.get_final_transform() * at
	var move := InputEventMouseMotion.new()
	move.position = place
	move.global_position = place
	Input.parse_input_event(move)
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	event.position = place
	event.global_position = place
	event.button_mask = 1 << (button - 1) if down else 0
	Input.parse_input_event(event)
	await _pass(1)

func _pass(count: int) -> void:
	for index in count:
		await process_frame
		frames += 1
		# The host counts messages by a real clock, and without a picture the game here runs many times faster.
		session.budgets.clear()
		if options.has("film") and frames % 2 == 0:
			root.disable_3d = false
			RenderingServer.force_draw(false)
			root.disable_3d = true
			root.get_texture().get_image().save_jpg(options.out.path_join("film-%05d.jpg" % filmed), 0.9)
			filmed += 1

func _until(done: Callable, message: String) -> bool:
	for index in 900:
		if done.call():
			return _check(true, message)
		await _pass(1)
	return _check(false, message)

func _shoot(id: String) -> void:
	if options.has("out") and not options.has("film") and (not options.has("only") or id.left(2) in options.only.split(",")):
		root.disable_3d = false
		for index in 2:
			RenderingServer.force_draw(false, 1.0 / 30.0)
		root.disable_3d = true
		root.get_texture().get_image().save_jpg(options.out.path_join(id + ".jpg"), 0.9)
	print("  %s, %.0f s" % [id, Time.get_ticks_msec() * 0.001])

func _say(russian: String, english: String) -> String:
	return english if options.get("lang", "ru") == "en" else russian

func _check(condition: bool, message: String) -> bool:
	print("  ", "ok   " if condition else "FAIL ", message)
	_passed = _passed and condition
	return condition
