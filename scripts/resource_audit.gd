extends RefCounted

const World = preload("res://scripts/world_system.gd")
const Rules = preload("res://scripts/resource_rules.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const StationWork = preload("res://scripts/station_work.gd")
const PROGRESS_STEPS := 100

static func inspect(seed: int, ordinal := 0, region_radius := 1) -> Dictionary:
	var world := World.new(seed)
	var spawn := world.find_spawn(ordinal)
	var access := world.start_resources(spawn, PROGRESS_STEPS)
	var nearest: Dictionary = access.nearest
	var progress_required := {"clay": int(Economy.BUILDINGS.smith.cost().get("clay", 0)),
		"iron_ore": int(Pack.RECIPES.iron_ingot.iron_ore), "cotton": int(StationWork.CROPS.cotton.inputs.cotton)}
	var progress_missing := {}
	for kind in progress_required:
		var missing := int(progress_required[kind]) - int(access.survey_units.get(kind, 0))
		if missing > 0:
			progress_missing[kind] = missing
	var too_close := {}
	for kind in ["iron_ore", "cotton"]:
		if nearest.has(kind) and int(nearest[kind]) < int(Rules.RULES[kind].min_from_clearing) - 1:
			too_close[kind] = nearest[kind]
	return {
		"seed": seed, "spawn_ordinal": ordinal, "spawn": [spawn.x, spawn.y],
		"starter_max_walk": World.STARTER_REACH, "starter_required": access.required,
		"starter_reachable": access.units, "starter_nodes": access.counts, "starter_missing": access.shortage,
		"progress_max_walk": PROGRESS_STEPS, "nearest": nearest,
		"progress_required": progress_required, "progress_reachable": access.survey_units,
		"progress_missing": progress_missing, "rare_too_close": too_close,
		"regions": count_regions(world, spawn, region_radius),
		"passed": access.shortage.is_empty() and progress_missing.is_empty() and too_close.is_empty(),
	}

static func count_regions(world: RefCounted, center: Vector2i, radius: int) -> Array[Dictionary]:
	var regions: Array[Dictionary] = []
	var origin: Vector2i = world.chunk_coord(center)
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			var chunk := origin + Vector2i(x, y)
			var generated: Dictionary = world.get_chunk(chunk)
			var counts := {}
			for source in generated.resources:
				var kind: String = Rules.IDS[source]
				if not kind.is_empty():
					counts[kind] = int(counts.get(kind, 0)) + 1
			regions.append({"chunk": [chunk.x, chunk.y], "nodes": counts})
	return regions
