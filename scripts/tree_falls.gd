extends RefCounted
## Every tree that falls, by the axe, the wind or a fire: whom it hits, whom it pushes away and which building stops it.
## Only the server runs it. How the trunk itself moves is in falling_trunk.gd.

const Trunk = preload("res://scripts/falling_trunk.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Economy = preload("res://scripts/economy_catalog.gd")

const DAMAGE := 22.0
const WIDTH := 0.6
## The foot of the trunk only turns on the stump. Whoever stands behind it or right beside it is not under the tree.
const CLEAR_OF_STUMP := 0.3
## Pieces that fly or roll off a building hurt less, and slow ones only roll past.
const PIECE_DAMAGE := Vector2(6.0, 18.0)
const PIECE_SPEED := Vector2(1.6, 6.0)
const PIECE_WIDTH := 0.42
## The part of a person that a piece can hit.
const PERSON := 0.9
## Cells per second at the start of a push. It fades within SHOVE_SECONDS.
const SHOVE := 7.0
const SHOVE_SECONDS := 0.45
## What a building loses to a trunk that breaks on it and to one that only leans on it.
const WRECK := 0.12
const SCRATCH := 0.03
## Low things such as gardens and pits do not stop a trunk.
const WALL_HEIGHT := 1.8
const MOST_WALLS := 4
## The walls are sent only as long as the remains of the tree are drawn, see tree_remains_3d.gd.
const SHOWN := 17.0
const CAREFUL_TURNS := 12

var _falling: Array[Dictionary] = []

## Starts the fall and adds what the clients need to the record of the tree.
func fell(sim: RefCounted, cell: Vector2i, entry: Dictionary, angle: float) -> void:
	entry.felled_at = sim.clock
	entry.fall = angle
	var length := Trunk.length_at(sim.world.terrain(cell), cell)
	var found := _walls(sim, cell, angle, length)
	var walls: Array = found.values()
	var trunk := Trunk.new()
	trunk.setup(cell, angle, length, walls)
	if trunk.hits_wall:
		entry.walls = walls
	else:
		trunk = Trunk.new()
		trunk.setup(cell, angle, length, [])
	_falling.append({"trunk": trunk, "cell": cell, "at": sim.clock, "landed": false, "hurt": {}, "buildings": found})

## The way a careful woodcutter brings a tree down: as close to the wished angle as he can, but not on a house or on somebody.
func careful_angle(sim: RefCounted, cell: Vector2i, wished: float) -> float:
	var length := Trunk.length_at(sim.world.terrain(cell), cell)
	var people: Array[Vector2] = []
	for group: Dictionary in [sim.data.players, sim.data.npcs]:
		for person: Dictionary in group.values():
			if sim.position(person).distance_to(cell) < length + 1.0:
				people.append(sim.position(person))
	var best := wished
	var least := INF
	for index in CAREFUL_TURNS:
		var angle := wished + TAU / CAREFUL_TURNS * (ceili(index * 0.5) * (1 if index % 2 == 0 else -1))
		var tip := Vector2(cell) + Vector2.from_angle(angle) * length
		var cost := 0.1 * index
		for step in range(1, 9):
			cost += 10.0 * int(_stops(sim, Vector2i(Vector2(cell).lerp(tip, step / 8.0).round())))
		for person in people:
			cost += 4.0 * int(Geometry2D.get_closest_point_to_segment(person, cell, tip).distance_to(person) < WIDTH + 0.2)
		if cost < least:
			least = cost
			best = angle
	return wrapf(best, -PI, PI)

func advance(sim: RefCounted) -> void:
	for index in range(_falling.size() - 1, -1, -1):
		var fall: Dictionary = _falling[index]
		var trunk: Trunk = fall.trunk
		var seconds: float = sim.clock - float(fall.at)
		if not trunk.is_settled():
			trunk.advance(seconds - trunk.age)
			if trunk.hits_wall:
				_strike_building(sim, fall)
				_hit_with_pieces(sim, fall)
			elif seconds >= Trunk.FALL_SECONDS:
				_land(sim, fall)
		elif not trunk.hits_wall or seconds >= SHOWN:
			sim.data.deposits.get(sim.cell_key(fall.cell), {}).erase("walls")
			_falling.remove_at(index)

func _land(sim: RefCounted, fall: Dictionary) -> void:
	if fall.landed:
		return
	fall.landed = true
	var trunk: Trunk = fall.trunk
	var from := Vector2(fall.cell)
	var tip := from + Vector2(trunk.along.x, trunk.along.z) * trunk.length
	_harm(sim, fall, func(point: Vector2) -> Vector2:
		var nearest := Geometry2D.get_closest_point_to_segment(point, from, tip)
		if _is_behind(fall, point) or nearest.distance_to(point) > WIDTH:
			return Vector2.ZERO
		# The trunk throws people to its side and a little along with it.
		var aside := point - nearest
		if aside.length() < 0.05:
			aside = Vector2(trunk.along.x, trunk.along.z).orthogonal()
		return aside.normalized() + Vector2(trunk.along.x, trunk.along.z) * 0.4, DAMAGE, SHOVE)

## Whether the tree falls away from this point.
static func _is_behind(fall: Dictionary, point: Vector2) -> bool:
	var along: Vector3 = fall.trunk.along
	return (point - Vector2(fall.cell)).dot(Vector2(along.x, along.z)) <= CLEAR_OF_STUMP

func _strike_building(sim: RefCounted, fall: Dictionary) -> void:
	var trunk: Trunk = fall.trunk
	if fall.landed or trunk.pieces.is_empty():
		return
	fall.landed = true
	var reach := trunk.contact_reach * sin(trunk.contact_lean)
	var place := Vector2(fall.cell) + Vector2(trunk.along.x, trunk.along.z) * reach
	var struck := ""
	var closest := INF
	for id: String in fall.buildings:
		var wall: Array = fall.buildings[id]
		var gap := place.distance_to(place.clamp(Vector2(wall[0], wall[1]), Vector2(wall[2], wall[3])))
		if gap < closest:
			closest = gap
			struck = id
	if sim.data.buildings.has(struck):
		sim.storms.scathe(sim.data.buildings[struck], WRECK if trunk.broken else SCRATCH)

func _hit_with_pieces(sim: RefCounted, fall: Dictionary) -> void:
	for piece: Trunk.Piece in fall.trunk.pieces:
		if piece.asleep:
			continue
		var speed := piece.speed()
		if speed.length() < PIECE_SPEED.x or minf(piece.a.y, piece.b.y) > PERSON:
			continue
		var share := clampf(inverse_lerp(PIECE_SPEED.x, PIECE_SPEED.y, speed.length()), 0.0, 1.0)
		var from := Vector2(piece.a.x, piece.a.z)
		var to := Vector2(piece.b.x, piece.b.z)
		_harm(sim, fall, func(point: Vector2) -> Vector2:
			var nearest := Geometry2D.get_closest_point_to_segment(point, from, to)
			var along := from.distance_to(nearest) / maxf(0.01, from.distance_to(to))
			if nearest.distance_to(point) > PIECE_WIDTH or lerpf(piece.a.y, piece.b.y, along) > PERSON or _is_behind(fall, point):
				return Vector2.ZERO
			var way := Vector2(speed.x, speed.z) + (point - nearest).normalized()
			return way if way.length() > 0.05 else Vector2.RIGHT, lerpf(PIECE_DAMAGE.x, PIECE_DAMAGE.y, share), lerpf(0.5, 1.0, share) * SHOVE)

## `push` returns where somebody at this point is thrown, or nothing if the wood misses. One tree hurts nobody twice.
func _harm(sim: RefCounted, fall: Dictionary, push: Callable, damage: float, speed: float) -> void:
	var hurt: Dictionary = fall.hurt
	for id: String in sim.intents.keys():
		if hurt.has(id) or float(sim.data.players[id].health) <= 0.0 or sim.clock < float(sim.intents[id].get("grace_until", 0.0)):
			continue
		var way: Vector2 = push.call(sim.position(sim.data.players[id]))
		if way != Vector2.ZERO:
			hurt[id] = true
			sim.strike_player(id, damage, way.normalized() * speed)
	sim.storms.harm_others(sim, func(id: String, point: Vector2) -> bool:
		if hurt.has(id) or push.call(point) == Vector2.ZERO:
			return false
		hurt[id] = true
		return true, damage)

## The buildings that the trunk or its pieces can touch, the one in its way first.
func _walls(sim: RefCounted, cell: Vector2i, angle: float, length: float) -> Dictionary:
	var tip := Vector2(cell) + Vector2.from_angle(angle) * length
	var near := {}
	var reach := ceili(length) + 2
	for y in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			var spot := cell + Vector2i(x, y)
			if _stops(sim, spot):
				var id: String = sim.footprint[spot]
				near[id] = minf(near.get(id, INF), Geometry2D.get_closest_point_to_segment(spot, cell, tip).distance_to(spot))
	var ids := near.keys()
	ids.sort_custom(func(one: String, other: String) -> bool: return near[one] < near[other])
	var walls := {}
	for id: String in ids.slice(0, MOST_WALLS):
		var cells := Placement.building_cells(sim.data.buildings[id])
		var first: Vector2i = cells[0]
		var last: Vector2i = cells[0]
		for spot in cells:
			first = first.min(spot)
			last = last.max(spot)
		walls[id] = [first.x - 0.5, first.y - 0.5, last.x + 0.5, last.y + 0.5, WALL_HEIGHT]
	return walls

static func _stops(sim: RefCounted, cell: Vector2i) -> bool:
	var building: Dictionary = sim.data.buildings.get(sim.footprint.get(cell, ""), {})
	if building.is_empty() or float(building.progress) < 100.0:
		return false
	var design: Resource = Economy.BUILDINGS.get(building.type)
	return design != null and design.blocking and building.type not in ["well", "garden", "pen", "campfire", "bonfire", "floor_torch", "warning_sign"]
