extends RefCounted
## The physics of one felled tree. It tips over its stump until it meets the ground or a building. A fast trunk breaks
## at the wall, a slow one stays whole. From then on every piece is a rod with weight that falls, slides and rolls.
## The host and every client run the same steps from the same numbers, so only the direction and the walls are sent.

const GRAVITY := 11.5
const STEP := 1.0 / 60.0
const FALL_SECONDS := 1.15
const FALL_GROWTH := 4.2
## Pieces that still move after this time stop where they are.
const LOOSE_SECONDS := 6.0
## The speed in cells per second at which a trunk breaks on a wall.
const BREAKING_SPEED := 3.0
const TRUNK_RADIUS := 0.08
const CROWN_RADIUS := 0.20
## The share of the trunk below the branches.
const BARE := 0.45
const REST_SPEED := 0.05
const PASSES := 3
const SAMPLES: Array[float] = [0.0, 0.25, 0.5, 0.75, 1.0]
## Roofs rise from the eaves to the middle of a building. A wall one cell wide is flat on top.
const EAVES := 0.6
## On a gentler slope than this wood lies still.
const HOLDS := 0.10
## The ground is rough enough here for the trunk to need more than the plain fall.
const UNEVEN := 0.14
## Wood rolls down such a slope by itself.
const STEEP := 0.15

## Trees of a forest and how tall their models stand. Every tree has its own size.
const FOREST_TREES := ["pine", "spruce", "tree", "birch", "pine", "spruce"]
const TALL := {"tree": 2.3, "birch": 3.2, "pine": 3.2, "spruce": 3.4}

class Piece:
	## The part of the trunk that this piece was, measured from the ground.
	var from: float
	var to: float
	var a: Vector3
	var b: Vector3
	var before_a: Vector3
	var before_b: Vector3
	var radius_a: float
	var radius_b: float
	## How the piece has turned since the tree stood.
	var turn: Quaternion
	var spin := 0.0
	var still := 0
	var asleep := false

	func speed() -> Vector3:
		return (a - before_a + b - before_b) * 0.5 / STEP

var base: Vector3
var along: Vector3
var length := 0.0
var age := 0.0
## The seconds after which the trunk meets a building or rough ground, and how far it leans then.
var contact := INF
var contact_lean := PI * 0.5
## Where on the trunk it was hit.
var contact_reach := 0.0
var hits_wall := false
var broken := false
var pieces: Array[Piece] = []

var _walls: Array[PackedFloat32Array] = []
var _ground: Callable
var _rng := RandomNumberGenerator.new()
var _steps := 0

static func kind_at(terrain: String, cell: Vector2i) -> String:
	var kind := posmod(hash(cell), FOREST_TREES.size())
	return FOREST_TREES[kind] if terrain == "forest" else ("birch" if kind < 2 else "tree")

static func growth(cell: Vector2i) -> float:
	return 0.86 + 0.36 * float(posmod(hash([cell, "growth"]), 1000)) / 999.0

## The length of the part that is thick enough to hurt.
static func length_at(terrain: String, cell: Vector2i) -> float:
	return TALL[kind_at(terrain, cell)] * growth(cell) * 0.92

# A toppling trunk gains speed exponentially.
static func tipped(seconds: float) -> float:
	return minf(1.0, (cosh(FALL_GROWTH * seconds / FALL_SECONDS) - 1.0) / (cosh(FALL_GROWTH) - 1.0))

static func seconds_to(share: float) -> float:
	return FALL_SECONDS / FALL_GROWTH * acosh(1.0 + share * (cosh(FALL_GROWTH) - 1.0))

## `walls` lists buildings as [left, top, right, bottom, height]. `ground` returns the height of a map point.
## The host does without it and counts on the level ground that every building stands on.
func setup(cell: Vector2i, angle: float, trunk_length: float, walls: Array, ground := Callable()) -> void:
	along = Vector3(cos(angle), 0.0, sin(angle))
	length = trunk_length
	_ground = ground
	base = Vector3(cell.x, _height(cell.x, cell.y), cell.y)
	_rng.seed = hash([cell, roundi(angle * 1000.0)])
	for wall: Array in walls:
		# Saved numbers come back as floats, so both kinds are read the same way.
		_walls.append(PackedFloat32Array(wall))
	_find_contact()

## A trunk that only falls on level ground needs no pieces.
func is_loose() -> bool:
	return contact < INF

func is_settled() -> bool:
	if not is_loose():
		return age >= FALL_SECONDS
	return not pieces.is_empty() and pieces.all(func(piece: Piece) -> bool: return piece.asleep)

func lean() -> float:
	return minf(tipped(age) * PI * 0.5, contact_lean)

func advance(seconds: float) -> void:
	age += seconds
	if age < contact:
		return
	if pieces.is_empty():
		_let_go()
	var wanted := floori(minf(age - contact, LOOSE_SECONDS) / STEP)
	while _steps < wanted:
		_steps += 1
		for piece in pieces:
			if not piece.asleep:
				_move(piece)
	if age - contact >= LOOSE_SECONDS:
		for piece in pieces:
			piece.asleep = true

