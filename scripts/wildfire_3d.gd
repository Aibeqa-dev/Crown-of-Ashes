extends RefCounted
## Shows which trees and houses burn: flames, smoke, sparks, light and leaves that char.
## The server decides what burns, see storm_system.gd.

const GroundFx = preload("res://scripts/ground_fx_3d.gd")
const CHARRED := &"charred"
const GROWTH_SECONDS := 7.0
const MOST_LIGHTS := 6
const SPARK_SECONDS := 0.16
const TREE_FLAMES := [
	[Vector3(0.12, 0.05, 0.22), Vector2(0.85, 1.05)], [Vector3(-0.34, 0.55, 0.30), Vector2(1.00, 1.45)],
	[Vector3(0.38, 0.75, 0.22), Vector2(1.05, 1.55)], [Vector3(-0.05, 1.05, 0.42), Vector2(1.20, 1.70)],
	[Vector3(-0.36, 1.30, -0.10), Vector2(1.00, 1.50)], [Vector3(0.30, 1.45, -0.20), Vector2(0.95, 1.45)],
	[Vector3(0.04, 1.75, 0.10), Vector2(0.85, 1.35)],
]

var _hearths: RefCounted
var _fires: Dictionary[String, Dictionary] = {}
var _low := false
var _reduced := false
var _spark_in := 0.0
var _time := 0.0

func setup(hearths: RefCounted) -> void:
	_hearths = hearths

func preferences(low: bool, reduced: bool) -> void:
	_low = low
	_reduced = reduced

func count() -> int:
	return _fires.size()

func observe(frame: Dictionary, resources: Dictionary, entities: Dictionary) -> void:
	var now := float(frame.get("game_time", 0.0))
	var seen := {}
	var deposits: Dictionary = frame.get("deposits", {})
	for key: String in deposits:
		if deposits[key] is Dictionary and deposits[key].has("burning"):
			var record: Dictionary = resources.get(Vector2i(int(deposits[key].x), int(deposits[key].y)), {})
			if not record.is_empty() and record.available:
				_keep(key, record.node, null, deposits[key], now, seen)
	var buildings: Dictionary = frame.get("buildings", {})
	for id: String in buildings:
		if buildings[id].has("burning") and entities.has("buildings:" + id):
			var entity: Dictionary = entities["buildings:" + id]
			_keep("buildings:" + id, entity.node, entity.extent, buildings[id], now, seen)
	for key: String in _fires.keys():
		if not seen.has(key):
			_quench(key)

func advance(delta: float, focus: Vector2, wind: Vector2, effects: GroundFx) -> void:
	if _fires.is_empty():
		return
	_time += delta
	_spark_in -= delta
	var order: Array = _fires.values()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.place.distance_squared_to(focus) < b.place.distance_squared_to(focus))
	for index in order.size():
		var fire: Dictionary = order[index]
		if not is_instance_valid(fire.root):
			continue
		fire.age += delta
		var grown := smoothstep(0.0, GROWTH_SECONDS, fire.age)
		for flame: MeshInstance3D in fire.flames:
			flame.scale = flame.get_meta(&"size") * maxf(0.05, grown)
		if fire.tree:
			char_model(fire.holder, 0.92 * smoothstep(3.0, maxf(6.0, fire.seconds), fire.age))
		var lamp: OmniLight3D = fire.lamp
		lamp.visible = index < (2 if _low else MOST_LIGHTS)
		lamp.light_energy = grown * (2.6 + 0.0 if _reduced else 2.6 + 0.5 * sin(_time * 11.0 + index * 2.0) + 0.4 * sin(_time * 23.0 + index))
	if _spark_in <= 0.0 and not _low and not _reduced:
		_spark_in = SPARK_SECONDS
		var fire: Dictionary = order.pick_random()
		if is_instance_valid(fire.root) and fire.age > 1.5:
			effects.puff(GroundFx.SPARK, fire.root.global_position + Vector3.UP * randf_range(0.7, 1.7), 4, Color("ff8a3c"), 0.35,
				Vector3(wind.x, 0.25, wind.y) * 4.5)

## Darkens the bark and thins the leaves of one tree, from 0 to 1.
static func char_model(model: Node3D, share: float) -> void:
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.name != &"Blaze" and part.name != &"Smoke":
			part.set_instance_shader_parameter(CHARRED, share)

func _keep(key: String, holder: Node3D, extent: Variant, record: Dictionary, now: float, seen: Dictionary) -> void:
	seen[key] = true
	var fire: Dictionary = _fires.get(key, {})
	if not fire.is_empty() and is_instance_valid(fire.root) and fire.holder == holder:
		return
	_quench(key)
	var root := Node3D.new()
	root.name = "Wildfire"
	holder.add_child(root)
	var flames: Array[MeshInstance3D] = []
	var spots: Array = TREE_FLAMES
	if extent is Vector3:
		spots = _roof_flames(extent)
	var top := Vector3.ZERO
	for index in spots.size():
		if _low and index % 2 == 1:
			continue
		var flame: MeshInstance3D = _hearths.blaze(root, spots[index][0], spots[index][1])
		flame.set_meta(&"size", flame.scale)
		flames.append(flame)
		top = top.max(spots[index][0])
	_hearths.smolder(root, Vector3(0.0, top.y * 0.6, 0.0), 2.0)
	_hearths.smolder(root, Vector3(0.12, top.y, 0.1), 2.6)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("ff8b3a")
	lamp.omni_range = 5.5
	lamp.omni_attenuation = 1.3
	lamp.position = Vector3(0.0, top.y * 0.6 + 0.3, 0.4)
	lamp.light_volumetric_fog_energy = 0.6
	root.add_child(lamp)
	_fires[key] = {"root": root, "holder": holder, "flames": flames, "lamp": lamp, "tree": not extent is Vector3,
		"age": maxf(0.0, now - float(record.burning)), "seconds": float(record.get("burns", 24.0)),
		"place": Vector2(holder.position.x, holder.position.z)}

func _quench(key: String) -> void:
	if not _fires.has(key):
		return
	var fire: Dictionary = _fires[key]
	if is_instance_valid(fire.root):
		fire.root.queue_free()
	_fires.erase(key)

static func _roof_flames(extent: Vector3) -> Array:
	var spots := []
	# The flames were drawn for a house of 1.8.
	var share := maxf(1.0, sqrt(extent.y / 1.8))
	for index in 9:
		var x := (index % 3 - 1) * 0.32
		var z := (index / 3 - 1) * 0.30
		# The roof falls away from the ridge.
		var high: float = extent.y * (0.92 - 0.75 * absf(z)) - 0.10
		spots.append([Vector3(x * extent.x, high, z * extent.z), Vector2(0.85, 0.95 + 0.22 * (index % 3)) * share])
	return spots
