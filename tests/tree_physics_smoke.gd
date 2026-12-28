extends SceneTree
## godot --headless --path . -s tests/tree_physics_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Trunk = preload("res://scripts/falling_trunk.gd")
const TreeFalls = preload("res://scripts/tree_falls.gd")
const Remains = preload("res://scripts/tree_remains_3d.gd")
const Rules = preload("res://scripts/resource_rules.gd")
const Wind = preload("res://scripts/wind.gd")
const STEP := 0.05
const QUIET := ["A piece keeps its length", "The host and a client get the same fall", "The pieces come to rest"]
const HOUSE := [1.5, -1.5, 4.5, 1.5, 1.8]

var sim: Sim
var id: String
var friend: String
var player: Dictionary
var mate: Dictionary
var _passed := true

func _initialize() -> void:
	_check_break()
	_check_lean()
	_check_slope()
	_check_remains()
	sim = Sim.new()
	_check(sim.open(1848, "user://tree-physics-%d.json" % Time.get_ticks_usec()).is_empty(), "A fresh world opens")
	id = sim.login(1, "tree-physics-one", "Лесоруб")
	friend = sim.login(2, "tree-physics-two", "Друг")
	player = sim.data.players[id]
	mate = sim.data.players[friend]
	_check_people()
	_check_stump()
	_check_house()
	_check_pieces()
	_check_careful()
	_check_wind()
	print("TREE_PHYSICS_OK" if _passed else "TREE_PHYSICS_FAILED")
	quit(0 if _passed else 1)

func _fall(cell: Vector2i, angle: float, walls: Array, step: float, ground := Callable()) -> Trunk:
	var trunk := Trunk.new()
	trunk.setup(cell, angle, 3.0, walls, ground)
	for _index in roundi(9.0 / step):
		trunk.advance(step)
	return trunk

func _check_break() -> void:
	var different := {}
	for turn in 9:
		var angle := -0.4 + turn * 0.1
		var trunk := _fall(Vector2i(0, 0), angle, [HOUSE], 1.0 / 60.0)
		_check(trunk.broken and trunk.pieces.size() >= 2, "A fast trunk breaks on the house into %d pieces" % trunk.pieces.size())
		_check(trunk.is_settled(), "The pieces come to rest")
		var again := _fall(Vector2i(0, 0), angle, [HOUSE], 0.05)
		for index in trunk.pieces.size():
			var piece := trunk.pieces[index]
			_check(piece.a.is_equal_approx(again.pieces[index].a) and piece.b.is_equal_approx(again.pieces[index].b), "The host and a client get the same fall")
			_check(absf(piece.a.distance_to(piece.b) - (piece.to - piece.from)) < 0.05, "A piece keeps its length")
			_check(minf(piece.a.y, piece.b.y) > 0.02 and maxf(piece.a.y, piece.b.y) < 2.6, "It lies on something: %.2f %.2f" % [piece.a.y, piece.b.y])
			_check(maxf(piece.a.length(), piece.b.length()) < 9.0, "It stays near: %.1f" % piece.a.length())
			different[maxf(piece.a.y, piece.b.y) < 0.6] = different.get(maxf(piece.a.y, piece.b.y) < 0.6, 0) + 1
	print("  on the ground and on the roof: ", different)
	_check(different.get(true, 0) > different.get(false, 0), "Most pieces roll down to the ground")

func _check_lean() -> void:
	var trunk := _fall(Vector2i(1, 0), 0.0, [HOUSE], 1.0 / 60.0)
	var piece := trunk.pieces[0]
	_check(trunk.hits_wall and not trunk.broken and trunk.pieces.size() == 1, "A tree next to the wall has no speed and stays whole")
	_check(maxf(piece.a.y, piece.b.y) < 0.6, "It slides off the wall to the ground: %s %s" % [piece.a, piece.b])

