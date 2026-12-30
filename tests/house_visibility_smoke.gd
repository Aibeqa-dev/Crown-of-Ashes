extends SceneTree

const Scene = preload("res://World3D.tscn")
const World = preload("res://scripts/world_system.gd")
const Fade = preload("res://scripts/building_fade_3d.gd")
const Sim = preload("res://scripts/simulation.gd")
const Placement = preload("res://scripts/building_placement.gd")
const KEY := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

const HIDDEN := Vector2(-0.75, -1.02)
const CLEAR := Vector2(7.0, 8.0)

class ClearWorld extends World:
	func resource_at(_cell: Vector2i) -> String:
		return ""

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
		"home": {"type": "player_house", "x": 3, "y": -4, "width": 2, "height": 2, "progress": 100.0},
	},
}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if not verify_house_barriers():
		return
	viewport = SubViewport.new()
	viewport.size = Vector2i(960, 600)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	view = Scene.instantiate()
	viewport.add_child(view)
	view.setup(ClearWorld.new(1848))
	view.set_process(false)
	view.snap_focus(Vector2.ZERO)
	view.zoom_by(2.8)
	view.set_snapshot(frame, "local")
	view._process(0.25)
	var house: Dictionary = view._entities["buildings:house"]
	var side: Dictionary = view._entities["buildings:side"]
	var mesh: MeshInstance3D = view._meshes(house.visual)[0]
	var other_mesh: MeshInstance3D = view._meshes(side.visual)[0]
	var home: Node3D = view._entities["buildings:home"].visual
	if not check(is_equal_approx(model_height(house.visual), view._building_height("house", Vector2i.ONE))
			and is_equal_approx(model_height(home), view._building_height("player_house", Vector2i(2, 2)))
			and view._occupied.get(Vector2i(4, -3)) == "home"
			and not view._occupied.has(Vector2i(5, -3)), "both new house models keep their intended height and occupied plots"):
		return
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
			and fading.albedo_color.a > Fade.FADED_OPACITY and fading.albedo_color.a < 1.0,
			"a rotated house fades gradually with Compatibility material alpha"):
		return
	view._process(0.16)
	if not check(is_equal_approx(fading.albedo_color.a, Fade.FADED_OPACITY)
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
			and is_equal_approx(fading.albedo_color.a, Fade.FADED_OPACITY), "the local player's action continues behind the house"):
		return
	move_player(Vector2(0.8, 1.04))
	view._process(0.18)
	var recovering: BaseMaterial3D = mesh.get_active_material(0)
	if not check(recovering.albedo_color.a > Fade.FADED_OPACITY, "the house recovers when the player moves in front of it"):
		return
	view._process(0.30)
	if not check(mesh.get_surface_override_material(0) == original_override
			and mesh.get_active_material(0) == original, "the house restores its original material"):
		return
	if not verify_snow(house, side):
		return
	if not await verify_fence_visibility(graphical):
		return
	print("HOUSE_VISIBILITY_OK house and center collision, respawn, saved positions, local player only, smooth fade and recovery, action continues, shared materials unchanged")
	quit(0)

func verify_fence_visibility(graphical: bool) -> bool:
	frame.buildings = {
		"wall": {"type": "wood_fence", "x": 0, "y": 0, "progress": 100.0, "turns": 1},
		"side_wall": {"type": "wood_fence", "x": -4, "y": 3, "progress": 100.0, "turns": 1},
	}
	frame.players.local.x = CLEAR.x
	frame.players.local.y = CLEAR.y
	frame.players.other = {"name": "Worker", "x": -0.42, "y": -0.66, "held_item": "axe"}
	view.snap_focus(Vector2.ZERO)
	view.set_snapshot(frame, "local")
	var wall: Dictionary = view._entities["buildings:wall"]
	var remote: Dictionary = view._entities["players:other"]
	var mesh: MeshInstance3D = view._meshes(wall.visual)[0]
	var side: MeshInstance3D = view._meshes(view._entities["buildings:side_wall"].visual)[0]
	var original: Material = mesh.get_active_material(0)
	var side_original: Material = side.get_active_material(0)
	var opaque_pixels := 0
	if graphical:
		remote.animation.pause()
		opaque_pixels = await actor_pixels(remote)
	view._process(0.26)
	var fading: Material = mesh.get_active_material(0)
	if not check(fading != original and fading.albedo_color.a < 0.40 and side.get_active_material(0) == side_original,
			"only the fence hiding the other character fades"):
		return false
	if graphical:
		remote.animation.pause()
		var faded_pixels := await actor_pixels(remote)
		if not check(faded_pixels > opaque_pixels + 10, "OpenGL shows more of the other character through the fence"):
			return false
	frame.players.other.swing = true
	view.set_snapshot(frame, "local")
	view._process(0.016)
	if not check(remote.animation.current_animation == &"Chop", "the character can continue an action behind the faded fence"):
		return false
	frame.players.erase("other")
	view.set_snapshot(frame, "local")
	view._process(0.26)
	if not check(mesh.get_active_material(0) == original, "the fence becomes opaque again when the character leaves"):
		return false
	print("FENCE_VISIBILITY_OK other character, active animation, isolated material and opacity recovery")
	return true

