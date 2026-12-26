extends Node3D
## Stones of the catapults in the air. The flight follows the clock of the server, so everybody sees the same stone land.

const HEIGHT := 5.2
const START := 0.9
## In the air the stone is drawn larger than on the catapult, or nobody finds it from the height of the camera.
const SIZE := Vector2(1.35, 3.0)
const GROWTH_SHARE := 0.2
const TRAIL_SECONDS := 0.045
const MESH_PATH := "res://art/ash/siege/catapult.glb"

## Draws a puff of dust at the place.
var trail: Callable
var _ground: Callable
var _stones := {}
var _mesh: Mesh
var _now := 0.0

func setup(ground: Callable) -> void:
	name = "SiegeStones"
	_ground = ground

func observe(stones: Array, now: float) -> void:
	# Snapshots come unevenly, so the own clock runs on and only slowly gives way to theirs.
	_now = now if _stones.is_empty() or absf(now - _now) > 0.25 else lerpf(_now, now, 0.1)
	var seen := {}
	for stone: Dictionary in stones:
		var id := str(stone.id)
		seen[id] = true
		if not _stones.has(id):
			var node := MeshInstance3D.new()
			node.mesh = _shape()
			add_child(node)
			_stones[id] = {"node": node, "from": Vector2(stone.from[0], stone.from[1]), "to": Vector2(stone.spots[0][0], stone.spots[0][1]),
				"at": float(stone.at), "wind": float(stone.wind), "puff_at": 0.0}
	for id: String in _stones.keys():
		if not seen.has(id):
			_stones[id].node.queue_free()
			_stones.erase(id)
	_place()

func count() -> int:
	return _stones.size()

func _process(delta: float) -> void:
	_now += delta
	if not _stones.is_empty():
		_place()

func _place() -> void:
	for stone: Dictionary in _stones.values():
		var share := clampf(1.0 - (float(stone.at) - _now) / float(stone.wind), 0.0, 1.0)
		var start: Vector3 = _ground.call(stone.from) + Vector3.UP * START
		var finish: Vector3 = _ground.call(stone.to)
		var node: MeshInstance3D = stone.node
		node.position = start.lerp(finish, share) + Vector3.UP * HEIGHT * 4.0 * share * (1.0 - share)
		node.rotation = Vector3(share * 9.0, share * 4.0, 0.0)
		node.scale = Vector3.ONE * lerpf(SIZE.x, SIZE.y, minf(share / GROWTH_SHARE, 1.0))
		if trail.is_valid() and _now >= float(stone.puff_at) and share < 1.0:
			stone.puff_at = _now + TRAIL_SECONDS
			trail.call(node.position)

func _shape() -> Mesh:
	if _mesh == null:
		var model := (load(MESH_PATH) as PackedScene).instantiate()
		_mesh = (model.find_child("Stone", true, false) as MeshInstance3D).mesh
		model.free()
	return _mesh
