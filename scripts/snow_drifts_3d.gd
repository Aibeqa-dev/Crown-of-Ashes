extends Node3D
## Shows the snowdrifts near the camera and the furrows that people leave in them.

const Terrain = preload("res://scripts/world_terrain_3d.gd")
const Drifts = preload("res://scripts/snow_drifts.gd")
const DRIFT_SHADER = preload("res://art/nature/snow_drift.gdshader")

const STEP := 0.13
const HALF_STEPS := 24
const VIEW_MARGIN := 2.0
# Keep in step with the array in art/nature/snow_drift.gdshader.
const FURROW_POINTS := 96
const FURROW_GAP := 0.17
const WADED := Vector2(0.21, 0.72)
const CRAWLED := Vector2(0.33, 0.50)

var drifts := Drifts.new()

var _terrain: Terrain
var _paint := ShaderMaterial.new()
var _occupied: Dictionary = {}
var _area := Rect2()
var _amount := 0.0
var _calendar := 0.0
var _stale := true
var _shown: Dictionary[Vector2, MeshInstance3D] = {}
var _waiting: Array[Dictionary] = []
var _furrow := PackedVector4Array()
var _next := 0
var _pressed := 0

func setup(terrain: Terrain, world: RefCounted) -> void:
	name = "SnowDrifts"
	_terrain = terrain
	drifts.setup(world)
	_paint.shader = DRIFT_SHADER
	terrain.add_surface(_paint)
	_furrow.resize(FURROW_POINTS)
	_clear_furrow()

## Snow above the ground at a point, before anybody has pressed it down.
func depth_at(point: Vector2) -> float:
	return drifts.depth_at(point, _calendar, _occupied) if _amount > 0.0 else 0.0

func count() -> int:
	return _shown.size()

## Buildings appeared or vanished, so other places are cleared of snow now.
func resurface(occupied: Dictionary) -> void:
	_occupied = occupied
	_stale = true

func _has_ground(center: Vector2) -> bool:
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2.ONE]:
		if not _terrain.has_ground(center + corner * HALF_STEPS * STEP):
			return false
	return true

func advance(calendar: float, snow: float, center: Vector2, radius: float) -> void:
	_calendar = calendar
	var amount := Drifts.growth(snow)
	if amount != _amount:
		_amount = amount
		_paint.set_shader_parameter("amount", amount)
	if amount <= 0.0:
		if not _shown.is_empty() or not _waiting.is_empty():
			_clear()
			_clear_furrow()
		return
	if drifts.select_day(calendar):
		_clear()
		_clear_furrow()
	if _stale or not _area.has_point(center) or not _area.encloses(Rect2(center, Vector2.ZERO).grow(radius)):
		_survey(center, radius)
	# One drift per frame keeps walking smooth.
	for index in _waiting.size():
		if _has_ground(_waiting[index].center):
			_raise(_waiting.pop_at(index))
			break

## Presses the snow down under a person.
func tread(entity: Dictionary, crawling: bool) -> void:
	var node: Node3D = entity.node
	var point := Vector2(node.position.x, node.position.z)
	var last: Vector2 = entity.get("furrow_at", Vector2.INF)
	if _amount <= 0.0 or (last != Vector2.INF and last.distance_squared_to(point) < FURROW_GAP * FURROW_GAP):
		return
	entity.furrow_at = point
	if depth_at(point) < 0.03:
		return
	var press := CRAWLED if crawling else WADED
	_furrow[_next] = Vector4(point.x, point.y, press.x, press.y)
	_pressed = maxi(_pressed, _next + 1)
	_next = (_next + 1) % FURROW_POINTS
	_paint.set_shader_parameter("furrow", _furrow)
	_paint.set_shader_parameter("furrow_count", _pressed)

func _survey(center: Vector2, radius: float) -> void:
	_stale = false
	_area = Rect2(center, Vector2.ZERO).grow(radius + VIEW_MARGIN)
	var wanted := {}
	_waiting.clear()
	for drift in drifts.around(_area):
		if not Drifts.is_clear(drift, _occupied):
			continue
		wanted[drift.center] = true
		if not _shown.has(drift.center):
			_waiting.append(drift)
	for spot: Vector2 in _shown.keys():
		if not wanted.has(spot):
			_shown[spot].queue_free()
			_shown.erase(spot)

func _raise(drift: Dictionary) -> void:
	var center: Vector2 = drift.center
	var side := HALF_STEPS * 2 + 1
	var heights := PackedFloat32Array()
	heights.resize(side * side)
	var shares := heights.duplicate()
	for z in side:
		for x in side:
			var offset := Vector2(x - HALF_STEPS, z - HALF_STEPS) * STEP
			shares[z * side + x] = Drifts.shape(drift, offset)
			heights[z * side + x] = _terrain.height_at(center + offset)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var numbers := PackedInt32Array()
	numbers.resize(side * side)
	numbers.fill(-1)
	var used := 0
	for z in range(1, side - 2):
		for x in range(1, side - 2):
			var i := z * side + x
			var corners: Array[int] = [i, i + 1, i + side, i + side + 1]
			if maxf(maxf(shares[i], shares[i + 1]), maxf(shares[i + side], shares[i + side + 1])) <= 0.0:
				continue
			for corner in corners:
				if numbers[corner] >= 0:
					continue
				numbers[corner] = used
				used += 1
				var peak := float(drift.peak) / (2.0 * STEP)
				surface.set_normal(Vector3(heights[corner - 1] - heights[corner + 1], 2.0 * STEP,
					heights[corner - side] - heights[corner + side]).normalized())
				surface.set_uv(Vector2(shares[corner + 1] - shares[corner - 1], shares[corner + side] - shares[corner - side]) * peak)
				surface.set_uv2(Vector2(shares[corner] * float(drift.peak), shares[corner]))
				surface.add_vertex(Vector3((corner % side - HALF_STEPS) * STEP, heights[corner], (corner / side - HALF_STEPS) * STEP))
			for corner in [i, i + 1, i + side, i + side, i + 1, i + side + 1]:
				surface.add_index(numbers[corner])
	surface.set_material(_paint)
	var hill := MeshInstance3D.new()
	hill.mesh = surface.commit()
	hill.position = Vector3(center.x, 0.0, center.y)
	hill.extra_cull_margin = 0.5
	hill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hill)
	_shown[center] = hill

func _clear() -> void:
	for hill: MeshInstance3D in _shown.values():
		hill.queue_free()
	_shown.clear()
	_waiting.clear()
	_stale = true

func _clear_furrow() -> void:
	_furrow.fill(Vector4.ZERO)
	_next = 0
	_pressed = 0
	_paint.set_shader_parameter("furrow", _furrow)
	_paint.set_shader_parameter("furrow_count", 0)