func verify_house_barriers() -> bool:
	var sim := Sim.new()
	var save_path := "user://house-barriers-%d.json" % Time.get_ticks_usec()
	if not check(sim.open(1848, save_path).is_empty(), "open a temporary world"):
		return false
	var owner := sim.login(1, KEY, "Builder")
	var player: Dictionary = sim.data.players[owner]
	var spawn := Vector2i(player.spawn_x, player.spawn_y)
	var latest_cells: Array[Vector2i] = []
	for kind in ["house", "player_house", "settlement_center"]:
		var design: Resource = Sim.BUILDINGS[kind]
		var size := Placement.rotated_size(design.footprint, 1)
		var entry := Placement.rotated_offset(design.entrance, design.footprint, 1)
		var anchor := Vector2i.MAX
		for y in range(-12, 13):
			for x in range(-12, 13):
				var candidate := spawn + Vector2i(x, y)
				if sim.can_move(Vector2(candidate + entry)) and Placement.cells(candidate, size).all(
						func(cell: Vector2i) -> bool: return sim.can_move(Vector2(cell))):
					anchor = candidate
					break
			if anchor != Vector2i.MAX:
				break
		if not check(anchor != Vector2i.MAX, "find a clear plot for " + kind):
			return false
		var building_id := sim.next_id("b")
		var building := {"owner": owner, "type": kind, "x": anchor.x, "y": anchor.y, "turns": 1,
			"width": size.x, "height": size.y, "entry_dx": entry.x, "entry_dy": entry.y,
			"progress": 99.0, "hp": design.hit_points}
		sim.data.buildings[building_id] = building
		sim.index_building(building_id)
		latest_cells = Placement.building_cells(building)
		if not check(sim.can_move(Vector2(anchor)), "unfinished construction still allows movement"):
			return false
		building.progress = 100.0
		if not check(latest_cells.all(func(cell: Vector2i) -> bool: return not sim.can_move(Vector2(cell), true)),
				"the completed footprint blocks every cell of " + kind):
			return false
		var approach := anchor + entry
		var next := latest_cells[0]
		for cell in latest_cells:
			if cell.distance_squared_to(approach) < next.distance_squared_to(approach):
				next = cell
		var edge := Vector2(approach).lerp(Vector2(next), 0.4)
		player.x = edge.x
		player.y = edge.y
		sim.input_for(1, Vector2(next - approach).normalized(), false, false)
		sim.advance(0.1)
		if not check(Sim.position(player).is_equal_approx(edge), "movement stops at the outer wall of " + kind):
			return false
		sim.building_finished(building)
	# Worlds saved before the fix could contain a player inside the village center.
	player.x = latest_cells[0].x
	player.y = latest_cells[0].y
	if not check(sim.save() == OK, "save the old position inside the completed village center"):
		return false
	var restored := Sim.new()
	if not check(restored.open(1848, save_path).is_empty() and restored.login(1, KEY, "Builder") == owner,
			"reopen the same character"):
		return false
	var restored_player: Dictionary = restored.data.players[owner]
	if not check(restored.can_move(Sim.position(restored_player)), "log in outside the building"):
		return false
	restored.respawn(owner, restored_player)
	return check(restored.can_move(Sim.position(restored_player)), "respawn outside the village center")

## Snow lies on every building in winter, slides off a see-through one and melts by spring.
func verify_snow(house: Dictionary, side: Dictionary) -> bool:
	var lies := func(entity: Dictionary) -> bool: return view._meshes(entity.visual)[0].material_overlay != null
	frame.calendar_time = Sim.Calendar.YEAR_SECONDS - Sim.Calendar.DAY_SECONDS + 360.0
	move_player(HIDDEN)
	view._process(0.30)
	if not check(not lies.call(house) and lies.call(side), "snow covers the roofs but never hides the player"):
		return false
	move_player(CLEAR)
	view._process(0.30)
	if not check(lies.call(house), "snow returns when the house is solid again"):
		return false
	frame.calendar_time = Sim.Calendar.YEAR_SECONDS + 30.0
	move_player(CLEAR)
	view._process(0.30)
	return check(not lies.call(house) and not lies.call(side), "roofs are bare after the snow melts")

func move_player(point: Vector2) -> void:
	frame.game_time += 0.16
	frame.players.local.x = point.x
	frame.players.local.y = point.y
	view.set_snapshot(frame, "local")

func model_height(model: Node3D) -> float:
	var bounds := AABB()
	for mesh: MeshInstance3D in view._meshes(model):
		var part := mesh.global_transform * mesh.get_aabb()
		bounds = bounds.merge(part) if bounds.has_volume() else part
	return bounds.size.y

func actor_pixels(actor: Dictionary) -> int:
	var actor_node: Node3D = actor.node
	var center := Vector2i(view.camera.unproject_position(actor_node.position + Vector3.UP * 0.46).round())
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
