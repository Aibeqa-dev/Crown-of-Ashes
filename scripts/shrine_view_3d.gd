extends Node3D
## The braziers and the spirits of the shrines. The server decides what burns and where the spirits fly, this only draws it.

const Places = preload("res://scripts/rare_places.gd")
const SpiritShader = preload("res://art/nature/spirit.gdshader")
const BOWL := 0.55
const FLAME := Vector2(0.46, 0.62)
const SPARK := Vector2(0.20, 0.24)
const FLIGHT_HEIGHT := 0.22
const LEAVE_SECONDS := 0.9
## The robe from the hem to the top of the hood: height, radius and how far it leans forward.
const ROBE := [
	Vector3(0.00, 0.34, -0.05), Vector3(0.18, 0.31, -0.03), Vector3(0.42, 0.25, 0.0), Vector3(0.68, 0.21, 0.02), Vector3(0.90, 0.24, 0.03),
	Vector3(1.02, 0.25, 0.03), Vector3(1.10, 0.15, 0.04), Vector3(1.17, 0.14, 0.05), Vector3(1.27, 0.17, 0.06), Vector3(1.37, 0.14, 0.04), Vector3(1.45, 0.05, -0.01),
]
const SIDES := 18

var _ground: Callable
var _hearths: RefCounted
var _brazier: Callable
var _shrines := {}
var _calm := false
var _dim := false
static var _robe: ArrayMesh
static var _eye: SphereMesh

## `hearths` draws the flames, `brazier` gives a new model.
func setup(ground: Callable, hearths: RefCounted, brazier: Callable) -> void:
	name = "Shrines"
	_ground = ground
	_hearths = hearths
	_brazier = brazier

func preferences(low: bool, calm: bool) -> void:
	_dim = low
	_calm = calm

## `is_known` tells whether a cell was explored and `is_seen` whether somebody sees it now.
func observe(shrines: Dictionary, camps: Dictionary, is_known: Callable, is_seen: Callable) -> void:
	for id: String in _shrines.keys():
		if not shrines.has(id):
			_shrines[id].node.queue_free()
			_shrines.erase(id)
	for id: String in shrines:
		if not camps.has(id):
			continue
		var state: Dictionary = shrines[id]
		if not _shrines.has(id):
			_shrines[id] = _build(camps[id])
		var shrine: Dictionary = _shrines[id]
		for index in shrine.fires.size():
			var fire: Dictionary = shrine.fires[index]
			var cell := Vector2i(Vector2(fire.at).round())
			fire.node.visible = is_known.call(cell)
			var kindling := float(state.kindling[index])
			fire.flame.visible = state.lit[index] or kindling > 0.0
			var size := FLAME if state.lit[index] else SPARK * (0.5 + kindling)
			fire.flame.scale = Vector3(size.x, size.y, size.x)
			fire.light.visible = state.lit[index] and not _dim
		_observe_spirits(shrine, state.spirits, is_seen)

func _observe_spirits(shrine: Dictionary, spirits: Dictionary, is_seen: Callable) -> void:
	for id: String in shrine.spirits.keys():
		if not spirits.has(id):
			# It has burned.
			_leave(shrine.spirits[id].node, shrine.spirits[id].paint)
			shrine.spirits.erase(id)
	for id: String in spirits:
		var record: Dictionary = spirits[id]
		var at := Vector2(float(record.x), float(record.y))
		if not shrine.spirits.has(id):
			shrine.spirits[id] = _raise(shrine.node, at, id)
		var spirit: Dictionary = shrine.spirits[id]
		if float(record.health) < float(spirit.health) - 0.001:
			spirit.burn_until = 0.45
		spirit.health = float(record.health)
		spirit.goal = at
		spirit.mood = str(record.mood)
		spirit.node.visible = is_seen.call(Vector2i(at.round()))

func count() -> int:
	var total := 0
	for shrine: Dictionary in _shrines.values():
		total += shrine.spirits.size()
	return total

func _build(camp: Dictionary) -> Dictionary:
	var holder := Node3D.new()
	add_child(holder)
	var fires: Array[Dictionary] = []
	for at in Places.braziers(camp):
		var node := Node3D.new()
		node.position = _ground.call(at)
		holder.add_child(node)
		node.add_child(_brazier.call())
		var light := OmniLight3D.new()
		light.position.y = BOWL + 0.35
		light.light_color = Color("ffad60")
		light.light_energy = 1.1
		light.omni_range = 4.2
		node.add_child(light)
		fires.append({"at": at, "node": node, "flame": _hearths.blaze(node, Vector3.UP * BOWL, FLAME), "light": light})
	return {"node": holder, "fires": fires, "spirits": {}}

