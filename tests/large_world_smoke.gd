extends SceneTree

const World = preload("res://scripts/world_system.gd")
const Fog = preload("res://scripts/fog_of_war_manager.gd")
const HUD = preload("res://scripts/game_ui.gd")
const Saves = preload("res://scripts/save_system.gd")
const Sim = preload("res://scripts/simulation.gd")

const LARGE_MAP := Rect2i(-48, -32, 224, 176)
const OLD_MAP := Rect2i(-48, -32, 128, 112)
const TEAM_CELLS := [Vector2i(22, 44), Vector2i(132, 44), Vector2i(22, 110), Vector2i(132, 110)]
const LEGACY_CHUNKS := [Vector2i(0, -1), Vector2i(-3, -2), Vector2i(4, 2), Vector2i(5, 5)]
# Seed 1848, terrain and deposit bytes in the order above, captured before adding layout 5.
const LEGACY_DIGESTS := [
	"ae997ef6b9a3025de884b6339ecf6aae63000e549e929248d18c8a66148652ea",
	"a1de34c4720c3449f2b27e5535121c96dbdf10f17ace5c7db5adad179662487e",
	"a31f215142606da33b59df26dfb6ff22d8531a7a88ddaeec03f8dd9b001d9c67",
	"e6b6f243f8710a74742880f88096475f45cfd8a5d0daba6b68102dc3ffc04ec7",
]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not _verify_geometry() or not _verify_legacy() or not _verify_starts() or not _verify_saves():
		quit(1)
		return
	if not await _verify_fog_and_map():
		quit(1)
		return
	print("LARGE_WORLD_OK 224x176 boundaries, cached overview, fog, four starts, supply routes, legacy layouts and JSON v%d" % Saves.VERSION)
	quit()

func _verify_geometry() -> bool:
	var world := World.new(1848)
	if not _check(world.layout_revision == 5 and world.map_bounds() == LARGE_MAP, "new worlds use the 224x176 layout 5"):
		return false
	var far_corner := LARGE_MAP.end - Vector2i.ONE
	if not _check(world.contains_cell(LARGE_MAP.position) and world.contains_cell(far_corner), "both outer corners are inside the map"):
		return false
	for cell: Vector2i in [LARGE_MAP.position + Vector2i.LEFT, LARGE_MAP.position + Vector2i.UP,
			far_corner + Vector2i.RIGHT, far_corner + Vector2i.DOWN]:
		if not _check(not world.contains_cell(cell) and world.map_tile(cell) == World.Tile.WATER
				and not world.is_swimmable(cell) and world.resource_at(cell).is_empty(), "ocean beyond boundary %s" % cell):
			return false
	var ocean := world.get_chunk(world.chunk_coord(LARGE_MAP.end))
	for index in range(World.CHUNK_SIZE * World.CHUNK_SIZE):
		if not _check(ocean.terrain[index] == World.Tile.WATER and ocean.resources[index] == World.Deposit.EMPTY,
				"a completely outside chunk is ocean with no deposits"):
			return false
	var overview_world := World.new(1848)
	var overview := PackedByteArray()
	overview.resize(LARGE_MAP.size.x * LARGE_MAP.size.y)
	for y in range(LARGE_MAP.size.y):
		for x in range(LARGE_MAP.size.x):
			overview[y * LARGE_MAP.size.x + x] = overview_world.map_tile(LARGE_MAP.position + Vector2i(x, y))
	if not _check(overview_world._chunks.is_empty() and overview_world._candidate_blocks.is_empty(),
			"reading every overview tile leaves gameplay chunk and resource caches empty"):
		return false
	for y in range(0, LARGE_MAP.size.y, 23):
		for x in range(0, LARGE_MAP.size.x, 23):
			var cell := LARGE_MAP.position + Vector2i(x, y)
			var terrain_type := World.TERRAIN_NAMES[overview[y * LARGE_MAP.size.x + x]]
			if not _check(overview_world.terrain(cell) == terrain_type, "tile preview matches gameplay at %s" % cell):
				return false
	return true

func _verify_legacy() -> bool:
	var center := Vector2i(-751, 349)
	for revision in range(1, 5):
		var world := World.new(1848, revision)
		var area := OLD_MAP if revision == 4 else Rect2i()
		var fog_area := OLD_MAP if revision == 4 else Rect2i(center - Vector2i(64, 64), Vector2i(129, 129))
		if not _check(world.map_bounds() == area and Fog.snapshot_bounds(world, center) == fog_area
				and world.contains_cell(OLD_MAP.end) == (revision < 4) and world.team_start(1) == World.NO_START,
				"layout %d retains its geographic and fog bounds" % revision):
			return false
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		for key: Vector2i in LEGACY_CHUNKS:
			var chunk := world.get_chunk(key)
			digest.update(chunk.terrain)
			digest.update(chunk.resources)
		if not _check(digest.finish().hex_encode() == LEGACY_DIGESTS[revision - 1],
				"layout %d retains terrain and resource generation" % revision):
			return false
	return true

