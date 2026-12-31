extends "res://scripts/fires_3d.gd"
## Shows burning tar and the enemies who run through it: flames, smoke, sparks and light.
## The server decides what burns, see trap_system.gd.

const Traps = preload("res://scripts/trap_system.gd")
const GROWTH_SECONDS := 0.7
const FADE_SECONDS := 2.5
const MOST_LIGHTS := 5
const SPARK_SECONDS := 0.09
## Place, width and height of every flame.
const TAR_FLAMES := [
	[Vector3(0.02, 0.0, 0.24), Vector2(0.62, 0.62)], [Vector3(-0.26, 0.0, 0.08), Vector2(0.58, 0.74)],
	[Vector3(0.27, 0.0, 0.04), Vector2(0.60, 0.82)], [Vector3(0.0, 0.0, -0.06), Vector2(0.74, 1.05)],
	[Vector3(-0.18, 0.0, -0.25), Vector2(0.56, 0.78)], [Vector3(0.22, 0.0, -0.26), Vector2(0.54, 0.70)],
]
const BODY_FLAMES := [
	[Vector3(0.04, 0.12, 0.10), Vector2(0.40, 0.52)], [Vector3(-0.12, 0.38, 0.05), Vector2(0.38, 0.58)],
	[Vector3(0.10, 0.52, 0.0), Vector2(0.36, 0.62)],
]

var _spark_in := 0.0
var _time := 0.0

func observe(frame: Dictionary, entities: Dictionary) -> void:
	var now := float(frame.get("game_time", 0.0))
	var seen := {}
	var buildings: Dictionary = frame.get("buildings", {})
	for id: String in buildings:
		var key := "buildings:" + id
		if buildings[id].has("alight") and now >= float(buildings[id].alight) and entities.has(key):
			_keep(key, entities[key].node, TAR_FLAMES, now - float(buildings[id].alight), Traps.TAR_SECONDS, seen)
	var bandits: Dictionary = frame.get("bandits", {})
	for id: String in bandits:
		var key := "bandits:" + id
		if bandits[id].get("ablaze", false) and entities.has(key):
			_keep(key, entities[key].node, BODY_FLAMES, 0.0, INF, seen)
	_forget(seen)

func advance(delta: float, focus: Vector2, wind: Vector2, effects: GroundFx) -> void:
	if _fires.is_empty():
		return
	_time += delta
	_spark_in -= delta
	var order: Array = _fires.values().filter(func(fire: Dictionary) -> bool: return is_instance_valid(fire.root))
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _place(a).distance_squared_to(focus) < _place(b).distance_squared_to(focus))
	for index in order.size():
		var fire: Dictionary = order[index]
		fire.age += delta
		var strength: float = smoothstep(0.0, GROWTH_SECONDS, fire.age) * (1.0 - 0.75 * smoothstep(fire.seconds - FADE_SECONDS, fire.seconds, fire.age))
		for flame: MeshInstance3D in fire.flames:
			flame.scale = flame.get_meta(&"size") * maxf(0.05, strength)
		var lamp: OmniLight3D = fire.lamp
		lamp.visible = index < (1 if _low else MOST_LIGHTS)
		var flicker := 0.0 if _reduced else 0.35 * sin(_time * 12.0 + index * 2.0) + 0.3 * sin(_time * 27.0 + index)
		lamp.light_energy = strength * (float(fire.glow) + flicker)
	if _spark_in <= 0.0 and not _low and not _reduced and not order.is_empty():
		_spark_in = SPARK_SECONDS
		var fire: Dictionary = order.pick_random()
		effects.puff(GroundFx.SPARK, fire.root.global_position + Vector3.UP * randf_range(0.2, 0.9), 3, Color("ff8a3c"), 0.3,
			Vector3(wind.x, 0.3, wind.y) * 3.5)

static func _place(fire: Dictionary) -> Vector2:
	var at: Vector3 = fire.root.global_position
	return Vector2(at.x, at.z)

func _keep(key: String, holder: Node3D, spots: Array, age: float, seconds: float, seen: Dictionary) -> void:
	var root := _light(key, "TrapFire", holder, spots, seen, true)
	if root == null:
		return
	var body := seconds == INF
	# Tar burns with thick black smoke.
	_hearths.smolder(root, Vector3(0.0, 0.8 if body else 0.55, 0.0), 0.7 if body else 1.7)
	_fires[key].merge({"lamp": _lamp(root, 2.6 if body else 4.2, 0.7 if body else 0.55, 0.15, 0.5), "age": maxf(0.0, age), "seconds": seconds,
		"glow": 0.9 if body else 2.1})
