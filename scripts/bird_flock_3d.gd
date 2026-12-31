extends MultiMeshInstance3D
## A flock of crows that crosses the sky once a day. Birds are heard only while it passes.
## The moment comes from the world seed and the day, so in a network game everybody sees the flock at the same time.

const Calendar = preload("res://scripts/game_calendar.gd")
const Plumage = preload("res://art/nature/birds.gdshader")

const BIRDS := 13
## Seconds of the day when it may come: the morning, before the rain clouds gather.
const MORNING := Vector2(14.0, 48.0)
## The clock moves in small steps. A longer one means another world or a skipped night, and nothing flies then.
const LONGEST_STEP := 5.0
const SPEED := 4.6
## Cells from the middle of the picture where the flock appears and where it is gone.
const DISTANCE := 32.0
## Above the roofs of the village.
const HEIGHT := 11.0
## The picture shows high things further up, so the way lies nearer to the camera by this share of the height.
const TOWARD_CAMERA := 1.45
## The flock crosses the picture from side to side and strays from that by this angle at most: closer to the camera it would be cut off.
const SLANT := 0.27
const CAW_PAUSE := Vector2(0.7, 1.7)
const CAW_DB := -1.0
const CAW_CUE := "crow"

## Called as caw.call(cue, place, gain_db, kind).
var caw: Callable
var caw_kind := 0
var _seed := 0
var _last_clock := -INF
var _start := Vector3.ZERO
var _way := Vector3.ZERO
var _toward_camera := Vector3.ZERO
var _flown := 0.0
var _flying := false
var _caw_in := 0.0
var _places: Array[Vector3] = []
var _rng := RandomNumberGenerator.new()

func setup(seed_value: int) -> void:
	_seed = seed_value
	name = "BirdFlock"
	var paint := ShaderMaterial.new()
	paint.shader = Plumage
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = _bird(paint)
	multimesh.instance_count = BIRDS
	custom_aabb = AABB(Vector3(-9.0, -3.0, -9.0), Vector3(18.0, 6.0, 18.0))
	hide()

## Second of the day when the flock comes.
static func moment(day: int, world_seed: int) -> float:
	return lerpf(MORNING.x, MORNING.y, float(posmod(hash([world_seed, day, "flock"]), 1000)) / 999.0)

func is_flying() -> bool:
	return _flying

## focus: the watched place on the ground. camera_side: the level direction from it to the camera.
func advance(delta: float, clock: float, focus: Vector3, camera_side: Vector3) -> void:
	var step := clock - _last_clock
	var day := floori(clock / Calendar.DAY_SECONDS)
	var due := day * Calendar.DAY_SECONDS + moment(day, _seed)
	if step > 0.0 and step <= LONGEST_STEP and _last_clock < due and clock >= due:
		_take_off(day, focus, camera_side)
	_last_clock = clock
	if not _flying:
		return
	_flown += SPEED * delta
	if _flown >= DISTANCE * 2.0:
		_flying = false
		hide()
		return
	position = _start + _way * _flown
	_caw_in -= delta
	if _caw_in <= 0.0:
		_caw_in = _rng.randf_range(CAW_PAUSE.x, CAW_PAUSE.y)
		# It is heard from where the picture shows it.
		var bird := to_global(_places[_rng.randi() % BIRDS]) - _toward_camera
		caw.call(CAW_CUE, Vector2(bird.x, bird.z), CAW_DB, caw_kind)

func _take_off(day: int, middle: Vector3, camera_side: Vector3) -> void:
	_rng.seed = hash([_seed, day, "birds"])
	_way = camera_side.rotated(Vector3.UP, (PI * 0.5 + _rng.randf_range(-SLANT, SLANT)) * (1.0 if _rng.randf() < 0.5 else -1.0))
	_toward_camera = camera_side * HEIGHT * TOWARD_CAMERA
	_start = middle + _toward_camera + Vector3.UP * HEIGHT - _way * DISTANCE
	_flown = 0.0
	_caw_in = 0.0
	_flying = true
	_places.clear()
	for index in BIRDS:
		# A loose wedge behind the leader.
		var row := ceilf(index * 0.5)
		var side := 1.0 if index % 2 == 0 else -1.0
		var place := Vector3(side * row * 0.95 + _rng.randf_range(-0.45, 0.45), _rng.randf_range(-0.7, 0.7), row * 1.0 - 3.0 + _rng.randf_range(-0.6, 0.6))
		_places.append(place)
		var turn := Basis(Vector3.UP, _rng.randf_range(-0.12, 0.12)).scaled(Vector3.ONE * _rng.randf_range(0.85, 1.1))
		multimesh.set_instance_transform(index, Transform3D(turn, place))
		multimesh.set_instance_custom_data(index, Color(_rng.randf() * TAU, _rng.randf_range(11.0, 14.0), _rng.randf() * TAU))
	basis = Basis.looking_at(_way)
	position = _start
	show()