func _verify_starts() -> bool:
	for seed in [0, 42, 1848, 742190]:
		var world := World.new(seed)
		if not _check(world.team_start(-1) == World.NO_START and world.team_start(0) == World.NO_START
				and world.team_start(5) == World.NO_START, "invalid teams have no reserved start"):
			return false
		for index in TEAM_CELLS.size():
			var start := world.team_start(index + 1)
			if not _check(start == TEAM_CELLS[index] and world.contains_cell(start) and world.is_buildable(start)
					and world.resource_at(start).is_empty(), "seed %d team %d has its free start" % [seed, index + 1]):
				return false
			var supply := world.start_resources(start, World.STARTER_REACH)
			if not _check(supply.shortage.is_empty(), "seed %d team %d has its starter supply: %s"
					% [seed, index + 1, supply.shortage]):
				return false
		for link: Vector2i in [Vector2i(1, 2), Vector2i(1, 3), Vector2i(3, 4)]:
			var goal := world.team_start(link.y)
			var path := world.find_path(world.team_start(link.x), goal, {}, 512)
			if not _check(not path.is_empty() and path.back() == goal,
					"seed %d has a walking route from team %d to %d" % [seed, link.x, link.y]):
				return false
	return true

func _verify_saves() -> bool:
	var stem := "user://large-world-smoke-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var new_path := stem + ".json"
	var fresh := Sim.new()
	if not _check(fresh.open(1848, new_path).is_empty() and fresh.save() == OK, "save a new world"):
		return false
	var encoded: Dictionary = Saves.load_world(new_path).get("data", {})
	var reloaded := Sim.new()
	var opened := reloaded.open(42, new_path).is_empty()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(new_path))
	if not _check(int(encoded.get("version", 0)) == Saves.VERSION and int(encoded.get("layout", 0)) == 5
			and opened and int(reloaded.data.seed) == 1848 and reloaded.world.map_bounds() == LARGE_MAP
			and reloaded.world.team_start(4) == TEAM_CELLS[3], "The current save format retains the new layout and original seed"):
		return false
	for revision in range(1, 5):
		var old_path := "%s-%d.json" % [stem, revision]
		var old := encoded.duplicate(true)
		old.version = Saves.TEAM_SETTLEMENT_VERSION
		old.layout = revision
		if not _check(Saves.write_world(old_path, old) == OK, "write a v13 test fixture for layout %d" % revision):
			return false
		var restored := Sim.new()
		var loaded := restored.open(42, old_path).is_empty()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(old_path))
		if not _check(loaded and int(restored.data.version) == Saves.VERSION and int(restored.data.layout) == revision
				and int(restored.data.seed) == 1848 and restored.world.map_bounds() == (OLD_MAP if revision == 4 else Rect2i()),
				"loading v13 keeps the seed and layout %d" % revision):
			return false
	return true

func _verify_fog_and_map() -> bool:
	var world := World.new(1848)
	var edge := LARGE_MAP.end - Vector2i.ONE
	var sight := [Vector3i(edge.x, edge.y, 2)]
	var history := {}
	var limits := Fog.world_limits(world)
	var area := Fog.snapshot_bounds(world, edge)
	Fog.survey(history, sight, limits)
	var fog := Fog.new()
	fog.apply_snapshot({"bounds": area, "explored": Fog.chunks_in(history, area), "sight": sight})
	if not _check(area == LARGE_MAP and limits == LARGE_MAP and fog.texture.get_size() == Vector2(LARGE_MAP.size) * 0.5
			and fog.is_visible(edge) and fog.is_explored(edge) and not fog.is_explored(edge + Vector2i.RIGHT)
			and not fog.is_visible(LARGE_MAP.position), "fog uses the full rectangle and clips sight at its border"):
		return false
	if DisplayServer.get_name() == "headless":
		return true

	var viewport := SubViewport.new()
	viewport.size = Vector2i(464, 352)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var overview := HUD.TerrainMap.new()
	overview.show_world = true
	overview.size = Vector2(viewport.size)
	viewport.add_child(overview)
	overview.update_map(world, {"players": {"p": {"x": 22, "y": 44}}}, "p", fog)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var texture := overview.overview_texture
	if not _check(texture != null and texture.get_size() == Vector2(224, 176)
			and overview.overview_area == LARGE_MAP and overview.fog_overlay.texture == fog.texture
			and overview.fog_overlay.position.is_equal_approx(Vector2(8, 0))
			and overview.fog_overlay.size.is_equal_approx(Vector2(448, 352))
			and overview.fog_material.get_shader_parameter("board_origin") == Vector2(LARGE_MAP.position)
			and world._chunks.is_empty() and world._candidate_blocks.is_empty(),
			"the rectangular overview and fog share the centered board without generating deposits"):
		viewport.queue_free()
		return false
	overview.update_map(world, {"players": {"p": {"x": 132, "y": 110}}}, "p", fog)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var reused := _check(overview.overview_texture == texture, "moving between team starts reuses the world texture")
	viewport.queue_free()
	return reused

func _check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("LARGE_WORLD_FAILED ", label)
	return condition
