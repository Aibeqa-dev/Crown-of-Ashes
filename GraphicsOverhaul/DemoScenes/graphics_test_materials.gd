extends Node3D
## Every building surface as a sphere and a slab: the material of the game above, the experimental one below.
## Run Graphics_Test_Materials.tscn (F6 in the editor). Space wets the new row. Pictures: -- --out=/folder

const MaterialOverhaul = preload("res://GraphicsOverhaul/Materials/material_overhaul.gd")
const SKY_SHADER = preload("res://GraphicsOverhaul/Environment/overhaul_sky.gdshader")
## Kind, caption, paint like in the models, and a building that wears it.
const KINDS := [
	["timber", "Дерево", Color(0.42, 0.27, 0.16), "warehouse"], ["stone", "Камень", Color(0.50, 0.49, 0.47), "well"],
	["masonry", "Кладка", Color(0.55, 0.54, 0.52), "town_hall"], ["plaster", "Штукатурка", Color(0.82, 0.76, 0.64), "house"],
	["thatch", "Солома", Color(0.52, 0.42, 0.24), "house"], ["metal", "Железо", Color(0.46, 0.46, 0.48), "chest"],
]
const STEP := 2.3

## Only the part of the world view that the materials ask for.
class Stage extends Node3D:
	var weather := Sky3D.new()
	var _entities := {}
	class Sky3D extends Node3D:
		var wet := 0.0

var _stage := Stage.new()

func _ready() -> void:
	add_child(_stage)
	_stage.add_child(_stage.weather)
	_light()
	var materials := MaterialOverhaul.attach(_stage)
	if materials == null:
		printerr("GRAPHICS_TEST_FAILED needs Forward+")
		return
	for index in KINDS.size():
		var own := _game_material(KINDS[index][0], KINDS[index][3])
		var x := (index - (KINDS.size() - 1) * 0.5) * STEP
		_sample(Vector3(x, 1.35, 0.0), own, KINDS[index][2])
		_sample(Vector3(x, -1.35, 0.0), materials.material_for(own), KINDS[index][2])
		_caption(Vector3(x, 2.75, 0.0), KINDS[index][1], 44)
	_caption(Vector3(-7.9, 1.35, 0.0), "Как\nв игре", 38)
	_caption(Vector3(-7.9, -1.35, 0.0), "Новое", 38)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_shoot.call_deferred(argument.trim_prefix("--out="))

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		_stage.weather.wet = 1.0 - _stage.weather.wet

func _light() -> void:
	var material := ShaderMaterial.new()
	material.shader = SKY_SHADER
	var environment := Environment.new()
	environment.sky = Sky.new()
	environment.sky.sky_material = material
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("2b3033")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_white = 6.0
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.75, 0.75, 0.0)
	sun.light_color = Color("ffe9c9")
	sun.light_energy = 2.0
	sun.shadow_enabled = true
	add_child(sun)
	material.set_shader_parameter(&"sun_heading", sun.basis.z)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = 17.5
	camera.position = Vector3(-0.7, 0.35, 12.0)
	add_child(camera)

func _game_material(kind: String, building: String) -> Material:
	var model: Node = (load("res://art/ash/buildings/%s.glb" % building) as PackedScene).instantiate()
	var found: Material
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for surface in part.mesh.get_surface_count():
			var material := part.mesh.surface_get_material(surface)
			if material != null and material.resource_name == kind:
				found = material
	model.free()
	return found

func _sample(at: Vector3, material: Material, paint: Color) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 0.78
	sphere.height = 1.56
	var slab := BoxMesh.new()
	slab.size = Vector3(1.9, 0.28, 1.6)
	for part: Array in [[sphere, Vector3(0.0, 0.18, 0.0), Vector2(3.0, 1.5)], [slab, Vector3(0.0, -0.82, 0.0), Vector2(2.0, 1.4)]]:
		var visual := MeshInstance3D.new()
		visual.mesh = _painted(part[0], paint, part[2])
		visual.position = at + part[1]
		visual.set_surface_override_material(0, material)
		add_child(visual)

## The game materials take their color from the vertices.
func _painted(shape: PrimitiveMesh, paint: Color, tiles: Vector2) -> ArrayMesh:
	var arrays := shape.get_mesh_arrays()
	var colors := PackedColorArray()
	colors.resize(arrays[Mesh.ARRAY_VERTEX].size())
	colors.fill(paint.srgb_to_linear())
	arrays[Mesh.ARRAY_COLOR] = colors
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for index in uvs.size():
		uvs[index] *= tiles
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _caption(at: Vector3, text: String, size: int) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.0085
	label.position = at
	add_child(label)

func _shoot(out: String) -> void:
	DirAccess.make_dir_recursive_absolute(out)
	for state: Array in [["dry", 0.0], ["wet", 1.0]]:
		_stage.weather.wet = state[1]
		for _index in 12:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join("materials_%s.png" % state[0]))
	print("GRAPHICS_TEST_OK ", out)
	get_tree().quit()