func _find_contact() -> void:
	var level := true
	for step in range(1, 9):
		var place := base + along * length * step / 8.0
		level = level and absf(_height(place.x, place.z) - base.y) < UNEVEN and _slope(place).length() < STEEP
	for degree in range(1, 91):
		var leaning := deg_to_rad(degree)
		for step in range(3, 17):
			var reach := length * step / 16.0
			var place := along * reach * sin(leaning) + Vector3.UP * reach * cos(leaning)
			var spot := Vector2(base.x + place.x, base.z + place.z)
			# Where the trunk breaks must not depend on the relief, which the host does not know.
			for wall in _walls:
				if _roof(wall, spot, 0.0) > place.y:
					hits_wall = true
					_touch(leaning, reach)
					return
			if _walls.is_empty() and not level and place.y + base.y - TRUNK_RADIUS < _height(spot.x, spot.y):
				_touch(leaning, reach)
				return
	if not level or not _walls.is_empty():
		_touch(PI * 0.5, length)

func _touch(leaning: float, reach: float) -> void:
	contact_lean = leaning
	contact_reach = reach
	contact = seconds_to(leaning / (PI * 0.5))

## How fast the trunk turns at the contact, in radians per second.
func _turning() -> float:
	return (tipped(contact) - tipped(contact - STEP)) / STEP * PI * 0.5

func _let_go() -> void:
	var turning := _turning()
	var cuts: Array[float] = [0.0, length]
	if hits_wall and turning * contact_reach >= BREAKING_SPEED:
		broken = true
		cuts = [0.0]
		if contact_reach > 1.6:
			cuts.append(contact_reach * _rng.randf_range(0.42, 0.58))
		if contact_reach < length - 0.25:
			cuts.append(contact_reach)
		if length - contact_reach > 1.0:
			cuts.append(lerpf(contact_reach, length, _rng.randf_range(0.42, 0.58)))
		elif cuts.size() == 1:
			cuts.append(length * 0.55)
		cuts.append(length)
	var up := along * sin(contact_lean) + Vector3.UP * cos(contact_lean)
	var forward := along * cos(contact_lean) - Vector3.UP * sin(contact_lean)
	var aside := along.cross(Vector3.UP) * (1.0 if _rng.randf() < 0.5 else -1.0)
	for index in cuts.size() - 1:
		var piece := Piece.new()
		piece.from = cuts[index]
		piece.to = cuts[index + 1]
		piece.a = base + up * piece.from
		piece.b = base + up * piece.to
		piece.radius_a = lerpf(TRUNK_RADIUS, CROWN_RADIUS, smoothstep(BARE * 0.8, BARE * 1.4, piece.from / length))
		piece.radius_b = lerpf(TRUNK_RADIUS, CROWN_RADIUS, smoothstep(BARE * 0.8, BARE * 1.4, piece.to / length))
		piece.turn = Quaternion(Vector3.UP, up) if up.y > -0.999 else Quaternion.IDENTITY
		# Lift the piece clear first, so that it is not thrown out of whatever it touches.
		for _pass in 4:
			_push_out(piece)
		var push_a := Vector3.ZERO
		var push_b := Vector3.ZERO
		if broken:
			# The wall holds the lower part back. The upper part goes on over it.
			var share := 0.75 if piece.from >= contact_reach - 0.01 else 0.3
			var kick := aside * _rng.randf_range(0.5, 1.4) * (1.0 if index % 2 == 0 else -1.0)
			push_a = forward * turning * piece.from * share + kick
			push_b = forward * turning * piece.to * share + kick * _rng.randf_range(0.2, 1.6) + Vector3.UP * _rng.randf_range(0.2, 1.0)
		elif hits_wall:
			# A trunk that leans on a wall slips sideways like a ladder.
			push_a = aside * 0.15
			push_b = aside * 1.1
		piece.before_a = piece.a - push_a * STEP
		piece.before_b = piece.b - push_b * STEP
		pieces.append(piece)

