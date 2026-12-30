extends RefCounted
## Moves a guest's own hero at once instead of waiting for the host's answer.
## The host still decides where the hero is. Every snapshot says which input the host has applied and for how long,
## so the guest starts from the host's position and repeats only the steps that the host has not seen yet.

const Placement = preload("res://scripts/building_placement.gd")
const RiverIce = preload("res://scripts/river_ice.gd")
const Obstacles = preload("res://scripts/obstacles.gd")
const Yards = preload("res://scripts/yards.gd")
const Wind = preload("res://scripts/wind.gd")

const KEEP_SECONDS := 2.0
# Buildings farther away than this cannot be reached before the next snapshots.
const NEAR := 14.0
# Without news from the host the hero stops, so that it does not have to come back a long way.
const BLIND_SECONDS := 0.8

var position := Vector2.ZERO
var active := false
## Under the deck of a bridge, see Simulation._pass_under.
var below := false

var _world: RefCounted
var _ice := RiverIce.new()
var _clock := 0.0
var _heard_at := 0.0
var _input := {"serial": 0, "direction": Vector2.ZERO, "sprint": false, "block": false, "crouch": false}
var _sent := {}
var _steps: Array[Dictionary] = []
var _pace := {}
# The time of the world for the step that comes next, which the wind depends on.
var _calendar := 0.0
# The buildings in the cells near the hero.
var _built := {}
var _yards: Dictionary[Vector2i, float] = {}
var _deposits := {}
var _others: Array[Vector3] = []

func setup(world: RefCounted) -> void:
	_world = world
	_ice.setup(world)
	active = false
	_sent.clear()
	_steps.clear()

func sent(serial: int, direction: Vector2, sprint: bool, block: bool, crouch := false) -> void:
	_input = {"serial": serial, "direction": direction.limit_length(), "sprint": sprint, "block": block, "crouch": crouch}
	_sent[serial] = _clock

func observe(frame: Dictionary, player: Dictionary) -> void:
	var applied: Dictionary = frame.get("input", {})
	if applied.is_empty():
		return
	var origin := Placement.point(player)
	_pace = applied.pace
	_calendar = float(frame.get("calendar_time", 0.0))
	_ice.adopt(float(frame.get("calendar_time", 0.0)), frame.get("ice", {}))
	_built = _nearby_buildings(frame.buildings, origin)
	_yards = Yards.solid_of(_built.values())
	_deposits = frame.get("deposits", {})
	_others = Obstacles.loose(origin, frame.get("sites", {}), frame.get("camps", {}), frame.get("captives", {}))
	position = origin
	below = player.get("below_deck", false)
	_heard_at = _clock
	active = true
	var serial := int(applied.serial)
	if not _sent.has(serial):
		_steps.clear()
		return
	var seen: float = _sent[serial] + float(applied.age)
	for old: int in _sent.keys():
		if old < serial:
			_sent.erase(old)
	while not _steps.is_empty() and (_steps[0].at <= seen or _steps[0].at < _clock - KEEP_SECONDS):
		_steps.pop_front()
	for step in _steps:
		_walk(step.input, step.delta)

func advance(delta: float) -> void:
	_clock += delta
	if not active or _clock - _heard_at > BLIND_SECONDS:
		return
	_steps.append({"at": _clock, "delta": delta, "input": _input})
	if _steps.size() > 240:
		_steps.pop_front()
	_walk(_input, delta)

# Mirrors the walking part of Simulation.advance.
func _walk(input: Dictionary, delta: float) -> void:
	_calendar += delta
	var direction: Vector2 = input.direction
	if direction == Vector2.ZERO:
		return
	var gait := "walk"
	if _ice.is_open_water_at(Vector2i(position.round()), below):
		gait = "swim"
	elif input.block:
		gait = "block"
	elif input.sprint and not input.crouch:
		gait = "run"
	var pace := float(_pace[gait])
	if input.crouch and gait != "swim":
		pace = minf(pace, float(_pace.crouch))
	if _ice.is_open_puddle_at(Vector2i(position.round()), below):
		pace = minf(pace, float(_pace.puddle))
	var travel: Vector2 = direction * pace * delta
	if gait != "swim":
		travel *= Wind.pace(direction, Wind.at(_calendar, int(_world.get("_world_seed"))))
	var count := maxi(1, ceili(maxf(absf(travel.x), absf(travel.y)) / Obstacles.STEP))
	var step := travel / float(count)
	for _index in count:
		var before := position
		if _free(position, position + Vector2(step.x, 0.0)):
			position.x += step.x
		if _free(position, position + Vector2(0.0, step.y)):
			position.y += step.y
		if position != before:
			var aside := Obstacles.around(before, position, _obstacle_radius, _others)
			position = aside if aside == position or _free(before, aside) else before
			below = _world.is_below_deck(Vector2i(before.round()), Vector2i(position.round()), below)

func _obstacle_radius(cell: Vector2i) -> float:
	if _built.has(cell):
		return Obstacles.building_radius(_built[cell])
	if _yards.has(cell):
		return _yards[cell]
	var radius: float = Obstacles.RESOURCES.get(_world.resource_at(cell), 0.0)
	return radius if radius > 0.0 and int(_deposits.get("%d,%d" % [cell.x, cell.y], {}).get("left", 1)) > 0 else 0.0

func _free(from: Vector2, to: Vector2) -> bool:
	var cell := Vector2i(to.round())
	if _built.has(cell):
		var building: Dictionary = _built[cell]
		if Placement.inside_gate_pier(building, to) or (cell != Vector2i(from.round()) and Obstacles.is_wall(building)):
			return false
	return _world.is_walkable(cell) or _world.is_swimmable(cell)

static func _nearby_buildings(buildings: Dictionary, origin: Vector2) -> Dictionary:
	var built := {}
	for building: Dictionary in buildings.values():
		if Placement.point(building).distance_squared_to(origin) > NEAR * NEAR:
			continue
		for cell in Placement.building_cells(building):
			built[cell] = building
	return built
