extends SceneTree

const Scene = preload("res://World3D.tscn")
const World = preload("res://scripts/world_system.gd")

const HIDDEN := Vector2(-0.75, -1.02)
const CLEAR := Vector2(7.0, 8.0)

var view: Node3D
var viewport: SubViewport
var frame := {
	"game_time": 0.0, "calendar_time": 420.0,
	"players": {
		"local": {"x": CLEAR.x, "y": CLEAR.y},
		"other": {"x": HIDDEN.x, "y": HIDDEN.y},
	},
	"npcs": {"resident": {"x": HIDDEN.x, "y": HIDDEN.y, "role": "builder"}},
	"animals": {"pig": {"x": HIDDEN.x, "y": HIDDEN.y, "species": "pig"}},
	"buildings": {
		"house": {"type": "house", "x": 0, "y": 0, "progress": 100.0, "turns": 1},
		"side": {"type": "house", "x": -4, "y": 3, "progress": 100.0},
		"site": {"type": "house", "x": 3, "y": 0, "progress": 0.0},
	},
}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(960, 600)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	view = Scene.instantiate()
	viewport.add_child(view)
	view.setup(World.new(1848))
	view.set_process(false)
	view.snap_focus(Vector2.ZERO)
	view.zoom_by(2.8)
	view.set_snapshot(frame, "local")
	view._process(0.25)
	var house: Dictionary = view._entities["buildings:house"]
	var side: Dictionary = view._entities["buildings:side"]
	var mesh: MeshInstance3D = view._meshes(house.visual)[0]
	var other_mesh: MeshInstance3D = view._meshes(side.visual)[0]
	var original: BaseMaterial3D = mesh.get_active_material(0)
	var original_override := mesh.get_surface_override_material(0)
	if not check(house.fade != null and view._entities["buildings:site"].fade == null
			and mesh.get_active_material(0) == original,
			"only the local player can trigger completed building fade"):
		return
	# Leave the other actors in occlusion for the first assertion, then remove them
	# so the rendering comparison only samples the local player's model.
	frame.players.erase("other")
	frame.npcs.clear()
	frame.animals.clear()
	move_player(HIDDEN)
	var actor: Dictionary = view._entities["players:local"]
	var graphical := DisplayServer.get_name() != "headless"
	var opaque_pixels := 0
	if graphical:
		view._light.shadow_enabled = false
		actor.animation.pause()
		opaque_pixels = await actor_pixels(actor)

	view._process(0.10)
	var fading: BaseMaterial3D = mesh.get_active_material(0)
	if not check(fading != original and fading.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
			and fading.albedo_color.a > 0.30 and fading.albedo_color.a < 1.0,
			"a rotated house fades gradually with Compatibility material alpha"):
		return
	view._process(0.16)
	if not check(is_equal_approx(fading.albedo_color.a, 0.30)
			and other_mesh.get_active_material(0) == original and is_equal_approx(original.albedo_color.a, 1.0),
			"only the occluding house receives per-instance alpha"):
		return
	if graphical:
		actor.animation.pause()
		var faded_pixels := await actor_pixels(actor)
		if not check(faded_pixels > opaque_pixels + 25, "the local player is rendered through the house"):
			printerr("Player pixel change with opaque house: %d, faded house: %d" % [opaque_pixels, faded_pixels])
			return
		print("HOUSE_RENDER_OK Compatibility shows the player behind the faded house")
	frame.players.local.held_item = "axe"
	frame.players.local.swing = true
	view.set_snapshot(frame, "local")
	view._process(0.016)
	if not check(actor.animation.current_animation == &"Chop"
			and is_equal_approx(fading.albedo_color.a, 0.30), "the local player's action continues behind the house"):
		return
	move_player(Vector2(0.8, 1.04))
	view._process(0.18)
	var recovering: BaseMaterial3D = mesh.get_active_material(0)
	if not check(recovering.albedo_color.a > 0.30, "the house recovers when the player moves in front of it"):
		return
	view._process(0.30)
	if not check(mesh.get_surface_override_material(0) == original_override
			and mesh.get_active_material(0) == original, "the house restores its original material"):
		return
	print("HOUSE_VISIBILITY_OK obstruction, local player only, smooth fade and recovery, action continues, shared materials unchanged")
	quit(0)

func move_player(point: Vector2) -> void:
	frame.game_time += 0.16
	frame.players.local.x = point.x
	frame.players.local.y = point.y
	view.set_snapshot(frame, "local")

func actor_pixels(actor: Dictionary) -> int:
	var actor_node: Node3D = actor.node
	var center := Vector2i(view.camera.unproject_position(actor_node.position + Vector3.UP * 0.68).round())
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var visible := viewport.get_texture().get_image()
	actor.visual.hide()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var hidden := viewport.get_texture().get_image()
	actor.visual.show()
	var different := 0
	for y in range(center.y - 9, center.y + 10):
		for x in range(center.x - 9, center.x + 10):
			var difference := visible.get_pixel(x, y) - hidden.get_pixel(x, y)
			if absf(difference.r) + absf(difference.g) + absf(difference.b) > 0.08:
				different += 1
	return different

func check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("HOUSE_VISIBILITY_FAILED ", label)
		quit(1)
	return condition