func _move(piece: Piece) -> void:
	var speed_a := piece.a - piece.before_a
	var speed_b := piece.b - piece.before_b
	var pull := Vector3.DOWN * GRAVITY * STEP * STEP
	var old_way := (piece.b - piece.a).normalized()
	var old_middle := (piece.a + piece.b) * 0.5
	piece.before_a = piece.a
	piece.before_b = piece.b
	piece.a += speed_a + pull
	piece.b += speed_b + pull
	var size := piece.to - piece.from
	var touched := Vector2.ZERO
	for _pass in PASSES:
		var gap := piece.b - piece.a
		var error := gap * (0.5 * (1.0 - size / maxf(gap.length(), 0.001)))
		piece.a += error
		piece.b -= error
		touched = touched.max(_push_out(piece))
	var way := (piece.b - piece.a).normalized()
	if touched != Vector2.ZERO:
		# Wood hardly slides along the ground but rolls easily. A wet roof holds neither.
		var flat := Vector3(way.x, 0.0, way.z).normalized()
		var sliding := 0.80 if touched.x > 0.0 else 0.975
		var rolling := 0.935 if piece.radius_b > TRUNK_RADIUS + 0.02 else 0.982
		piece.before_a = _slowed(piece.a, piece.before_a, flat, sliding, rolling, speed_a.y)
		piece.before_b = _slowed(piece.b, piece.before_b, flat, sliding, rolling, speed_b.y)
		var moved := (piece.a + piece.b) * 0.5 - old_middle
		piece.spin = Vector3.UP.cross(moved).dot(way) / (piece.radius_a + piece.radius_b) * 2.0
	else:
		piece.spin *= 0.99
	if old_way.dot(way) > -0.999:
		piece.turn = Quaternion(old_way, way) * piece.turn
	piece.turn = (Quaternion(way, clampf(piece.spin, -0.25, 0.25)) * piece.turn).normalized()
	var fastest := maxf((piece.a - piece.before_a).length(), (piece.b - piece.before_b).length()) / STEP
	piece.still = piece.still + 1 if touched != Vector2.ZERO and fastest < REST_SPEED * 4.0 else 0
	piece.asleep = piece.still >= 24

static func _slowed(place: Vector3, before: Vector3, flat: Vector3, sliding: float, rolling: float, falling: float) -> Vector3:
	var speed := place - before
	var lifted := speed.y
	speed.y = 0.0
	var forth := flat * speed.dot(flat)
	speed = forth * sliding + (speed - forth) * rolling
	# A hard landing throws the wood up a little. Otherwise it stays down.
	speed.y = -falling * 0.22 if falling < -1.2 * STEP and lifted > falling * 0.5 else minf(lifted, 0.0)
	return place - speed

## Moves the piece out of the ground and the buildings. Returns whether it touched the ground (x) and a building (y).
func _push_out(piece: Piece) -> Vector2:
	var touched := Vector2.ZERO
	for share in SAMPLES:
		var place := piece.a.lerp(piece.b, share)
		var radius := lerpf(piece.radius_a, piece.radius_b, share)
		var shift := Vector3.ZERO
		var floor_height := _height(place.x, place.z)
		if place.y < floor_height + radius:
			touched.x = 1.0
			shift = _lift(floor_height + radius - place.y, _slope(place))
		for wall in _walls:
			var spot := Vector2(place.x, place.z)
			var stands := _height((wall[0] + wall[2]) * 0.5, (wall[1] + wall[3]) * 0.5)
			var over := stands + _roof(wall, spot, radius) - place.y
			if over <= 0.0:
				continue
			touched.y = 1.0
			var exits: Array[float] = [spot.x - wall[0] + radius, wall[2] + radius - spot.x, spot.y - wall[1] + radius, wall[3] + radius - spot.y]
			var nearest := exits.find(exits.min())
			var outward: Vector3 = [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK][nearest]
			if exits[nearest] < over:
				shift += outward * exits[nearest]
			else:
				shift += _lift(over, outward * _pitch(wall))
		if shift != Vector3.ZERO:
			var weight := (1.0 - share) * (1.0 - share) + share * share
			piece.a += shift * (1.0 - share) / weight
			piece.b += shift * share / weight
	return touched

## The way out of a surface that drops in the direction of `fall`, as steeply as `fall` is long.
static func _lift(depth: float, fall: Vector3) -> Vector3:
	if fall.length() < HOLDS:
		return Vector3.UP * depth
	var out := (fall + Vector3.UP).normalized()
	return out * depth * out.y

static func _pitch(wall: PackedFloat32Array) -> float:
	var half := minf(wall[2] - wall[0], wall[3] - wall[1]) * 0.5
	return wall[4] * (1.0 - EAVES) / half if half > 0.6 else 0.0

## How high a building is at this point, or nothing beside it.
static func _roof(wall: PackedFloat32Array, spot: Vector2, margin: float) -> float:
	var inside := minf(minf(spot.x - wall[0], wall[2] - spot.x), minf(spot.y - wall[1], wall[3] - spot.y))
	if inside <= -margin:
		return -INF
	var pitch := _pitch(wall)
	if pitch == 0.0:
		return wall[4] + margin
	return wall[4] * EAVES + pitch * maxf(0.0, inside) + margin

func _slope(place: Vector3) -> Vector3:
	if not _ground.is_valid():
		return Vector3.ZERO
	return Vector3(_height(place.x - 0.3, place.z) - _height(place.x + 0.3, place.z), 0.0,
		_height(place.x, place.z - 0.3) - _height(place.x, place.z + 0.3)) / 0.6

func _height(x: float, y: float) -> float:
	return _ground.call(Vector2(x, y)) if _ground.is_valid() else 0.0