func _check_slope() -> void:
	var hill := func(point: Vector2) -> float: return point.y * -0.45
	var trunk := _fall(Vector2i(0, 0), 0.0, [], 1.0 / 60.0, hill)
	var piece := trunk.pieces[0]
	_check((piece.a.z + piece.b.z) * 0.5 > 1.0, "A trunk across a slope rolls down: %s" % piece.a)
	for end: Vector3 in [piece.a, piece.b]:
		_check(absf(end.y - hill.call(Vector2(end.x, end.z))) < 0.35, "It stays on the slope")
	_check(not _fall(Vector2i(0, 0), 0.0, [], 0.05, func(_point: Vector2) -> float: return 0.0).is_loose(), "Level ground keeps the plain fall")

func _check_remains() -> void:
	var trunk := Trunk.new()
	trunk.setup(Vector2i.ZERO, 0.0, 3.0, [HOUSE])
	var remains := Remains.new()
	var blows := []
	remains.struck.connect(func(at: Vector3, broken: bool) -> void: blows.append([at, broken]))
	remains.rotation.y = PI
	remains.setup(Node3D.new(), Node3D.new(), 0.0, false, trunk)
	for _index in 200:
		remains._process(1.0 / 60.0)
	_check(blows.size() == 1 and blows[0][1] and blows[0][0].x > 1.4 and blows[0][0].y > 0.9, "The blow is reported once: %s" % [blows])
	_check(remains._parts.size() == trunk.pieces.size(), "Every piece is drawn")
	remains.free()

func _check_people() -> void:
	var cell := _lonely_tree()
	player.merge({"x": cell.x - 1.0, "y": float(cell.y), "stamina": 100.0, "health": 100.0}, true)
	mate.merge({"x": cell.x + 1.6, "y": cell.y + 0.2, "health": 100.0}, true)
	for one: String in [id, friend]:
		sim.intents[one].grace_until = 0.0
	_chop(cell)
	var entry: Dictionary = sim.data.deposits[Sim.cell_key(cell)]
	_check(absf(float(entry.fall)) < 0.21 and not entry.has("walls"), "A tree falls away from the axe: %.2f" % entry.fall)
	_advance(0.9)
	_check(mate.health > 99.0, "The trunk gives time to step aside")
	var before := Sim.position(mate)
	_advance(0.3)
	_check(float(sim._input_summary(friend, mate).pace.walk) == 0.0, "A guest does not guess while thrown")
	_advance(0.6)
	_check(absf(100.0 - float(mate.health) - TreeFalls.DAMAGE) < 1.0, "The trunk hurts whoever stays: %.1f" % mate.health)
	_check(before.distance_to(Sim.position(mate)) > 0.8, "It pushes him away: %.2f cells" % before.distance_to(Sim.position(mate)))
	_check(player.health > 99.0 and Sim.position(player).distance_to(Vector2(cell.x - 1.0, cell.y)) < 0.01, "The woodcutter is safe")
	_check(int(sim.intents[friend].combat_hits) == 1, "The blow is seen and heard")
	_check(sim._input_summary(friend, mate).pace.walk > 0.0, "Then he walks again")

## The woodcutter leans on the trunk, and beside a wall the trunk slides down whole.
func _check_stump() -> void:
	for wall: int in [0, 1, 2]:
		for aside: float in [-0.35, 0.0, 0.35]:
			var cell := _lonely_tree()
			if wall > 0:
				_place_house(cell + Vector2i(wall, -1))
			var stands := Vector2(cell) + Vector2.LEFT.rotated(aside) * 0.45
			player.merge({"x": stands.x, "y": stands.y, "stamina": 100.0, "health": 100.0}, true)
			mate.merge({"x": cell.x - 9.0, "y": float(cell.y)}, true)
			_chop(cell)
			_let_fall(6.0)
			_check(player.health > 99.0 and Sim.position(player).distance_to(stands) < 0.01,
				"The foot of the trunk spares the woodcutter, house at %d, aside %.2f: %.1f" % [wall, aside, player.health])
			_remove_house()
	# A tree that comes down on the same spot still hurts.
	var tree := _lonely_tree()
	player.merge({"x": tree.x - 0.45, "y": float(tree.y), "health": 100.0}, true)
	sim.storms.topple_tree(sim, tree, PI)
	_let_fall(1.5)
	_check(player.health < 80.0, "A tree that falls on somebody at the stump hurts: %.1f" % player.health)

