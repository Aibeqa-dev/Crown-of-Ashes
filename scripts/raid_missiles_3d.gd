extends Node3D
## Arrows and torches of the raiders and bolts of the ballistas in the air. They follow the clock of the server, so everybody can step aside in time.

const Arrow = preload("res://scripts/arrow_flight_3d.gd")
const HeldItem = preload("res://scripts/held_item_3d.gd")
const START := 0.62
const HOUSE_HEIGHT := 0.95
## The top of a flight: a flat shot, a shot over a fence and a thrown torch.
const LIFT := {"flat": 0.22, "high": 1.75, "torch": 0.85, "bolt": 0.35}
## A bolt of a ballista is a spear and leaves from above.
const BOLT_SCALE := 2.3
const BOLT_START := 1.0
const SPIN := 11.0
const STUCK_SECONDS := 2.6
const TRAIL_SECONDS := 0.05

## Draws sparks at the place.
var trail: Callable
## Tells whether somebody stands at the point, so that the arrow stays in the body and not in the ground.
var is_taken: Callable
var _ground: Callable
var _flying := {}
var _stuck: Array[Dictionary] = []
var _now := 0.0

func setup(ground: Callable) -> void:
	name = "RaidMissiles"
	_ground = ground

func observe(missiles: Array, now: float) -> void:
	# Snapshots come unevenly, so the own clock runs on and only slowly gives way to theirs.
	_now = now if _flying.is_empty() or absf(now - _now) > 0.25 else lerpf(_now, now, 0.1)
	var seen := {}
	for missile: Dictionary in missiles:
		var id := str(missile.id)
		seen[id] = true
		if not _flying.has(id):
			_flying[id] = _create(missile)
	for id: String in _flying.keys():
		if not seen.has(id):
			_land(_flying[id])
			_flying.erase(id)
	_place()

func count() -> int:
	return _flying.size()

func _process(delta: float) -> void:
	_now += delta
	if not _flying.is_empty():
		_place()
	while not _stuck.is_empty() and _now >= float(_stuck[0].until):
		_stuck.pop_front().node.queue_free()

func _create(missile: Dictionary) -> Dictionary:
	var torch: bool = missile.kind == "torch"
	var node: Node3D
	if torch:
		node = HeldItem.torch()
		node.scale = Vector3.ONE * 0.62
	else:
		var shaft := MeshInstance3D.new()
		shaft.mesh = Arrow.arrow_mesh()
		shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node = shaft
		if missile.kind == "bolt":
			node.scale = Vector3.ONE * BOLT_SCALE
	add_child(node)
	return {"node": node, "torch": torch, "bolt": missile.kind == "bolt", "from": Vector2(missile.from[0], missile.from[1]), "to": Vector2(missile.to[0], missile.to[1]),
		"at": float(missile.at), "flight": maxf(0.05, float(missile.flight)), "puff_at": 0.0, "height": float(missile.get("height", 0.0)),
		"lift": LIFT.torch if torch else LIFT.bolt if missile.kind == "bolt" else (LIFT.high if missile.get("high", false) else LIFT.flat)}

func _spot(missile: Dictionary, share: float) -> Vector3:
	var start: Vector3 = _ground.call(missile.from) + Vector3.UP * ((BOLT_START if missile.bolt else START) + float(missile.height))
	var finish: Vector3 = _ground.call(missile.to) + Vector3.UP * (HOUSE_HEIGHT if missile.torch else 0.10)
	return start.lerp(finish, share) + Vector3.UP * float(missile.lift) * 4.0 * share * (1.0 - share)

func _place() -> void:
	for missile: Dictionary in _flying.values():
		var share := clampf(1.0 - (float(missile.at) - _now) / float(missile.flight), 0.0, 1.0)
		var node: Node3D = missile.node
		node.position = _spot(missile, share)
		if missile.torch:
			node.rotation = Vector3(share * SPIN, Vector2(missile.to - missile.from).angle_to(Vector2.DOWN), 0.0)
			if trail.is_valid() and _now >= float(missile.puff_at) and share < 1.0:
				missile.puff_at = _now + TRAIL_SECONDS
				trail.call(node.position)
		else:
			var heading := _spot(missile, minf(share, 0.98) + 0.02) - _spot(missile, minf(share, 0.98))
			if heading.length_squared() > 0.000001:
				node.basis = Basis.looking_at(heading, Vector3.UP if absf(heading.normalized().y) < 0.98 else Vector3.RIGHT, true)
				if missile.bolt:
					node.basis = node.basis.scaled_local(Vector3.ONE * BOLT_SCALE)

func _land(missile: Dictionary) -> void:
	var node: Node3D = missile.node
	if missile.torch or (is_taken.is_valid() and is_taken.call(missile.to)):
		node.queue_free()
		return
	node.position = _spot(missile, 1.0)
	_stuck.append({"node": node, "until": _now + STUCK_SECONDS})
