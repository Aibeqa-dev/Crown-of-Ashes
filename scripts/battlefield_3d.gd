extends Node3D
## Shows what a raid has left: craters, charred logs, broken spears, crows over the field, ash in the air and the graves.
## Everything of one kind is a single multimesh, see battle_traces.gd and wounded_guards.gd for what lies where.

const Tempers = preload("res://scripts/tempers.gd")
const Traces = preload("res://scripts/battle_traces.gd")
const Rampart = preload("res://scripts/rampart_mesh_3d.gd")
const BirdFlock = preload("res://scripts/bird_flock_3d.gd")
const TrenchWorks = preload("res://scripts/trench_works_3d.gd")
const Plumage = preload("res://art/nature/birds.gdshader")
const Log = preload("res://art/ash/nature/fallen_log.glb")
const Spear = preload("res://art/ash/tools/spear.glb")

const SOIL := Color("8a7460")
const SCORCHED := Color("3a322b")
const SOOT := Color("2a2623")
const BLUNT := Color("8f8474")
const POST := Color("7c6a55")
const LOGS_EACH := 3
## Crows come to a field with so many traces and turn slowly above its middle.
const FIELD := 5
const CROWS := 6
const CROW_HEIGHT := 6.5
const CROW_TURN := 0.42
const CAW_PAUSE := Vector2(22.0, 45.0)
const CAW_DB := -7.0
const ASH := 170
const ASH_LOW := 50
const ASH_HEIGHT := 2.6
const ASH_REACH := 13.0
## How much ash flies over cold ruins, against a burning house.
const COLD_ASH := 0.3
## Candles by the grave: x and z from the cross, y is the height.
const CANDLES := [Vector3(0.42, 0.24, 0.05), Vector3(0.50, 0.16, 0.24), Vector3(0.36, 0.13, 0.30)]
const NAME_REACH := 2.6
const NAME_HEIGHT := 1.35
const NAME_COLOR := Color("d8cfbd")

## Called as caw.call(cue, place, gain_db, kind).
var caw: Callable
var caw_kind := 0
var language := "ru"
var _ground: Callable
var _fires: Dictionary
var _layers: Dictionary[int, MultiMeshInstance3D] = {}
var _mounds: MultiMeshInstance3D
var _crows: MultiMeshInstance3D
var _ash: CPUParticles3D
var _name: Label3D
var _traces := PackedInt32Array()
var _graves: Array = []
var _revision := -1
var _peaceful := true
var _hero := Vector2.INF
var _burnt: Array[Vector2] = []
var _candles: Node3D
## Puts a flame of this size at a point of the node.
var blaze: Callable
var _middle := Vector2.INF
var _caw_in := 10.0
var _ash_in := 0.0
var _low := false
var _calm := false
var _rng := RandomNumberGenerator.new()

## fires: what burns right now, see wildfire_3d.gd. label: an empty nameplate.
func setup(ground: Callable, fires: Dictionary, label: Label3D) -> void:
	name = "Battlefield"
	_ground = ground
	_fires = fires
	_rng.randomize()
	_name = label
	_name.hide()
	add_child(_name)
	_layers[Traces.CRATER] = _layer(_crater())
	_layers[Traces.LOGS] = _layer(_first_mesh(Log), _tinted(Log, SOOT))
	_layers[Traces.SPEAR] = _layer(_first_mesh(Spear), _tinted(Spear, BLUNT))
	_mounds = _layer(_grave())
	var paint := ShaderMaterial.new()
	paint.shader = Plumage
	_crows = _layer(BirdFlock._bird(paint), null, true)
	_crows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crows.hide()
	_ash = _flakes()
	add_child(_ash)

func preferences(low: bool, calm: bool) -> void:
	_low = low
	_calm = calm
	_ash.amount = ASH_LOW if low else ASH