func _check_house() -> void:
	var cell := _lonely_tree()
	player.merge({"x": cell.x - 1.0, "y": float(cell.y), "stamina": 100.0, "health": 100.0}, true)
	_place_house(cell + Vector2i(2, -1))
	mate.merge({"x": cell.x + 1.0, "y": float(cell.y), "health": 100.0}, true)
	_chop(cell)
	var house: Dictionary = sim.data.buildings.target
	var entry: Dictionary = sim.data.deposits[Sim.cell_key(cell)]
	_check(entry.has("walls") and entry.walls.size() == 1, "The clients learn about the wall")
	var began := Time.get_ticks_usec()
	_advance(5.0)
	var busy := (Time.get_ticks_usec() - began) / 100000.0
	began = Time.get_ticks_usec()
	_advance(5.0)
	print("  %.2f ms per server step while the pieces move, %.2f ms after" % [busy, (Time.get_ticks_usec() - began) / 100000.0])
	_check(absf(120.0 * (1.0 - TreeFalls.WRECK) - float(house.hp)) < 0.1, "The house is damaged: %.1f" % house.hp)
	_check(sim.save() == OK, "The world is saved with a broken tree")
	_advance(8.0)
	_check(not entry.has("walls") and sim.tree_falls._falling.is_empty(), "The finished fall costs nothing more")

## Pieces fly differently every time, so several trees break on the house over the same place.
func _check_pieces() -> void:
	var hits := 0
	_remove_house()
	for turn in 6:
		var cell := _lonely_tree()
		_place_house(cell + Vector2i(2, -1))
		player.merge({"x": cell.x - 9.0, "y": float(cell.y)}, true)
		mate.merge({"x": cell.x + 1.0, "y": float(cell.y), "health": 100.0}, true)
		sim.storms.topple_tree(sim, cell, -0.25 + turn * 0.1)
		_let_fall(6.0)
		hits += int(mate.health < 100.0)
		_check(mate.health >= 100.0 - TreeFalls.PIECE_DAMAGE.y, "One tree hits only once: %.1f" % mate.health)
		if turn < 5:
			_remove_house()
	_check(hits > 0, "Whoever stands under the pieces is hit: %d of 6" % hits)

func _check_careful() -> void:
	var house: Dictionary = sim.data.buildings.target
	var cell := Vector2i(int(house.x) - 2, int(house.y) + 1)
	var angle: float = sim.tree_falls.careful_angle(sim, cell, 0.0)
	var trunk := _fall(cell, angle, [[house.x - 0.5, house.y - 0.5, house.x + 1.5, house.y + 1.5, 1.8]], 0.05)
	_check(not trunk.hits_wall, "A resident does not fell a tree onto the house: %.2f" % angle)

## The wind decides where a felled tree falls, wherever the woodcutter stands.
func _check_wind() -> void:
	_remove_house()
	mate.merge({"x": player.spawn_x, "y": player.spawn_y}, true)
	for quarter in 4:
		var wished := quarter * PI * 0.5
		var cell := _lonely_tree()
		_set_air(func(blows: Vector2) -> bool: return Wind.leans(blows) and absf(angle_difference(blows.angle(), wished)) < 0.5)
		var blows := Wind.steady(sim.calendar_time(), sim.weather_seed())
		player.merge({"x": cell.x - 1.0, "y": float(cell.y), "health": 100.0}, true)
		_strike_down(player, cell)
		var fall: float = sim.data.deposits[Sim.cell_key(cell)].fall
		_check(absf(angle_difference(fall, blows.angle())) < 0.11, "The tree falls with the wind: %.2f, wind %.2f" % [fall, blows.angle()])
		_let_fall(3.0)
		_check((player.health < 80.0) == (quarter == 2), "Only the wind in his face endangers the woodcutter: %.1f" % player.health)
	# A resident fells with the wind too, but turns the tree away from a house.
	for house: bool in [false, true]:
		var cell := _lonely_tree()
		_set_air(func(blows: Vector2) -> bool: return Wind.leans(blows) and absf(blows.angle()) < 0.3)
		var blows := Wind.steady(sim.calendar_time(), sim.weather_seed())
		if house:
			_place_house(cell + Vector2i(2, -1))
		player.merge({"x": player.spawn_x, "y": player.spawn_y}, true)
		_strike_down({"x": float(cell.x), "y": cell.y - 1.0, "bag": player.bag}, cell)
		var entry: Dictionary = sim.data.deposits[Sim.cell_key(cell)]
		var aside := absf(angle_difference(entry.fall, blows.angle()))
		_check(aside > 0.3 if house else aside < 0.01, "A resident heeds the wind, house %s: %.2f aside" % [house, aside])
		_remove_house()

