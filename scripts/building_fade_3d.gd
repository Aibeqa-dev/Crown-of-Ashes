extends RefCounted

const FADED_OPACITY := 0.30
const FADE_SECONDS := 0.25
const BODY_HEIGHTS := [0.32, 0.68, 1.04]

var _meshes: Array[MeshInstance3D]
var _materials: Array[Dictionary] = []
var _opacity := 1.0
## Above 0 for what is see-through over the water, which would be drawn on top of it otherwise.
var _priority := 0

func _init(meshes: Array[MeshInstance3D], prepare := false, priority := 0) -> void:
	_meshes = meshes
	_priority = priority
	# Prepare the alpha variants while the building loads. Long walls can have
	# hundreds of segments, so they keep the lazy path.
	if prepare:
		_prepare_materials()

func obscures(player_position: Vector3, toward_camera: Vector3) -> bool:
	for mesh in _meshes:
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var local := mesh.global_transform.affine_inverse()
		var bounds := mesh.get_aabb()
		var triangles: TriangleMesh
		for height: float in BODY_HEIGHTS:
			var target := player_position + Vector3.UP * height
			var from := local * (target + toward_camera)
			var to := local * target
			if bounds.intersects_segment(from, to) == null:
				continue
			if triangles == null:
				triangles = mesh.mesh.generate_triangle_mesh()
			if triangles != null and not triangles.intersect_segment(from, to).is_empty():
				return true
	return false

func is_solid() -> bool:
	return _opacity == 1.0

func update(fade: bool, delta: float, immediate: bool) -> void:
	var goal := FADED_OPACITY if fade else 1.0
	var opacity := goal if immediate else move_toward(_opacity, goal, (1.0 - FADED_OPACITY) * delta / FADE_SECONDS)
	if opacity == _opacity:
		return
	if _opacity == 1.0:
		_install_fade_materials()
	_opacity = opacity
	for entry in _materials:
		var mesh: MeshInstance3D = entry.mesh
		if _opacity == 1.0:
			_set_material(mesh, entry.surface, entry.original)
			continue
		var material: BaseMaterial3D = entry.fading
		var color: Color = entry.color
		color.a *= _opacity
		material.albedo_color = color

func _prepare_materials() -> void:
	for mesh in _meshes:
		if mesh.mesh == null:
			continue
		if mesh.material_override != null:
			_prepare_material(mesh, -1, mesh.material_override, mesh.material_override)
		else:
			for surface in mesh.mesh.get_surface_count():
				_prepare_material(mesh, surface, mesh.get_active_material(surface), mesh.get_surface_override_material(surface))

func _install_fade_materials() -> void:
	if _materials.is_empty():
		_prepare_materials()
	for entry in _materials:
		_set_material(entry.mesh, entry.surface, entry.fading)

func _prepare_material(mesh: MeshInstance3D, surface: int, active: Material, original: Material) -> void:
	var fading: BaseMaterial3D
	if active is BaseMaterial3D:
		fading = active.duplicate() as BaseMaterial3D
	elif active == null:
		fading = StandardMaterial3D.new()
	else:
		return
	# Material alpha also works with Crown of Ashes' Compatibility renderer.
	fading.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Back faces would add a second layer of opacity over the player.
	fading.cull_mode = BaseMaterial3D.CULL_BACK
	fading.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	fading.render_priority += _priority
	_materials.append({"mesh": mesh, "surface": surface, "original": original, "fading": fading, "color": fading.albedo_color})

static func _set_material(mesh: MeshInstance3D, surface: int, material: Material) -> void:
	if surface == -1:
		mesh.material_override = material
	else:
		mesh.set_surface_override_material(surface, material)