## The holes of the stones, for the terrain to dig.
static func pits(frame: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var traces: PackedInt32Array = frame.get("traces", PackedInt32Array())
	for index in range(0, traces.size(), Traces.FIELDS):
		if traces[index] == Traces.CRATER:
			cells.append(Vector2i(_place(traces, index).round()))
	return cells

func observe(frame: Dictionary, own_id: String, revision: int) -> void:
	_peaceful = frame.get("raid", {}).get("state") != "active"
	var hero: Dictionary = frame.get("players", {}).get(own_id, {})
	_hero = Vector2.INF if hero.is_empty() else Vector2(hero.x, hero.y)
	var traces: PackedInt32Array = frame.get("traces", PackedInt32Array())
	var graves: Array = frame.get("graves", [])
	if traces != _traces or graves != _graves or revision != _revision:
		_traces = traces
		_graves = graves
		_revision = revision
		_lay_out()
	_name_nearest()

func advance(delta: float, day: float, focus: Vector2, wind: Vector2) -> void:
	_circle(delta, day)
	_ash_in -= delta
	if _ash_in <= 0.0:
		_ash_in = 0.5
		_drift(focus, wind)
	if _ash.emitting:
		_ash.position = _ground.call(focus) + Vector3.UP * ASH_HEIGHT

## One of everything that a raid leaves, for the driver to build the shaders before the raid.
func samples() -> Array[MultiMeshInstance3D]:
	var list: Array[MultiMeshInstance3D] = []
	for layer: MultiMeshInstance3D in _layers.values() + [_mounds, _crows]:
		var one := layer.duplicate() as MultiMeshInstance3D
		one.multimesh = layer.multimesh.duplicate()
		one.multimesh.instance_count = 1
		one.multimesh.visible_instance_count = 1
		# A new instance has no size at all until it gets a place, and then nobody draws it.
		one.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
		one.show()
		# Under the ground it is out of the picture, see _rehearse_occlusion in view_rehearsal.gd.
		RenderingServer.instance_set_ignore_culling(one.get_instance(), true)
		list.append(one)
	return list

func light_candles(graves: Array) -> void:
	if is_instance_valid(_candles):
		_candles.queue_free()
	_candles = Node3D.new()
	add_child(_candles)
	for grave: Dictionary in graves:
		var foot: Vector3 = _ground.call(Vector2(grave.x, grave.y))
		for spot: Vector3 in CANDLES:
			var wax := MeshInstance3D.new()
			wax.mesh = CylinderMesh.new()
			wax.mesh.top_radius = 0.028
			wax.mesh.bottom_radius = 0.034
			wax.mesh.height = spot.y
			wax.material_override = StandardMaterial3D.new()
			wax.material_override.albedo_color = Color("c9ab72")
			wax.position = foot + Vector3(spot.x, spot.y * 0.5, spot.z)
			_candles.add_child(wax)
			blaze.call(_candles, foot + Vector3(spot.x, spot.y + 0.06, spot.z), Vector2(0.10, 0.17))
		var lamp := OmniLight3D.new()
		lamp.light_color = Color("ffab5e")
		lamp.light_energy = 3.2
		lamp.omni_range = 2.8
		lamp.position = foot + Vector3(0.45, 0.55, 0.55)
		_candles.add_child(lamp)

func _lay_out() -> void:
	var places: Dictionary[int, Array] = {Traces.CRATER: [], Traces.LOGS: [], Traces.SPEAR: []}
	_burnt.clear()
	var middle := Vector2.ZERO
	for index in range(0, _traces.size(), Traces.FIELDS):
		var at := _place(_traces, index)
		var kind := _traces[index]
		middle += at
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([at, kind])
		match kind:
			Traces.CRATER:
				var cell := Vector2(at.round())
				places[kind].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), _level(cell)))
			Traces.LOGS:
				_burnt.append(at)
				for _log in LOGS_EACH:
					var spot := at + Vector2(rng.randf_range(-0.45, 0.45), rng.randf_range(-0.45, 0.45))
					var lie := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf_range(-0.16, 0.16))).scaled_local(Vector3(rng.randf_range(0.28, 0.6), 1.15, 1.15))
					places[kind].append(Transform3D(lie, _ground.call(spot) + Vector3.UP * 0.09))
			Traces.SPEAR:
				# Every second spear stands in the ground, the others lie.
				var stands := rng.randf() < 0.5
				var lean := rng.randf_range(0.35, 0.75) if stands else PI * 0.5 - 0.04
				var turn := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, lean)
				var length := rng.randf_range(0.5, 0.75)
				places[kind].append(Transform3D(turn.scaled_local(Vector3(1.0, length, 1.0)), _ground.call(at) + Vector3.UP * (0.42 * length * 2.0 * cos(lean) + 0.05)))
	for kind: int in places:
		_fill(_layers[kind], places[kind])
	var count := _traces.size() / Traces.FIELDS
	_middle = middle / count if count >= FIELD else Vector2.INF
	var mounds := []
	for grave: Dictionary in _graves:
		mounds.append(Transform3D(Basis(Vector3.UP, 0.08 * sin(float(grave.x) * 3.0 + float(grave.y))), _ground.call(Vector2(grave.x, grave.y))))
	_fill(_mounds, mounds)

static func _fill(layer: MultiMeshInstance3D, places: Array) -> void:
	layer.visible = not places.is_empty()
	if layer.multimesh.instance_count < places.size():
		layer.multimesh.instance_count = places.size()
	layer.multimesh.visible_instance_count = places.size()
	for index in places.size():
		layer.multimesh.set_instance_transform(index, places[index])

