extends Node3D
## Shows on the ground where the moves of raid leaders land, and what happens when they do.
## The server decides who is hurt. A mark only tells the player which circle to leave.

const SHADER = preload("res://art/ash/boss_mark.gdshader")
const GroundFx = preload("res://scripts/ground_fx_3d.gd")
const RINGS := 9
const SIDES := 40
const LIFT := 0.035
const BURST_SECONDS := 0.45
const TINTS := {"slam": Color("ff6a2c"), "leap": Color("e8262a"), "fire": Color("4df0b4"), "howl": Color("ffc94d"), "stone": Color("ff8a3c")}
const FLAMES := [Color("4df0b4"), Color("a8ffd8"), Color("2fae92")]

## Called with a strength from 0 to 1 and a place when the ground shakes.
var shaken: Callable

var _ground: Callable
var _fx: GroundFx
var _marks := {}
var _reduced := false
var _low := false

func setup(ground: Callable, fx: GroundFx) -> void:
	name = "BossMarks"
	_ground = ground
	_fx = fx

func preferences(low: bool, reduced: bool) -> void:
	_low = low
	_reduced = reduced

## `casts` holds the running moves by the id of their leader.
func observe(casts: Dictionary, now: float) -> void:
	var seen := {}
	for id: String in casts:
		var cast: Dictionary = casts[id]
		for index in cast.spots.size():
			var key := "%s:%s:%d" % [id, cast.at, index]
			seen[key] = true
			if not _marks.has(key):
				_marks[key] = _mark(cast, Vector2(cast.spots[index][0], cast.spots[index][1]))
			_marks[key].left = maxf(0.0, float(cast.at) - now)
	for key: String in _marks:
		var mark: Dictionary = _marks[key]
		if seen.has(key) or mark.burst > 0.0:
			continue
		# A move that vanishes long before its time was cut short by the fall of the leader.
		mark.burst = 0.001
		if mark.left < 0.35:
			_land(mark)
		else:
			mark.strength = 0.0

## A ring that spreads over the ground at once, for the skills of heroes.
func flash(spot: Vector2, radius: float, tint: Color, strength := 0.7) -> void:
	var key := "flash:%d" % Time.get_ticks_usec()
	var mark := _mark({"move": "", "radius": radius, "wind": 1.0}, spot)
	mark.paint.set_shader_parameter("tint", tint)
	mark.burst = 0.001
	mark.strength = strength
	_marks[key] = mark

func count() -> int:
	return _marks.size()

func _mark(cast: Dictionary, spot: Vector2) -> Dictionary:
	var paint := ShaderMaterial.new()
	paint.shader = SHADER
	paint.set_shader_parameter("tint", TINTS.get(cast.move, TINTS.slam))
	var node := MeshInstance3D.new()
	node.position = _ground.call(spot)
	node.mesh = _disc(spot, node.position, float(cast.radius))
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return {"node": node, "paint": paint, "move": cast.move, "spot": spot, "radius": float(cast.radius),
		"wind": maxf(0.1, float(cast.wind)), "left": 0.0, "burst": 0.0, "strength": 0.2 if cast.move == "howl" else 1.0}

func _disc(spot: Vector2, base: Vector3, radius: float) -> ArrayMesh:
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for ring in RINGS + 1:
		for side in SIDES:
			var share := float(ring) / RINGS
			var at: Vector3 = _ground.call(spot + Vector2.from_angle(TAU * side / SIDES) * radius * share)
			points.append(at - base + Vector3.UP * LIFT)
			uvs.append(Vector2(share, float(side) / SIDES))
			if ring < RINGS:
				var here := ring * SIDES + side
				var next := ring * SIDES + (side + 1) % SIDES
				indices.append_array([here, next, here + SIDES, next, next + SIDES, here + SIDES])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _land(mark: Dictionary) -> void:
	if _reduced:
		return
	var base: Vector3 = mark.node.position
	match str(mark.move):
		"slam", "stone":
			if shaken.is_valid():
				shaken.call(1.0, mark.spot)
			for step in 4 if _low else 12:
				var out := Vector2.from_angle(TAU * step / (4 if _low else 12))
				_fx.puff(GroundFx.DUST, _ground.call(mark.spot + out * mark.radius * 0.45) + Vector3.UP * 0.06, 3, Color("8f8068c0"), 0.2, Vector3(out.x, 0.25, out.y) * 1.7)
		"fire":
			if shaken.is_valid():
				shaken.call(0.35, mark.spot)
			for step in 6 if _low else 22:
				var out: Vector2 = Vector2.from_angle(step * 2.39996) * mark.radius * sqrt((step + 0.5) / 22.0) * 0.9
				_fx.puff(GroundFx.FLAME, _ground.call(mark.spot + out) + Vector3.UP * 0.08, 2, FLAMES[step % FLAMES.size()], 0.12)
			if not _low:
				var glow := OmniLight3D.new()
				glow.light_color = TINTS.fire
				glow.omni_range = mark.radius * 2.4
				glow.light_energy = 3.0
				glow.position = base + Vector3.UP * 0.7
				add_child(glow)
				var fade := glow.create_tween()
				fade.tween_property(glow, "light_energy", 0.0, 0.9)
				fade.tween_callback(glow.queue_free)

func _process(delta: float) -> void:
	for key: String in _marks.keys():
		var mark: Dictionary = _marks[key]
		if mark.burst > 0.0:
			mark.burst += delta / BURST_SECONDS
			if mark.burst >= 1.0:
				mark.node.queue_free()
				_marks.erase(key)
				continue
		else:
			mark.left = maxf(0.0, mark.left - delta)
		mark.paint.set_shader_parameter("progress", 1.0 - mark.left / mark.wind)
		mark.paint.set_shader_parameter("burst", mark.burst)
		mark.paint.set_shader_parameter("strength", mark.strength)
