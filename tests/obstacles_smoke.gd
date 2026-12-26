extends SceneTree
## Heroes walk around trees, rocks and fences, both on the host and in the guest's own prediction.

const Sim = preload("res://scripts/simulation.gd")
const Obstacles = preload("res://scripts/obstacles.gd")
const Prediction = preload("res://scripts/player_prediction.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Placement = preload("res://scripts/building_placement.gd")
const STEP := 1.0 / 60.0

var sim: Sim
var id := ""
var player: Dictionary
var serial := 0
var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	sim = Sim.new()
	_check(sim.open(1848, "user://obstacles-smoke-%d.json" % Time.get_ticks_usec()).is_empty(), "A fresh world opens")
	id = sim.login(1, "obstacles-check", "Путник")
	player = sim.data.players[id]
	sim.data.bandits.clear()
	for camp: Dictionary in sim.data.rescue_camps.values():
		camp.guards.clear()
	for kind: String in Obstacles.RESOURCES:
		var cell := _find(kind)
		if _check(cell != Vector2i.MAX, "Find open ground around: " + kind):
			_check_resource(cell, kind)
	_check_fence()
	_check_gate()
	_check_things()
	if _passed:
		print("OBSTACLES_OK trees, rocks, ore, dash, felled tree, rising and finished fence, gate, fires, torch, sign, places, cages, same way for the guest")
	quit(0 if _passed else 1)

func _find(kind: String) -> Vector2i:
	var bounds: Rect2i = sim.world.map_bounds().grow(-10)
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			if sim.world.resource_at(cell) == kind and _open(cell, 2, false):
				_clear_around(cell)
				return cell
	return Vector2i.MAX

## Trees and ore grow in groups, so the neighbors are taken away first.
func _clear_around(center: Vector2i) -> void:
	for y in range(-4, 5):
		for x in range(-4, 5):
			var cell := center + Vector2i(x, y)
			var kind: String = sim.world.resource_at(cell)
			if cell != center and Obstacles.RESOURCES.has(kind):
				sim.take_resource(cell, kind, 99)

func _open(center: Vector2i, reach: int, bare := true) -> bool:
	for y in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			var cell := center + Vector2i(x, y)
			if not sim.can_move(Vector2(cell)) or bare and Obstacles.RESOURCES.has(sim.world.resource_at(cell)):
				return false
	return true

## Walks in a straight line and returns how near the hero came to the target and where the walk ended.
func _walk(start: Vector2, direction: Vector2, target: Vector2, seconds: float, dash := false) -> Dictionary:
	# Calm air, so that nobody walks slower against a storm.
	sim.calendar_offset = 20.0 - sim.clock
	player.x = start.x
	player.y = start.y
	player.stamina = 100.0
	sim.intents[id].erase("dash")
	sim.intents[id].erase("snow")
	if dash:
		sim.intents[id].dash = {"direction": direction, "until": sim.clock + 0.28}
	var guest := Prediction.new()
	guest.setup(sim.world)
	var nearest := INF
	var apart := 0.0
	for tick in roundi(seconds / STEP):
		serial += 1
		sim.input_for(1, direction, true, false, serial)
		player.stamina = 100.0
		if tick == 0:
			sim.refresh_spatial()
			var frame: Dictionary = sim.snapshot(id).duplicate(true)
			guest.observe(frame, frame.players[id])
		guest.sent(serial, direction, true, false)
		# Without new snapshots a guest stops after a while, so the walk is heard again.
		guest._heard_at = guest._clock
		sim.advance(STEP)
		guest.advance(STEP)
		var at := Sim.position(player)
		nearest = minf(nearest, at.distance_to(target))
		apart = maxf(apart, at.distance_to(guest.position))
	return {"nearest": nearest, "end": Sim.position(player), "apart": apart}

func _check_resource(cell: Vector2i, kind: String) -> void:
	var center := Vector2(cell)
	_check_round(center, Obstacles.RESOURCES[kind], kind)
	player.x = center.x - 1.0
	player.y = center.y
	_check(sim.can_reach_resource(player, cell), "The resource stays within reach: " + kind)
	sim.take_resource(cell, kind, 99)
	var free := _walk(center + Vector2.LEFT * 1.4, Vector2.RIGHT, center, 0.8)
	_check(free.nearest < 0.1 and free.apart < 0.02, "The way is free after the harvest: " + kind)

func _check_round(center: Vector2, radius: float, kind: String) -> void:
	for turn in 16:
		var direction := Vector2.from_angle(TAU * turn / 16.0)
		for side: float in [0.0, 0.2, -0.35]:
			var way := _walk(center - direction * 1.4 + direction.orthogonal() * side, direction, center, 0.8)
			_check(way.nearest > radius - 0.02, "Nobody walks through %s: %.2f" % [kind, way.nearest])
			_check(way.apart < 0.02, "The guest goes the same way around %s: %.3f" % [kind, way.apart])
			if side != 0.0:
				_check((way.end - center).dot(direction) > 0.5, "The hero slides past %s: %s" % [kind, way.end - center])
		var leap := _walk(center - direction * 1.4, direction, center, 0.25, true)
		_check(leap.nearest > radius - 0.02 and (leap.end - center).dot(direction) < 0.0, "A dash does not pass %s: %.2f" % [kind, leap.nearest])

var middle := Vector2i.MAX
var gate := ""

func _check_fence() -> void:
	var center := Vector2i(int(player.spawn_x), int(player.spawn_y))
	var line: Array[String] = []
	for radius in range(4, 30):
		for turn in 24:
			var cell := center + Vector2i((Vector2.from_angle(TAU * turn / 24.0) * radius).round())
			if middle == Vector2i.MAX and _open(cell, 4) \
					and range(-3, 4).all(func(x: int) -> bool: return sim.can_build_at(cell + Vector2i(x, 0))):
				middle = cell
	if not _check(middle != Vector2i.MAX, "Find ground for a fence"):
		return
	for x in range(-3, 4):
		line.append(sim.place_building(sim.settlement_owner(id), "wood_fence", middle + Vector2i(x, 0), {}))
	for progress: float in [0.0, 1.0, 99.0, 100.0]:
		for part in line:
			sim.data.buildings[part].progress = progress
		for heading: float in [1.0, -1.0]:
			for lean: float in [0.0, 0.5, -1.0]:
				var way := _walk(Vector2(middle) - Vector2(0.0, 1.6 * heading), Vector2(lean, heading).normalized(), Vector2(middle), 0.7)
				var crossed: bool = (way.end.y - middle.y) * heading > 0.0
				_check(crossed == (progress == 0.0), "Fence at %d %%: crossed %s" % [progress, crossed])
				_check(way.apart < 0.02, "The guest meets the same fence: %.3f" % way.apart)
	for part in line:
		sim.data.buildings[part].progress = 50.0
	_check(_walk(Vector2(middle), Vector2.DOWN, Vector2(middle), 0.5).end.y > middle.y + 0.6, "Whoever stands in a rising fence can leave")

	gate = line[3]
	for part in line:
		sim.data.buildings[part].progress = 100.0

func _check_gate() -> void:
	if gate.is_empty():
		return
	player.x = middle.x
	player.y = middle.y + 1.0
	var owner: String = sim.settlement_owner(id)
	for item: String in Placement.GATE_COSTS.wood_fence:
		Pack.add(player.bag, item, Placement.GATE_COSTS.wood_fence[item])
	var made := sim.convert_gate(owner, player, gate)
	_check(made == "gate_converted", "Make a gate: " + made)
	for open: bool in [false, true, false]:
		player.x = middle.x
		player.y = middle.y + 1.0
		sim.set_gate(owner, player, gate, open)
		for heading: float in [1.0, -1.0]:
			var way := _walk(Vector2(middle) - Vector2(0.0, 1.6 * heading), Vector2(0.0, heading), Vector2(middle), 0.7)
			_check(((way.end.y - middle.y) * heading > 0.0) == open and way.apart < 0.02, "An open gate lets through, a closed one does not: %s" % open)
			var beside := _walk(Vector2(middle) + Vector2(3.0, -1.6 * heading), Vector2(0.0, heading), Vector2(middle), 0.7)
			_check((beside.end.y - middle.y) * heading < 0.0, "The fence beside the gate stays closed")

func _check_things() -> void:
	var rest := _walk(Vector2(middle) + Vector2(0.0, 3.0), Vector2.ZERO, Vector2(middle), 0.2)
	var before: float = sim.clock
	sim.advance(STEP)
	_check(sim.clock > before and float(player.stamina) == 100.0 and rest.end == Vector2(middle) + Vector2(0.0, 3.0), "A hero may stand still")
	var spot := middle + Vector2i(0, 3)
	for kind: String in Obstacles.BUILDINGS:
		var thing: String = sim.place_building(sim.settlement_owner(id), kind, spot, {})
		sim.data.buildings[thing].progress = 100.0
		_check_round(Vector2(spot), Obstacles.BUILDINGS[kind], kind)
		player.x = spot.x - 0.9
		player.y = spot.y
		_check(sim.near_entrance(player, sim.data.buildings[thing]), "The hero can still use " + kind)
		sim._destroy_building(thing, sim.data.buildings[thing])
	sim.data.expedition_sites = {"check": {"kind": "ruins", "x": spot.x, "y": spot.y, "opened": false}}
	_check_round(Vector2(spot), Obstacles.SITE, "ruins")
	_check(sim.data.expedition_sites.check.opened, "The ruins open for a hero who comes near")
	sim.data.expedition_sites.clear()
	var camp: String = sim.data.rescue_camps.keys()[0] if not sim.data.rescue_camps.is_empty() else ""
	if _check(not camp.is_empty(), "Find a camp"):
		var record: Dictionary = sim.data.rescue_camps[camp]
		var fire: Vector2 = sim.rescue.overview(Sim.position(record))[camp].fire_position
		var captive: Dictionary = sim.data.captives[record.captives[0]]
		for target: Vector3 in [Vector3(fire.x, fire.y, Obstacles.CAMP_FIRE), Vector3(captive.x, captive.y, Obstacles.CAGE)]:
			var center := Vector2(target.x, target.y)
			for turn in 16:
				var direction := Vector2.from_angle(TAU * turn / 16.0)
				if sim.can_move(center - direction * 1.4) and sim.can_move(center - direction * 0.9):
					var way := _walk(center - direction * 1.4, direction, center, 0.5)
					_check(way.nearest > target.z - 0.02 and way.apart < 0.02, "Camp things are solid: %.2f, %.3f" % [way.nearest, way.apart])

func _check(ok: bool, label: String) -> bool:
	if not ok:
		printerr("OBSTACLES_FAILED " if _passed else "  also: ", label)
		_passed = false
	return ok