func _circle(delta: float, day: float) -> void:
	var fly := _peaceful and _middle != Vector2.INF and day > 0.35
	if fly != _crows.visible:
		_crows.visible = fly
		if fly:
			_scatter_crows()
	if not fly:
		return
	if not _calm:
		_crows.rotation.y -= CROW_TURN * delta
	_caw_in -= delta
	if _caw_in <= 0.0:
		_caw_in = _rng.randf_range(CAW_PAUSE.x, CAW_PAUSE.y)
		caw.call(BirdFlock.CAW_CUE, _middle, CAW_DB, caw_kind)

func _scatter_crows() -> void:
	_crows.position = _ground.call(_middle)
	_crows.multimesh.instance_count = CROWS
	for index in CROWS:
		var turn := TAU * index / CROWS + _rng.randf_range(-0.4, 0.4)
		var reach := _rng.randf_range(2.6, 5.5)
		var bank := Basis(Vector3.UP, turn) * Basis(Vector3.BACK, -0.28)
		_crows.multimesh.set_instance_transform(index, Transform3D(bank.scaled(Vector3.ONE * 0.85),
			Vector3(cos(-turn) * reach, CROW_HEIGHT + _rng.randf_range(-1.2, 1.2), sin(-turn) * reach)))
		_crows.multimesh.set_instance_custom_data(index, Color(_rng.randf() * TAU, _rng.randf_range(6.0, 8.0), _rng.randf() * TAU))

## Ash flies near a fire, and a little of it still over the ruins.
func _drift(focus: Vector2, wind: Vector2) -> void:
	var share := 0.0
	for fire: Dictionary in _fires.values():
		if fire.place.distance_to(focus) < ASH_REACH:
			share = 1.0
	if share == 0.0 and _burnt.any(func(at: Vector2) -> bool: return at.distance_to(focus) < ASH_REACH):
		share = COLD_ASH
	_ash.emitting = share > 0.0 and not _calm
	if not _ash.emitting:
		return
	_ash.color = Color(1.0, 1.0, 1.0, share)
	_ash.direction = Vector3(wind.x, -0.12, wind.y)
	_ash.initial_velocity_min = 0.15 + 1.2 * wind.length()
	_ash.initial_velocity_max = 0.45 + 2.6 * wind.length()

func _name_nearest() -> void:
	var nearest := NAME_REACH
	_name.hide()
	for grave: Dictionary in _graves:
		var at := Vector2(grave.x, grave.y)
		if at.distance_to(_hero) < nearest:
			nearest = at.distance_to(_hero)
			var epitaph := Tempers.epitaph(grave.get("temper", ""), language)
			_name.text = "%s" % grave.name + ("" if epitaph.is_empty() else "\n" + epitaph)
			_name.position = _ground.call(at) + Vector3.UP * NAME_HEIGHT
			_name.show()

func _level(at: Vector2) -> Vector3:
	# The hole itself is deeper, so the rim takes its height from around it.
	var high := 0.0
	for side: Vector2 in [Vector2(0.7, 0.0), Vector2(-0.7, 0.0), Vector2(0.0, 0.7), Vector2(0.0, -0.7)]:
		high += _ground.call(at + side).y * 0.25
	return Vector3(at.x, high, at.y)

static func _place(traces: PackedInt32Array, index: int) -> Vector2:
	return Vector2(traces[index + 1], traces[index + 2]) / Traces.PRECISION

func _layer(mesh: Mesh, paint: Material = null, custom := false) -> MultiMeshInstance3D:
	var layer := MultiMeshInstance3D.new()
	layer.multimesh = MultiMesh.new()
	layer.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	layer.multimesh.use_custom_data = custom
	layer.multimesh.mesh = mesh
	layer.material_override = paint
	layer.hide()
	add_child(layer)
	return layer

static func _first_mesh(scene: PackedScene) -> Mesh:
	var model := scene.instantiate()
	var mesh: Mesh = model.find_children("*", "MeshInstance3D", true, false)[0].mesh
	model.free()
	return mesh

static func _tinted(scene: PackedScene, tint: Color) -> Material:
	var source := _first_mesh(scene).surface_get_material(0)
	var paint: StandardMaterial3D = source.duplicate() if source is StandardMaterial3D else StandardMaterial3D.new()
	paint.albedo_color = tint
	paint.roughness = 1.0
	paint.metallic = 0.0
	return paint

