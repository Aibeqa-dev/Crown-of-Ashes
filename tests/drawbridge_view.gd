extends SceneTree
## Two whole games side by side over ENet: a gate at a moat, and the guest opens it, walks over the bridge and closes it from the far bank.
## godot --path . --fixed-fps 30 -s tests/drawbridge_view.gd -- --port=24771 [--out=/folder] [--only=13] [--size=1280x760] [--bare] [--stone] [--wide=2] [--side=0]   (needs a window)

const Network = preload("res://scripts/network_system.gd")
const Sim = preload("res://scripts/simulation.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Trenches = preload("res://scripts/trench_system.gd")
const World = preload("res://scripts/world_system.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const HOST_KEY := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const GUEST_KEY := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

var options := {}
var extent := Vector2i(1280, 760)
var host: Dictionary
var guest: Dictionary
var sim: Sim
var filmed := 0
var gate := ""
var middle: Vector2i
var out: Vector2i
var row: Vector2i
var wide := 2
var shot := false
var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	if options.has("size"):
		extent = Vector2i(int(options.size.get_slice("x", 0)), int(options.size.get_slice("x", 1)))
	if options.has("out"):
		DirAccess.make_dir_recursive_absolute(options.out)
	var port := int(options.get("port", "24771"))
	var path := "user://drawbridge-view-%d.json" % Time.get_ticks_usec()
	host = _game("Host")
	guest = _game("Guest")
	_check(host.session.host_named("Тихо", "127.0.0.1", port, "Алёна", HOST_KEY, {}, path).is_empty()
		and host.session.confirm_host_start(), "open the world")
	_check(guest.session.connect_to("127.0.0.1", port, "Ярослав", GUEST_KEY) == OK, "join it")
	await _until(func() -> bool: return guest.session.lobby_state.get("started", false), "the room is open")
	guest.session.enter_running_world()
	if not await _until(func() -> bool: return not guest.client.frame.is_empty() and not host.client.frame.is_empty(), "both play"):
		_finish()
		return
	sim = host.session.simulation
	sim.calendar_offset = 40.0 - sim.clock
	Worlds.clear_glade(sim, Vector2i(Sim.position(sim.data.players[host.client.own_id]).round()))
	if not _check(_build(), "find room for a moat and a fence"):
		_finish()
		return
	for game in [host, guest]:
		game.client.settings_view.hide()
		game.client.view.zoom_by(float(options.get("zoom", "1.2")))
		if not game.client.panel.is_empty():
			game.client.toggle_panel("")
		if options.has("bare"):
			game.client.hud.hide()
	_place(host, Vector2(middle - out * 2 + row * 2))
	_place(guest, Vector2(middle - out))
	await _until(func() -> bool: return guest.client.view.bridges.has(gate), "the guest works out the bridge")
	await _until(func() -> bool: return [host, guest].all(func(game: Dictionary) -> bool:
		var terrain: Node3D = game.client.view._terrain
		return terrain._stale.is_empty() and terrain._job_id < 0), "both games shape the banks")
	await _pass(30)
	var wet: Vector2i = middle + out
	_check(guest.client.world.is_swimmable(wet) and guest.client.view._ground(Vector2(wet)).y < 0.0, "the bridge is up")
	await _shoot("0-up")
	var id: String = guest.client.own_id
	guest.client._open_building_use(gate)
	await _pass(6)
	guest.client._building_action("gate_toggle")
	await _until(func() -> bool: return guest.client.world.is_bridged(wet) and host.client.world.is_bridged(wet), "the guest lowers it for both")
	await _pass(18)
	await _shoot("1-half")
	await _pass(50)
	if not guest.client.panel.is_empty():
		guest.client.toggle_panel("")
	await _shoot("2-down")
	var goal := Vector2(middle + out * (wide + 1))
	var lowest := INF
	var swam := false
	var apart := 0.0
	for step in 240:
		_walk(Vector2(out), step)
		await _pass(1)
		var shown: Node3D = guest.client.view._entities["players:" + id].node
		var place := Vector2(shown.position.x, shown.position.z)
		var along := (place - Vector2(middle)).dot(Vector2(out))
		swam = swam or guest.client.view._entities["players:" + id].get("swim_pose", false) or sim.afloat(Sim.position(sim.data.players[id]))
		apart = maxf(apart, place.distance_to(Sim.position(sim.data.players[id])))
		if along > 0.8 and along < wide + 0.5:
			lowest = minf(lowest, shown.position.y)
			if along > 1.2 and not shot:
				shot = true
				await _shoot("3-walk")
		if Sim.position(sim.data.players[id]).distance_to(goal) < 0.35:
			break
	guest.client.move_time = 0.0
	print("lowest step %.2f, farthest from the host's place %.2f" % [lowest, apart])
	_check(Sim.position(sim.data.players[id]).distance_to(goal) < 1.0, "the guest walks over: %s" % Sim.position(sim.data.players[id]))
	_check(not swam and lowest > World.WATER_SURFACE_Y + 0.05 and lowest < INF, "on the planks, not in the water")
	await _swim_below(goal)
	await _pass(20)
	guest.client._open_building_use(gate)
	await _pass(6)
	await _shoot("4-far-bank")
	guest.client._building_action("gate_toggle")
	await _until(func() -> bool: return not guest.client.world.is_bridged(wet) and not host.client.world.is_bridged(wet), "and raises it from the far bank")
	await _pass(60)
	await _shoot("5-up-again")
	_finish()

## The guest is in the moat below the bridge, then back on the bank.
func _swim_below(bank: Vector2) -> void:
	var player: Dictionary = sim.data.players[guest.client.own_id]
	_place(guest, Vector2(middle + out))
	player.below_deck = true
	for game in [host, guest]:
		var entity: Dictionary = game.client.view._entities["buildings:" + gate]
		await _until(func() -> bool: return entity.visual._deck_fades.any(func(fade: RefCounted) -> bool: return not fade.is_solid()), "the planks over the swimmer are see-through")
	await _pass(20)
	await _shoot("6-below")
	player.erase("below_deck")
	_place(guest, bank)
	for game in [host, guest]:
		var entity: Dictionary = game.client.view._entities["buildings:" + gate]
		await _until(func() -> bool: return entity.visual._deck_fades.all(func(fade: RefCounted) -> bool: return fade.is_solid()), "and solid again")

## Sends the guest's steps in place of the keyboard.
func _walk(direction: Vector2, step: int) -> void:
	guest.client.move_time = -1.0
	if step % 2 == 0:
		guest.client.prediction.sent(guest.client.session.send_move(direction, false, false, false), direction, false, false, false)

## A straight fence with a gate, and a moat in front of it.
func _build() -> bool:
	wide = int(options.get("wide", "2"))
	var start := Vector2i(Sim.position(sim.data.players[host.client.own_id]).round())
	var sides: Array[Vector2i] = [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP]
	if options.has("side"):
		sides = [sides[int(options.side)]]
	for reach in range(0, 16):
		for turn in 24:
			for side in sides:
				var at := start + Vector2i((Vector2.from_angle(TAU * turn / 24.0) * reach).round())
				var line := Vector2i(absi(side.y), absi(side.x))
				var free := true
				for lane in range(-6, 7):
					for step in range(-3, wide + 4):
						free = free and _is_free(at + line * lane + side * step)
				if not free:
					continue
				middle = at
				out = side
				row = line
				var owner: String = sim.settlement_owner(host.client.own_id)
				for lane in range(-5, 6):
					var id: String = sim.place_building(owner, "stone_fence" if options.has("stone") else "wood_fence", at + line * lane, {})
					sim.data.buildings[id].progress = 100.0
					if lane == 0:
						gate = id
				sim._widen_gate(gate, "x" if side.x == 0 else "z")
				for lane in range(-6, 7):
					for step in range(1, wide + 1):
						var cell := at + line * lane + side * step
						sim.data.excavations[Sim.cell_key(cell)] = {"x": cell.x, "y": cell.y, "water": true}
				sim.world.set_trenches(Trenches.saved(sim.data))
				sim.land_changed()
				return true
	return false

func _is_free(cell: Vector2i) -> bool:
	return sim.can_build_at(cell, false) and not sim.is_obstacle(cell)

func _finish() -> void:
	print("DRAWBRIDGE_VIEW_OK" if _passed else "DRAWBRIDGE_VIEW_FAILED")
	quit(0 if _passed else 1)

func _game(title: String) -> Dictionary:
	var window := SubViewport.new()
	window.name = title
	window.size = extent
	window.own_world_3d = true
	# Drawing two worlds is slow without a video card, so they are drawn only for the pictures.
	window.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(window)
	set_multiplayer(SceneMultiplayer.new(), window.get_path())
	var session := Network.new()
	session.name = "Session"
	window.add_child(session)
	var client: Node = load("res://Client.tscn").instantiate()
	client.bind(session, {"lang": "ru", "skip-prologue": true})
	window.add_child(client)
	return {"window": window, "session": session, "client": client}

func _place(game: Dictionary, place: Vector2) -> void:
	sim.data.players[game.client.own_id].merge({"x": place.x, "y": place.y}, true)

func _pass(frames: int) -> void:
	for index in frames:
		await process_frame
		if options.has("film") and index % 2 == 0:
			await _draw(1)
			_both().save_jpg(options.out.path_join("film-%04d.jpg" % filmed), 0.9)
			filmed += 1

func _until(done: Callable, message: String) -> bool:
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < 30000:
		if done.call():
			return _check(true, message)
		await _pass(1)
	return _check(false, message)

func _draw(frames: int) -> void:
	for _index in frames:
		for game in [host, guest]:
			game.window.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw

func _both() -> Image:
	var picture := Image.create_empty(extent.x * 2 + 6, extent.y, false, Image.FORMAT_RGB8)
	for index in 2:
		var part: Image = [host, guest][index].window.get_texture().get_image()
		part.convert(Image.FORMAT_RGB8)
		picture.blit_rect(part, Rect2i(Vector2i.ZERO, extent), Vector2i(index * (extent.x + 6), 0))
	return picture

func _shoot(id: String) -> void:
	if options.has("out") and (not options.has("only") or id.left(1) in options.only):
		await _draw(2)
		_both().save_jpg(options.out.path_join(id + ".jpg"), 0.92)
	print("  %s, %.0f s" % [id, Time.get_ticks_msec() * 0.001])

func _check(condition: bool, message: String) -> bool:
	print("  ", "ok   " if condition else "FAIL ", message)
	_passed = _passed and condition
	return condition