## A crow with its wings spread, beak toward -Z, about 1.3 cells from tip to tip.
static func _bird(paint: Material) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var black := Color("1b1c22").srgb_to_linear()
	var grey := Color("3b3d45").srgb_to_linear()
	# The body: rings of eight points from the beak to the root of the tail, as z, radius and height.
	var rings: Array[Vector3] = [Vector3(-0.40, 0.004, 0.005), Vector3(-0.31, 0.026, 0.015), Vector3(-0.25, 0.052, 0.02),
		Vector3(-0.17, 0.05, 0.01), Vector3(-0.05, 0.078, 0.0), Vector3(0.10, 0.066, 0.0), Vector3(0.24, 0.024, 0.01)]
	for ring in rings.size() - 1:
		var shade := grey if ring in [3, 4] else black
		for point in 8:
			var corners: Array[Vector3] = []
			var normals: Array[Vector3] = []
			for pick: Vector2i in [Vector2i(ring, point), Vector2i(ring + 1, point), Vector2i(ring + 1, point + 1), Vector2i(ring, point + 1)]:
				var out := Vector3(cos(pick.y * TAU / 8.0), sin(pick.y * TAU / 8.0), 0.0)
				corners.append(Vector3(0.0, rings[pick.x].z, rings[pick.x].x) + out * minf(rings[pick.x].y, 0.069))
				normals.append(out)
			for corner: int in [0, 1, 2, 0, 2, 3]:
				_corner(surface, corners[corner], normals[corner], shade)
	# The tail opens like a fan.
	_fan(surface, [Vector3(0.0, 0.01, 0.18), Vector3(-0.09, 0.01, 0.44), Vector3(-0.03, 0.01, 0.48), Vector3(0.03, 0.01, 0.48), Vector3(0.09, 0.01, 0.44)], black)
	for side: float in [-1.0, 1.0]:
		# The arm of the wing, then the hand with its long feathers.
		_fan(surface, [Vector3(side * 0.05, 0.02, -0.14), Vector3(side * 0.36, 0.02, -0.21), Vector3(side * 0.37, 0.02, 0.08), Vector3(side * 0.2, 0.02, 0.12), Vector3(side * 0.05, 0.02, 0.12)], black)
		var wrist := Vector3(side * 0.36, 0.02, -0.21)
		var tips: Array[Vector3] = [Vector3(0.50, 0.02, -0.17), Vector3(0.66, 0.02, -0.04), Vector3(0.57, 0.02, -0.05), Vector3(0.62, 0.02, 0.06), Vector3(0.52, 0.02, 0.02), Vector3(0.52, 0.02, 0.12), Vector3(0.45, 0.02, 0.05), Vector3(0.37, 0.02, 0.08)]
		var hand: Array[Vector3] = [wrist]
		for tip in tips:
			hand.append(Vector3(side * tip.x, tip.y, tip.z))
		_fan(surface, hand, black)
	surface.set_material(paint)
	return surface.commit()

static func _fan(surface: SurfaceTool, rim: Array[Vector3], shade: Color) -> void:
	for index in range(1, rim.size() - 1):
		for corner: Vector3 in [rim[0], rim[index], rim[index + 1]]:
			_corner(surface, corner, Vector3.UP, shade)

static func _corner(surface: SurfaceTool, at: Vector3, normal: Vector3, shade: Color) -> void:
	surface.set_normal(normal)
	surface.set_color(shade)
	surface.add_vertex(at)