## Thrown earth around the hole and soot that fades into the grass.
static func _crater() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# Distance from the middle, height, paint and how much of it covers the ground.
	var rings := [[0.0, -0.16, SCORCHED, 1.0], [0.24, -0.12, SCORCHED, 1.0], [0.42, 0.04, SCORCHED, 1.0], [0.56, 0.13, SOIL, 1.0],
		[0.74, 0.07, SOIL, 0.95], [0.98, 0.045, SCORCHED, 0.55], [1.35, 0.03, SCORCHED, 0.0]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 26
	for ring: Array in rings:
		for side in SIDES:
			var turn := TAU * side / SIDES
			var reach := float(ring[0]) * rng.randf_range(0.82, 1.18)
			var shade := (ring[2] as Color).darkened(rng.randf_range(0.0, 0.35)).srgb_to_linear()
			shade.a = ring[3]
			st.set_color(shade)
			st.add_vertex(Vector3(cos(turn) * reach, float(ring[1]) * rng.randf_range(0.55, 1.45), sin(turn) * reach))
	for ring in rings.size() - 1:
		for side in SIDES:
			var a := ring * SIDES + side
			var b := ring * SIDES + (side + 1) % SIDES
			for index: int in [a, a + SIDES, b, b, a + SIDES, b + SIDES]:
				st.add_index(index)
	st.generate_normals()
	var earth := _earth()
	earth.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	st.set_material(earth)
	return st.commit()

static func _earth() -> StandardMaterial3D:
	var earth := TrenchWorks._soil().duplicate() as StandardMaterial3D
	earth.albedo_color = Color.WHITE
	earth.vertex_color_use_as_albedo = true
	return earth

## A mound of earth and a plain wooden marker with a small roof over the name.
static func _grave() -> ArrayMesh:
	var earth := SurfaceTool.new()
	earth.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	const ALONG := 7
	const ACROSS := 6
	for row in ALONG:
		for column in ACROSS:
			var u := float(row) / (ALONG - 1) * 2.0 - 1.0
			var v := float(column) / (ACROSS - 1) * 2.0 - 1.0
			var high := 0.27 * sqrt(maxf(0.0, 1.0 - u * u * u * u)) * sqrt(maxf(0.0, 1.0 - v * v)) * rng.randf_range(0.8, 1.15) - 0.03
			earth.set_color(SOIL.lightened(rng.randf_range(0.0, 0.14)).srgb_to_linear())
			earth.add_vertex(Vector3(v * 0.29, high, 0.42 + u * 0.55))
	for row in ALONG - 1:
		for column in ACROSS - 1:
			var a := row * ACROSS + column
			for index: int in [a, a + 1, a + ACROSS, a + 1, a + ACROSS + 1, a + ACROSS]:
				earth.add_index(index)
	earth.generate_normals()
	earth.set_material(_earth())
	var mesh := earth.commit()
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	Rampart.block(wood, Vector3(0.0, 0.42, -0.2), Vector3(0.10, 0.92, 0.08), POST)
	Rampart.block(wood, Vector3(0.0, 0.60, -0.15), Vector3(0.40, 0.15, 0.04), POST.lightened(0.1))
	for side: float in [-1.0, 1.0]:
		Rampart.block(wood, Vector3(side * 0.12, 0.88, -0.18), Vector3(0.30, 0.04, 0.20), POST.darkened(0.2), Basis(Vector3.BACK, -side * 0.62))
	wood.generate_tangents()
	wood.set_material(Rampart.material(false))
	return wood.commit(mesh)

func _flakes() -> CPUParticles3D:
	var flakes := CPUParticles3D.new()
	flakes.name = "Ash"
	flakes.emitting = false
	flakes.amount = ASH
	flakes.lifetime = 6.0
	flakes.preprocess = 3.0
	flakes.randomness = 0.7
	flakes.local_coords = false
	flakes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flakes.emission_box_extents = Vector3(11.0, 2.4, 9.0)
	flakes.spread = 40.0
	flakes.gravity = Vector3(0.0, -0.10, 0.0)
	flakes.angle_max = 360.0
	flakes.angular_velocity_min = -90.0
	flakes.angular_velocity_max = 90.0
	flakes.scale_amount_min = 0.5
	flakes.scale_amount_max = 1.3
	flakes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("aca69d")
	paint.vertex_color_use_as_albedo = true
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	paint.billboard_keep_scale = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 1.0
	var flake := QuadMesh.new()
	flake.size = Vector2(0.075, 0.05)
	flake.material = paint
	flakes.mesh = flake
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.15, 0.8, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color(0.7, 0.7, 0.7), Color(0.7, 0.7, 0.7, 0)])
	flakes.color_ramp = fade
	return flakes
