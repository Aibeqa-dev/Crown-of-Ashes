extends SceneTree
## Two players in one storm over ENet: both see the same wind, lightning, burning and fallen trees.
## godot --headless --path . -s tests/storm_network_smoke.gd -- --port=24693

const Network = preload("res://scripts/network_system.gd")
const Wind = preload("res://scripts/wind.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Prediction = preload("res://scripts/player_prediction.gd")
const HOST_KEY := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const GUEST_KEY := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

var host_id := ""
var guest_id := ""
var host_frame := {}
var guest_frame := {}
var guest_strikes := {}
var host_strikes := {}
var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var port := 24693
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--port="):
			port = argument.get_slice("=", 1).to_int()
	var host := _session("Host")
	var guest := _session("Guest")
	host.welcomed.connect(func(id: String, _seed: int) -> void: host_id = id)
	guest.welcomed.connect(func(id: String, _seed: int) -> void: guest_id = id)
	host.snapshot_received.connect(func(frame: Dictionary) -> void:
		host_frame = frame
		for strike: Dictionary in frame.get("strikes", []):
			host_strikes[strike.id] = strike.position)
	guest.snapshot_received.connect(func(frame: Dictionary) -> void:
		guest_frame = frame
		for strike: Dictionary in frame.get("strikes", []):
			guest_strikes[strike.id] = strike.position)
	_check(host.host_named("Гроза", "127.0.0.1", port, "Алёна", HOST_KEY, {}, "user://storm-net-%d.json" % Time.get_ticks_usec()).is_empty(), "A host")
	_check(guest.connect_to("127.0.0.1", port, "Ярослав", GUEST_KEY) == OK, "A guest")
	await _wait_for(func() -> bool: return not guest.lobby_state.is_empty(), "The guest waits in the room")
	host.confirm_host_start()
	if not await _wait_for(func() -> bool: return not guest_frame.is_empty() and not host_frame.is_empty(), "Both are in the world"):
		_finish()
		return
	var sim: RefCounted = host.simulation
	var second := Calendar.weather_shift(0, sim.weather_seed()) + Calendar.STORM.x + 8.0
	sim.calendar_offset = second - sim.clock
	await _wait_for(func() -> bool: return absf(float(guest_frame.calendar_time) - sim.calendar_time()) < 1.0, "The guest hears of the storm")
	var seen := Wind.at(float(guest_frame.calendar_time), sim.weather_seed())
	_check(seen.distance_to(Wind.at(sim.calendar_time(), sim.weather_seed())) < 0.15 and seen.length() > 0.5, "The same strong wind on both sides")
	var trees: Array[Vector2i] = []
	for _index in 3:
		var place := Vector2i(sim.position(sim.data.players[guest_id]).round())
		for reach in [6, 14, 24]:
			var tree: Vector2i = sim.storms._nearest_tree(sim, place, reach)
			if tree != Vector2i.MAX and tree not in trees:
				trees.append(tree)
				sim.storms.ignite(sim, tree) if trees.size() == 1 else sim.storms.topple_tree(sim, tree, 1.0)
				break
	sim.storms.strike(sim, Vector2(trees[0]))
	await _wait_for(func() -> bool: return not guest_strikes.is_empty() and guest_strikes == host_strikes, "Both see the lightning")
	await _wait_for(func() -> bool:
		return _deposit(guest_frame, trees[0]).has("burning") and _deposit(host_frame, trees[0]).has("burning"), "Both see the fire")
	await _wait_for(func() -> bool:
		return _deposit(guest_frame, trees[1]).get("fall") == 1.0 and _deposit(host_frame, trees[1]).get("fall") == 1.0, "Both see the fallen tree")
	# A trunk comes down on the guest, who sees himself hurt and thrown aside.
	var victim: Dictionary = sim.data.players[guest_id]
	var last := Vector2(trees[2])
	sim.data.deposits.erase(sim.cell_key(trees[2]))
	victim.merge({"x": last.x + cos(0.4) * 1.5, "y": last.y + sin(0.4) * 1.5, "health": 100.0}, true)
	sim.intents[guest_id].grace_until = 0.0
	var stood: Vector2 = sim.position(victim)
	sim.storms.topple_tree(sim, trees[2], 0.4)
	await _wait_for(func() -> bool:
		var own: Dictionary = guest_frame.players.get(guest_id, {})
		return not own.is_empty() and float(own.health) < 90.0 and int(own.combat_hits) > 0 \
			and Vector2(own.x, own.y).distance_to(stood) > 0.4, "The guest is hit and pushed away by a falling tree")
	# The guest walks into the wind. Its own guess has to follow the host as well as it does in calm air.
	var storm: Vector2 = await _walk(host, guest)
	sim.calendar_offset = 20.0 - sim.clock
	await _wait_for(func() -> bool: return absf(float(guest_frame.calendar_time) - sim.calendar_time()) < 1.0, "The guest hears that the storm is over")
	var calm: Vector2 = await _walk(host, guest)
	_check(storm.x > 0.5 and storm.x < calm.x * 0.85, "The host slows the guest: %.2f cells against %.2f in calm air" % [storm.x, calm.x])
	_check(storm.y < calm.y + 0.12, "The guest's own guess is off by %.2f, in calm air by %.2f" % [storm.y, calm.y])
	_finish()

## Returns how far the guest came and the largest correction of its own guess.
func _walk(host: Node, guest: Node) -> Vector2:
	var sim: RefCounted = host.simulation
	var guessed := Prediction.new()
	guessed.setup(sim.world)
	var worst := 0.0
	var started := Time.get_ticks_msec()
	var last := started
	var from: Vector2 = sim.position(sim.data.players[guest_id])
	var heard := {}
	var against := -Wind.at(Calendar.weather_shift(0, sim.weather_seed()) + Calendar.STORM.x + 10.0, sim.weather_seed()).normalized()
	from = _clear_way(sim, from, against)
	sim.data.players[guest_id].merge({"x": from.x, "y": from.y}, true)
	await create_timer(0.6).timeout
	started = Time.get_ticks_msec()
	last = started
	while Time.get_ticks_msec() - started < 2500:
		guessed.sent(guest.send_move(against, false, false), against, false, false)
		await create_timer(0.03).timeout
		var now := Time.get_ticks_msec()
		guessed.advance((now - last) * 0.001)
		last = now
		if guest_frame != heard and guest_frame.players.has(guest_id):
			var before := guessed.position
			var active := guessed.active
			heard = guest_frame
			guessed.observe(guest_frame, guest_frame.players[guest_id])
			if active and now - started > 500:
				worst = maxf(worst, before.distance_to(guessed.position))
	return Vector2(from.distance_to(sim.position(sim.data.players[guest_id])), worst)

## A place near the point from which nothing stands in the way for nine cells.
func _clear_way(sim: RefCounted, near: Vector2, way: Vector2) -> Vector2:
	for ring in range(0, 40):
		for turn in 24:
			var start := (near + Vector2.from_angle(TAU * turn / 24.0) * ring).round()
			var free := true
			for step in 19:
				for side: float in [-1.0, 0.0, 1.0]:
					var place := start + way * step * 0.5 + way.orthogonal() * side
					var cell := Vector2i(place.round())
					free = free and sim.can_move(place) and sim._obstacle_radius(cell) <= 0.0 and not sim.is_obstacle(cell)
			if free:
				return start
	_check(false, "A clear way for the walk")
	return near

func _finish() -> void:
	print("STORM_NETWORK_OK" if _passed else "STORM_NETWORK_FAILED")
	quit(0 if _passed else 1)

static func _deposit(frame: Dictionary, cell: Vector2i) -> Dictionary:
	return frame.get("deposits", {}).get("%d,%d" % [cell.x, cell.y], {})

func _session(title: String) -> Node:
	var branch := Node.new()
	branch.name = title
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var session := Network.new()
	session.name = "Session"
	branch.add_child(session)
	return session

func _wait_for(done: Callable, message: String) -> bool:
	for _index in 160:
		if done.call():
			return _check(true, message)
		await create_timer(0.05).timeout
	return _check(false, message)

func _check(condition: bool, message: String) -> bool:
	print("  ", "ok   " if condition else "FAIL ", message)
	_passed = _passed and condition
	return condition
