extends SceneTree

const Fog = preload("res://scripts/fog_of_war_manager.gd")
const Sim = preload("res://scripts/simulation.gd")
const World = preload("res://scripts/world_system.gd")
const HUD = preload("res://scripts/game_ui.gd")
const Terrain = preload("res://scripts/world_terrain_3d.gd")
const AREA := Rect2i(-32, -32, 64, 64)
const SIGHT_RADIUS := 9
const HIDDEN := Vector2i(42, 0)
const MEMORY := Vector2i(17, 0)
const UNKNOWN := Vector2i(-17, 0)
var save_path := "user://fog-smoke-%d.json" % Time.get_ticks_usec()

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if not verify_saved_exploration():
		return
	if not verify_legacy_coordinates():
		return
	if not verify_soft_edge():
		return
	if not await verify_rendering():
		return
	print("FOG_OF_WAR_OK independent exploration, allied sight, server filtering, save reload, legacy chunks, shared world and map mask")
	quit(0)

func verify_saved_exploration() -> bool:
	var sim := Sim.new()
	if not check(sim.open(1848, save_path).is_empty(), "open a new world with no fog data"):
		return false
	var owner := sim.login(1, "fog-first", "Разведчик")
	var guest := sim.login(2, "fog-second", "Второй игрок")
	stand(sim.data.players[owner], Vector2i.ZERO)
	stand(sim.data.players[guest], HIDDEN)
	sim.data.bandits.hidden = {"x": HIDDEN.x, "y": HIDDEN.y, "health": 90.0, "max_health": 90.0, "state": "idle"}
	sim.refresh_spatial()
	var fog := Fog.new()
	var guest_fog := Fog.new()
	var first := sim.snapshot(owner)
	var second := sim.snapshot(guest)
	fog.apply_snapshot(first.fog)
	guest_fog.apply_snapshot(second.fog)
	if not check(fog.is_visible(Vector2i.ZERO) and not fog.is_explored(HIDDEN)
			and not first.bandits.has("hidden") and not first.players.has(guest)
			and guest_fog.is_visible(HIDDEN) and second.bandits.has("hidden"),
			"unexplored ground and enemy are hidden from one player and visible to the other"):
		return false

	sim.data.npcs.scout = {"owner": sim.settlement_owner(owner), "x": HIDDEN.x - 3, "y": HIDDEN.y, "delivered": 0, "health": 100.0}
	sim.refresh_spatial()
	var scouted := sim.snapshot(owner)
	fog.apply_snapshot(scouted.fog)
	if not check(fog.is_visible(HIDDEN) and scouted.bandits.has("hidden") and scouted.players.has(guest),
			"an allied resident reveals a remote enemy for their owner"):
		return false
	sim.data.npcs.scout.job_status = "sheltered"
	stand(sim.data.players[owner], Vector2i(0, 48))
	sim.refresh_spatial()
	var after := sim.snapshot(owner)
	fog.apply_snapshot(after.fog)
	if not check(fog.is_explored(HIDDEN) and not fog.is_visible(HIDDEN) and not after.bandits.has("hidden")
			and not after.players.has(guest), "old terrain remains explored while live units disappear"):
		return false
	sim.data.npcs.erase("scout")
	if not check(sim.save() == OK, "persist the separate histories"):
		return false
	var loaded := Sim.new()
	if not check(loaded.open(0, save_path).is_empty() and loaded.login(1, "fog-first", "Разведчик") == owner,
			"read the same character from the saved world"):
		return false
	loaded.refresh_spatial()
	fog.apply_snapshot(loaded.snapshot(owner).fog)
	return check(fog.is_explored(HIDDEN) and not fog.is_visible(HIDDEN) and loaded.data.exploration.has(guest),
		"save reload remembers old terrain and retains separate players' surveys")

func verify_legacy_coordinates() -> bool:
	var world := World.new(1848, World.LEGACY_LAYOUT)
	var history := {}
	var first := Vector2i(-751, 349)
	var second := Vector2i(-710, 391)
	Fog.survey(history, [Vector3i(first.x, first.y, 1)], Fog.world_limits(world))
	var region := Fog.snapshot_bounds(world, second)
	var fog := Fog.new()
	fog.apply_snapshot({"bounds": region, "explored": Fog.chunks_in(history, region),
		"sight": [Vector3i(second.x, second.y, 1)]})
	return check(fog.is_explored(first) and not fog.is_visible(first) and fog.is_visible(second),
		"negative legacy chunk coordinates remain aligned when the visibility texture recenters")

func verify_soft_edge() -> bool:
	var fog := Fog.new()
	fog.apply_snapshot({"bounds": Rect2i(-48, -32, 224, 176), "explored": {}, "sight": [Vector3i(40, 40, Fog.PLAYER_RADIUS)]})
	var image := fog.texture.get_image()
	var middle := Vector2(88, 72)
	var nearest := INF
	var farthest := 0.0
	var steepest := 0.0
	for turn in 180:
		var way := Vector2.from_angle(TAU * turn / 180.0)
		var before := 1.0
		for step in range(0, 400):
			var value := _between(image, middle + way * step * 0.1)
			if before >= 0.5 and value < 0.5:
				nearest = minf(nearest, step * 0.1)
				farthest = maxf(farthest, step * 0.1)
			if step % 10 == 0 and step < 390:
				steepest = maxf(steepest, absf(_between(image, middle + way * (step * 0.1 + 1.0)) - value))
			before = value
	return check(farthest - nearest < 0.9 and absf(nearest - Fog.PLAYER_RADIUS) < 1.5 and steepest < 0.25
			and fog.is_visible(Vector2i(64, 40)) and not fog.is_visible(Vector2i(65, 40)),
		"the edge of the sight is a round and gentle slope, the rules keep the exact cells (%s)" % [Vector3(nearest, farthest, steepest)])

