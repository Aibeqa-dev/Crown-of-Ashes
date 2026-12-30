extends Node3D
## The deck of a drawbridge on two chains. The node stands in the middle of the gate, and the bridge leads along its Z axis.

const PLANK := 0.24
const THICKNESS := 0.07
## The hinge stands in front of the gate posts, and the far end rests on the bank.
const HINGE := 0.44
const REST := 0.85
const LIFT := 0.05
const RAISED := deg_to_rad(86.0)
## Stop short of vertical so the raised planks clear the projecting gallery.
const GALLERY_RAISED := deg_to_rad(73.0)
const SWING_SECONDS := 1.5
const CHAIN_LINK := 0.09
## Where the chains hold the deck, counted from the hinge, and where they leave the gate as a share of its height.
const CHAIN_HOLD := 1.75
const CHAIN_TOP := 0.72
const OAK := Color(0.24, 0.185, 0.135)
const DARK := Color(0.13, 0.10, 0.075)
const IRON := Color(0.12, 0.12, 0.13)

var _deck := Node3D.new()
var _chains: Array[MultiMeshInstance3D] = []
var _anchor := Vector3.ZERO
var _hold := Vector3.ZERO
var _slope := 0.0
var _limit := RAISED
var _raised := 0.0
var _swing: Tween

## `near` and `far` are the heights of both banks over the node, `length` counts the cells to the far bank.
func setup(length: int, width: float, height: float, near: float, far: float, timber: Material, metal: Material, gallery := false) -> void:
	var reach := reach_of(length)
	_limit = GALLERY_RAISED if gallery else RAISED
	_slope = atan2(far - near, reach)
	_deck.position = Vector3(0.0, near + LIFT, HINGE)
	add_child(_deck)
	_build_deck(reach / cos(_slope), width, timber, metal)
	_anchor = Vector3(width * 0.5 - 0.12, height * CHAIN_TOP, HINGE if gallery else HINGE - 0.12)
	_hold = Vector3(width * 0.5 - 0.06, 0.03, minf(CHAIN_HOLD, reach - 0.2))
	for side: float in [-1.0, 1.0]:
		var chain := MultiMeshInstance3D.new()
		chain.multimesh = _links(_anchor.distance_to(_deck.position + _hold) + 1.0, metal)
		add_child(chain)
		_chains.append(chain)
	_pose(1.0)

static func reach_of(length: int) -> float:
	return length + REST - HINGE

func set_lowered(lowered: bool, animate: bool) -> void:
	if _swing != null:
		_swing.kill()
	var goal := 0.0 if lowered else 1.0
	if not animate:
		_pose(goal)
		return
	_swing = create_tween()
	_swing.tween_method(_pose, _raised, goal, SWING_SECONDS * absf(goal - _raised)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

## From 0, lying on the banks, to 1, standing in front of the gate.
func _pose(raised: float) -> void:
	_raised = raised
	_deck.rotation.x = -lerpf(_slope, _limit, raised)
	for index in _chains.size():
		var side := -1.0 if index == 0 else 1.0
		var mirror := Vector3(side, 1.0, 1.0)
		_stretch(_chains[index].multimesh, _anchor * mirror, _deck.transform * (_hold * mirror))

func _stretch(chain: MultiMesh, from: Vector3, to: Vector3) -> void:
	var count := clampi(roundi(from.distance_to(to) / CHAIN_LINK), 1, chain.instance_count)
	chain.visible_instance_count = count
	var along := (to - from).normalized()
	var aside := along.cross(Vector3.RIGHT).normalized()
	var basis := Basis(aside.cross(along), along, aside)
	for index in count:
		var turned := basis * Basis(Vector3.UP, PI * 0.5 * (index % 2))
		chain.set_instance_transform(index, Transform3D(turned, from.lerp(to, (index + 0.5) / count)))

static func _links(longest: float, metal: Material) -> MultiMesh:
	var link := TorusMesh.new()
	link.inner_radius = 0.018
	link.outer_radius = 0.036
	link.rings = 8
	link.ring_segments = 5
	# The ring lies in the XZ plane of the mesh. A link stands along the chain and is longer than it is wide.
	var tool := SurfaceTool.new()
	tool.append_from(link, 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3(0.8, 1.75, 1.0)), Vector3.ZERO))
	var mesh := tool.commit()
	var iron := metal.duplicate() as StandardMaterial3D if metal is StandardMaterial3D else StandardMaterial3D.new()
	iron.albedo_color = IRON
	iron.vertex_color_use_as_albedo = false
	mesh.surface_set_material(0, iron)
	var chain := MultiMesh.new()
	chain.transform_format = MultiMesh.TRANSFORM_3D
	chain.mesh = mesh
	chain.instance_count = ceili(longest / CHAIN_LINK)
	return chain

func _build_deck(reach: float, width: float, timber: Material, metal: Material) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([reach, width])
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := roundi(reach / PLANK)
	var step := reach / count
	for index in count:
		var tone := rng.randf_range(0.82, 1.12)
		var plank := Vector3(width - rng.randf_range(0.0, 0.07), THICKNESS, step * 0.94)
		_box(wood, Vector3(rng.randf_range(-0.02, 0.02), -THICKNESS * 0.5 + rng.randf_range(-0.006, 0.006), (index + 0.5) * step), plank, OAK * tone, rng.randf())
	# Two edge beams above the planks and three below them.
	for side: float in [-1.0, 1.0]:
		_box(wood, Vector3(side * (width * 0.5 - 0.05), 0.035, reach * 0.5), Vector3(0.09, 0.07, reach), DARK, rng.randf())
	for lane: float in [-0.36, 0.0, 0.36]:
		_box(wood, Vector3(width * lane, -THICKNESS - 0.05, reach * 0.5), Vector3(0.12, 0.10, reach - 0.1), DARK, rng.randf())
	_add_mesh(wood, timber)
	var iron := SurfaceTool.new()
	iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: float in [0.06, 0.5, 0.97]:
		_box(iron, Vector3(0.0, 0.006, reach * part), Vector3(width - 0.16, 0.014, 0.06), IRON, 0.0)
	_add_mesh(iron, metal)

func _add_mesh(tool: SurfaceTool, material: Material) -> void:
	tool.generate_tangents()
	var part := MeshInstance3D.new()
	part.mesh = tool.commit()
	part.mesh.surface_set_material(0, material)
	_deck.add_child(part)

## A box with the grain of the texture along its longest side.
static func _box(tool: SurfaceTool, center: Vector3, size: Vector3, color: Color, shift: float) -> void:
	var long := size.max_axis_index()
	for axis in 3:
		for sign: float in [-1.0, 1.0]:
			var normal := Vector3.ZERO
			normal[axis] = sign
			var u := long if long != axis else (axis + 1) % 3
			var v := 3 - axis - u
			var right := Vector3.ZERO
			var up := Vector3.ZERO
			right[u] = size[u] * 0.5
			up[v] = size[v] * 0.5
			if right.cross(up).dot(normal) < 0.0:
				up = -up
			var face := center + normal * size * 0.5
			var corners := [face - right - up, face - right + up, face + right + up, face + right - up]
			var marks := [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)]
			for index: int in [0, 1, 2, 0, 2, 3]:
				tool.set_normal(normal)
				tool.set_color(color)
				tool.set_uv(Vector2(marks[index].y * size[v] * 0.5 + shift, marks[index].x * size[u] * 0.5 + shift))
				tool.add_vertex(corners[index])