func _raise(holder: Node3D, at: Vector2, id: String) -> Dictionary:
	var node := Node3D.new()
	node.position = _ground.call(at) + Vector3.UP * FLIGHT_HEIGHT
	holder.add_child(node)
	var paint := ShaderMaterial.new()
	paint.shader = SpiritShader
	paint.set_shader_parameter(&"phase", float(hash(id) % 100))
	paint.set_shader_parameter(&"pace", 0.0 if _calm else 1.0)
	var robe := MeshInstance3D.new()
	robe.mesh = robe_mesh()
	robe.material_override = paint
	robe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(robe)
	for side: float in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		eye.mesh = _eye_mesh()
		eye.position = Vector3(side * 0.055, 1.25, 0.20)
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(eye)
	return {"node": node, "paint": paint, "goal": at, "health": 1.0, "mood": "drift", "burn_until": 0.0, "burn": 0.0, "age": 0.0}

func _leave(node: Node3D, paint: ShaderMaterial) -> void:
	paint.set_shader_parameter(&"burn", 1.0)
	var tween := node.create_tween()
	tween.set_parallel()
	tween.tween_property(node, "position:y", node.position.y + 0.9, LEAVE_SECONDS)
	tween.tween_property(node, "scale", Vector3(0.35, 1.3, 0.35), LEAVE_SECONDS)
	tween.tween_method(func(value: float) -> void: paint.set_shader_parameter(&"strength", value), 1.0, 0.0, LEAVE_SECONDS)
	tween.chain().tween_callback(node.queue_free)

func _process(delta: float) -> void:
	for shrine: Dictionary in _shrines.values():
		for spirit: Dictionary in shrine.spirits.values():
			var node: Node3D = spirit.node
			var here := Vector2(node.position.x, node.position.z)
			var next: Vector2 = here.lerp(spirit.goal, 1.0 - exp(-7.0 * delta))
			spirit.age += delta
			var bob := 0.0 if _calm else sin(spirit.age * 2.3) * 0.07
			node.position = _ground.call(next) + Vector3.UP * (FLIGHT_HEIGHT + bob)
			var way: Vector2 = spirit.goal - here
			if way.length() > 0.05:
				node.rotation.y = lerp_angle(node.rotation.y, atan2(way.x, way.y), 1.0 - exp(-6.0 * delta))
			spirit.burn_until = maxf(0.0, float(spirit.burn_until) - delta)
			spirit.burn = move_toward(float(spirit.burn), 1.0 if spirit.burn_until > 0.0 else 0.0, delta * 4.0)
			spirit.paint.set_shader_parameter(&"burn", spirit.burn)
			spirit.paint.set_shader_parameter(&"strength", 0.55 + 0.45 * float(spirit.health))

static func robe_mesh() -> ArrayMesh:
	if _robe != null:
		return _robe
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring: Vector3 in ROBE:
		for side in SIDES:
			var angle := TAU * side / SIDES
			# The shoulders are wide and flat, the hem has folds.
			var fold := 1.0 + 0.16 * cos(angle * 5.0) * (1.0 - smoothstep(0.0, 0.8, ring.x))
			var broad := 1.22 if ring.x > 0.6 and ring.x < 1.08 else 1.0
			tool.add_vertex(Vector3(sin(angle) * ring.y * fold * broad, ring.x, cos(angle) * ring.y * fold + ring.z))
	for level in ROBE.size() - 1:
		for side in SIDES:
			var a := level * SIDES + side
			var b := level * SIDES + (side + 1) % SIDES
			for index: int in [a, a + SIDES, b, b, a + SIDES, b + SIDES]:
				tool.add_index(index)
	tool.generate_normals()
	_robe = tool.commit()
	return _robe

static func _eye_mesh() -> SphereMesh:
	if _eye == null:
		_eye = SphereMesh.new()
		_eye.radius = 0.022
		_eye.height = 0.044
		_eye.radial_segments = 8
		_eye.rings = 4
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.albedo_color = Color("f2ffff")
		_eye.material = paint
	return _eye
