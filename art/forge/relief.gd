extends SceneTree
## Renders models from art/ash/loot or art/ash/buildings into the 144 x 144 thumbnails of the inventory.
## Usage: godot --path . -s art/forge/relief.gd -- raw_chicken roast_chicken fried_eggs [--out=folder] [--light=1.0]

const HeldItem = preload("res://scripts/held_item_3d.gd")
const SIDE := 144

func _init() -> void:
	_render.call_deferred()

func _render() -> void:
	var out := "res://art/royal/relief"
	# Dark things such as iron and tar need more light in the menu.
	var light_share := 1.0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
		elif argument.begins_with("--light="):
			light_share = argument.trim_prefix("--light=").to_float()
	var view := SubViewport.new()
	view.size = Vector2i(SIDE, SIDE)
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("d5e3f0")
	world.environment.ambient_light_energy = 0.4 * light_share
	view.add_child(world)
	for spec: Array in [[Vector3(-48, -35, 0), Color("ffe1bc"), 1.15], [Vector3(-26, 145, 0), Color("d6edff"), 0.78]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = spec[0]
		light.light_color = spec[1]
		light.light_energy = spec[2] * light_share
		view.add_child(light)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.rotation_degrees = Vector3(-42, 28, 0)
	view.add_child(camera)
	for id in OS.get_cmdline_user_args():
		if id.begins_with("--"):
			continue
		var path := "res://art/ash/loot/%s.glb" % id
		for folder: String in ["buildings", "places", "tools"]:
			if not ResourceLoader.exists(path):
				path = "res://art/ash/%s/%s.glb" % [folder, id]
		var model: Node3D
		if id == "hand_torch":
			# The torch is shown burning.
			HeldItem.flame = ShaderMaterial.new()
			HeldItem.flame.shader = preload("res://art/nature/flame_clear.gdshader")
			HeldItem.flame.set_shader_parameter(&"fields", preload("res://art/valley_fields.png"))
			model = HeldItem.torch()
			model.get_node("Light").free()
		else:
			model = (load(path) as PackedScene).instantiate() as Node3D
		view.add_child(model)
		var seen := Rect2()
		for visual: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			for vertex in visual.mesh.get_faces():
				var point := camera.basis.inverse() * (visual.global_transform * vertex)
				seen = seen.expand(Vector2(point.x, point.y)) if seen.has_area() else Rect2(point.x, point.y, 0.001, 0.001)
		camera.size = maxf(seen.size.x, seen.size.y) * 1.12
		var middle := seen.get_center()
		camera.position = camera.basis * Vector3(middle.x, middle.y, 3.0)
		for _frame in 4:
			await process_frame
		var error := view.get_texture().get_image().save_png(ProjectSettings.globalize_path(out.path_join(id + ".png")))
		print("%s %s" % [id, error_string(error)])
		model.free()
	quit()
