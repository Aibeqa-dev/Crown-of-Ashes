extends SceneTree
## Writes art/ash/loot/shorts.glb from the shorts that heroes wear. Import the project, then render the icon with relief.gd.
## Usage: godot --headless --path . -s art/forge/shorts.gd

const Avatar = preload("res://scripts/world_avatar_3d.gd")
const Shorts = preload("res://scripts/shorts_3d.gd")

func _initialize() -> void:
	var scene := Node3D.new()
	scene.name = "shorts"
	var body := MeshInstance3D.new()
	body.name = "Cloth"
	body.mesh = Shorts.on_the_ground(Avatar._body_source("bare_m")[0])
	var paint := StandardMaterial3D.new()
	paint.resource_name = "cloth"
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = (body.mesh.surface_get_material(0) as BaseMaterial3D).vertex_color_is_srgb
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 0.95
	body.mesh.surface_set_material(0, paint)
	scene.add_child(body)
	body.owner = scene
	var file := GLTFDocument.new()
	var state := GLTFState.new()
	var error := file.append_from_scene(scene, state)
	if error == OK:
		error = file.write_to_filesystem(state, ProjectSettings.globalize_path("res://art/ash/loot/shorts.glb"))
	print("shorts ", error_string(error))
	scene.free()
	quit(error)
