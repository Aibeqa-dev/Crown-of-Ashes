extends Node3D
## The cell under the cursor of a hero with a shovel, and the pits that heroes and residents are digging right now,
## and the cells that are marked for later.

const Trenches = preload("res://scripts/trench_system.gd")
const SnowMotion = preload("res://scripts/snow_motion_3d.gd")
const GROUND_LAYERS := preload("res://art/nature/ground_color.jpg")
const EARTH_LAYER := 2
# The layer is gray and of middle brightness, so this is lighter than the soil on the screen.
const SOIL := Color(0.50, 0.39, 0.29)
const PIT_EDGE := Color("46372a")
const PIT_BOTTOM := Color("261d16")
const ALLOWED := Color("82cf9490")
const REFUSED := Color("e7796790")
const TO_DIG := Color("e2b65a78")
const TO_FILL := Color("a98a6a90")
const FULL_SIZE := 0.94
const CLODS := 44.0

## Makes a flat piece that follows the ground: place, size, color and lift.
var tile: Callable
var ground: Callable
var puff: Callable
var sound: Callable
## How far the clip of a digger has come, in seconds.
var stroke: Callable

static var _clod: SphereMesh
static var _earth: StandardMaterial3D
var _marked: Array[Vector2i] = []
var _allowed := false
var _marker_revision := -1
var _marker: Node3D
var _planned := PackedInt32Array()
var _plan_revision := -1
var _plan: Node3D
# By the entity of the digger: the cell, the shown share, the pit with the heap beside it and the last seen moment of the stroke.
var _works: Dictionary[String, Dictionary] = {}

func mark(cells: Array[Vector2i], allowed: bool, revision: int) -> void:
	if cells == _marked and allowed == _allowed and revision == _marker_revision:
		return
	clear_mark()
	_marked = cells
	_allowed = allowed
	_marker_revision = revision
	_marker = Node3D.new()
	add_child(_marker)
	for cell in cells:
		_marker.add_child(tile.call(Vector2(cell), 0.96, ALLOWED if allowed else REFUSED, 0.03))

func clear_mark() -> void:
	_marked = []
	if _marker != null:
		_marker.queue_free()
		_marker = null

## Marked cells stay on the ground until they are done. `revision` changes when the ground does.
func show_plan(plan: PackedInt32Array, revision: int) -> void:
	if plan == _planned and (revision == _plan_revision or plan.is_empty()):
		return
	_planned = plan
	_plan_revision = revision
	if _plan != null:
		_plan.queue_free()
		_plan = null
	if plan.is_empty():
		return
	_plan = Node3D.new()
	add_child(_plan)
	var cells := Trenches.plan_cells(plan)
	for cell in cells:
		_plan.add_child(tile.call(Vector2(cell), 0.84, TO_FILL if cells[cell] else TO_DIG, 0.024))

func observe(snapshot: Dictionary, visible_at: Callable) -> void:
	var diggers: Dictionary[String, Dictionary] = {}
	for group: String in ["players", "npcs"]:
		for id: String in snapshot.get(group, {}):
			if snapshot[group][id].has("digging"):
				diggers["%s:%s" % [group, id]] = snapshot[group][id]
	for id: String in _works.keys():
		var digging: Dictionary = diggers.get(id, {}).get("digging", {})
		if digging.is_empty() or digging.cell != _works[id].cell:
			_works[id].node.queue_free()
			_works.erase(id)
	for id: String in diggers:
		var digging: Dictionary = diggers[id].digging
		if not visible_at.call(digging.cell):
			continue
		var from := Vector2(float(diggers[id].x), float(diggers[id].y))
		var work: Dictionary = _works.get_or_add(id, {"cell": digging.cell, "share": -1.0, "time": 0.0})
		if not work.has("node"):
			work.node = Node3D.new()
			add_child(work.node)
		work.from = from
		if work.share != digging.share:
			work.share = digging.share
			_shape(work)

## A dark pit that widens and a heap of soil that grows on the side away from the hero.
func _shape(work: Dictionary) -> void:
	for part: Node in work.node.get_children():
		part.queue_free()
	var middle := Vector2(work.cell)
	var size := lerpf(0.42, FULL_SIZE, work.share)
	for layer: Array in [[size, PIT_EDGE, 0.012], [size * 0.72, PIT_BOTTOM, 0.018]]:
		var pit: MeshInstance3D = tile.call(middle, layer[0], layer[1], layer[2])
		var bottom := StandardMaterial3D.new()
		bottom.albedo_color = layer[1]
		bottom.roughness = 1.0
		pit.material_override = bottom
		work.node.add_child(pit)
	var away: Vector2 = (middle - Vector2(work.from)).normalized()
	var material := _soil()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(work.cell)
	# Clods lie where the hero throws them. More of them come up as the pit grows.
	for index in ceili(lerpf(3.0, CLODS, work.share)):
		var clod := MeshInstance3D.new()
		clod.mesh = _clod_mesh()
		clod.material_override = material
		var spread := Vector2(rng.randfn(0.0, 0.11), rng.randfn(0.0, 0.17)).rotated(away.angle())
		var place := middle + away.orthogonal() * 0.64 + spread
		var bulk := rng.randf_range(0.045, 0.115)
		clod.position = ground.call(place) + Vector3.UP * maxf(0.0, 0.16 - spread.length() * 0.6) * work.share
		clod.rotation = Vector3(rng.randf(), rng.randf() * TAU, rng.randf())
		clod.scale = Vector3(1.0, 0.6, rng.randf_range(0.7, 1.0)) * bulk
		work.node.add_child(clod)

static func _clod_mesh() -> SphereMesh:
	if _clod == null:
		_clod = SphereMesh.new()
		_clod.radius = 1.0
		_clod.height = 2.0
		_clod.radial_segments = 7
		_clod.rings = 3
	return _clod

static func _soil() -> StandardMaterial3D:
	if _earth == null:
		_earth = StandardMaterial3D.new()
		_earth.albedo_color = SOIL
		# A game without a window keeps no pictures.
		var photo := GROUND_LAYERS.get_layer_data(EARTH_LAYER)
		if photo != null:
			_earth.albedo_texture = ImageTexture.create_from_image(photo)
		_earth.uv1_triplanar = true
		_earth.uv1_world_triplanar = true
		_earth.uv1_scale = Vector3.ONE * 1.3
		_earth.roughness = 1.0
	return _earth

## Every bite of the blade throws up some soil and is heard.
func advance() -> void:
	for id: String in _works:
		var work := _works[id]
		var before: float = work.time
		work.time = stroke.call(id)
		if before < SnowMotion.DIG_BITE and work.time >= SnowMotion.DIG_BITE:
			var middle := Vector2(work.cell)
			puff.call(ground.call(middle) + Vector3.UP * 0.05)
			sound.call("step-dirt", middle, 7.0)