## Reads the picture the way the video card does. Its pixels are two cells wide.
func _between(image: Image, tile: Vector2) -> float:
	var at := (tile + Vector2(0.5, 0.5)) * 0.5 - Vector2(0.5, 0.5)
	var cell := Vector2i(at.floor())
	var part := at - Vector2(cell)
	var upper := lerpf(image.get_pixelv(cell).g, image.get_pixelv(cell + Vector2i.RIGHT).g, part.x)
	var lower := lerpf(image.get_pixelv(cell + Vector2i.DOWN).g, image.get_pixelv(cell + Vector2i.ONE).g, part.x)
	return lerpf(upper, lower, part.y)

func verify_rendering() -> bool:
	var world := World.new(1848, World.LEGACY_LAYOUT)
	var fog := Fog.new()
	var history := {}
	Fog.survey(history, [Vector3i(MEMORY.x, MEMORY.y, SIGHT_RADIUS)], AREA)
	fog.apply_snapshot({"bounds": AREA, "explored": Fog.chunks_in(history, AREA), "sight": [Vector3i(0, 0, SIGHT_RADIUS)]})
	var map_view := viewport()
	var map := HUD.TerrainMap.new()
	map.radius = 20
	map.size = Vector2(220, 220)
	map_view.add_child(map)
	map.update_map(world, {"players": {"p": {"x": 0, "y": 0}}}, "p", fog)

	var ground_view := viewport()
	var terrain := Terrain.new()
	ground_view.add_child(terrain)
	terrain.setup(world)
	terrain.set_visibility(fog)
	var plane := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(41, 41)
	plane.mesh = mesh
	plane.material_override = terrain._ground_material
	ground_view.add_child(plane)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = 1.0
	ground_view.add_child(environment)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 41.0
	camera.position = Vector3(0, 10, 0)
	ground_view.add_child(camera)
	camera.look_at(Vector3.ZERO, Vector3.FORWARD)
	camera.make_current()
	if not check(terrain._ground_material.get_shader_parameter("visibility_mask") == fog.texture
			and terrain._water_material.get_shader_parameter("visibility_mask") == fog.texture
			and terrain._cover_material.get_shader_parameter("visibility_mask") == fog.texture and map.fog == fog,
			"map, ground, water and ground cover share the same texture source"):
		return false
	if DisplayServer.get_name() == "headless":
		return true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var map_image := map_view.get_texture().get_image()
	if not check(map.fog_overlay.texture == fog.texture
			and map_brightness(map_image, Vector2i.ZERO) > map_brightness(map_image, MEMORY) + 0.06
			and map_brightness(map_image, MEMORY) > map_brightness(map_image, UNKNOWN) + 0.06,
			"the drawn minimap matches the three values of the terrain mask"):
		return false
	# Compare the same textured ground pixel as its fog state changes.
	var visible := terrain_brightness(ground_view.get_texture().get_image(), camera, Vector2i.ZERO)
	Fog.survey(history, [Vector3i(0, 0, SIGHT_RADIUS)], AREA)
	fog.apply_snapshot({"bounds": AREA, "explored": Fog.chunks_in(history, AREA), "sight": []})
	terrain.set_visibility(fog)
	await create_timer(2.0 * Terrain.FOG_SECONDS + 0.1).timeout
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var remembered := terrain_brightness(ground_view.get_texture().get_image(), camera, Vector2i.ZERO)
	fog.apply_snapshot({"bounds": AREA, "explored": {}, "sight": []})
	terrain.set_visibility(fog)
	await create_timer(2.0 * Terrain.FOG_SECONDS + 0.1).timeout
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var unknown := terrain_brightness(ground_view.get_texture().get_image(), camera, Vector2i.ZERO)
	if not check(visible > remembered * 1.3 and remembered > unknown * 1.3,
			"the renderer shades the same terrain differently in all three fog states (%s)" % [Vector3(visible, remembered, unknown)]):
		return false
	print("FOG_RENDER_OK rendered terrain and minimap agree on all three states")
	return true

func viewport() -> SubViewport:
	var output := SubViewport.new()
	output.own_world_3d = true
	output.size = Vector2i(220, 220)
	output.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(output)
	return output

func terrain_brightness(image: Image, camera: Camera3D, tile: Vector2i) -> float:
	var screen := Vector2i(camera.unproject_position(Vector3(tile.x, 0, tile.y)).round())
	return image.get_pixelv(screen).get_luminance()

func map_brightness(image: Image, tile: Vector2i) -> float:
	var screen := Vector2i(110, 110) + tile * 220 / 41
	return image.get_pixelv(screen).get_luminance()

func stand(actor: Dictionary, tile: Vector2i) -> void:
	actor.x = tile.x
	actor.y = tile.y

func check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("FOG_OF_WAR_FAILED ", label)
		quit(1)
	return condition