func _place_house(at: Vector2i) -> void:
	sim.data.buildings.target = {"type": "house", "x": at.x, "y": at.y, "owner": sim.settlement_owner(id), "progress": 100.0,
		"hp": 120.0, "paid": {}, "stock": {}, "turns": 0, "entry_dx": 0, "entry_dy": 1, "width": 2, "height": 2}
	sim.index_building("target")

## Moves the calendar to a moment with the wished wind.
func _set_air(wished: Callable) -> void:
	for second in range(0, 40000, 3):
		if wished.call(Wind.steady(second, sim.weather_seed())):
			sim.calendar_offset = second - sim.clock
			return
	_check(false, "No such wind")

func _chop(cell: Vector2i) -> void:
	_set_air(func(blows: Vector2) -> bool: return not Wind.leans(blows))
	_strike_down(player, cell)

func _strike_down(actor: Dictionary, cell: Vector2i) -> void:
	for _hit in 9:
		if actor.has("stamina"):
			actor.stamina = 100.0
		if sim.strike_deposit(actor, cell, "wood", Rules.RULES.wood, true).begins_with("tree_felled:"):
			return
	_check(false, "The tree falls")

func _remove_house() -> void:
	for spot: Vector2i in sim.footprint.keys():
		if sim.footprint[spot] == "target":
			sim.footprint.erase(spot)
	sim.data.buildings.erase("target")

## Only the trees move, so no raider or wolf can disturb the count.
func _let_fall(seconds: float) -> void:
	for _step in roundi(seconds / STEP):
		sim.clock += STEP
		sim.tree_falls.advance(sim)

func _advance(seconds: float) -> void:
	for _step in roundi(seconds / STEP):
		sim.advance(STEP)

## A standing tree on open land. Whatever grows around it is cleared away.
func _lonely_tree() -> Vector2i:
	var middle := Vector2i(int(player.spawn_x), int(player.spawn_y))
	for ring in 60:
		for y in range(-ring, ring + 1):
			for x in range(-ring, ring + 1):
				var cell := middle + Vector2i(x, y)
				if maxi(absi(x), absi(y)) == ring and sim.storms._stands(sim, cell) and _is_open(cell):
					_clear(cell)
					return cell
	_check(false, "No lonely tree")
	return middle

func _is_open(cell: Vector2i) -> bool:
	for y in range(-3, 4):
		for x in range(-2, 6):
			var spot := cell + Vector2i(x, y)
			if not sim.world.is_walkable(spot) or sim.footprint.has(spot) or sim._landmark_cells().has(spot):
				return false
	return true

func _clear(cell: Vector2i) -> void:
	for y in range(-3, 4):
		for x in range(-2, 6):
			var spot := cell + Vector2i(x, y)
			var kind: String = sim.world.resource_at(spot)
			if spot != cell and not kind.is_empty():
				sim.data.deposits[Sim.cell_key(spot)] = {"x": spot.x, "y": spot.y, "kind": kind, "left": 0, "regrow_at": sim.clock + 9999.0}

func _check(condition: bool, message: String) -> void:
	if not condition or message not in QUIET:
		print("  ", "ok   " if condition else "FAIL ", message)
	_passed = _passed and condition
