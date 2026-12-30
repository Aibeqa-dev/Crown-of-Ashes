extends RefCounted

const World = preload("res://scripts/world_system.gd")
const Fog = preload("res://scripts/fog_of_war_manager.gd")
const MAX_START_WALK := 42
const REVEAL_DISTANCE := 2.0
const LOOT := {
	"ruins": {"nails": 5, "cloth": 2},
	"old_camp": {"bandage": 2, "firewood": 3},
}
const TARGET_DISTANCE := {"ruins": 19.0, "old_camp": 26.0}
const MARKERS := {"ruins": "R", "old_camp": "C"}
const TITLES := {
	"ruins": ["Обвалившийся дозор", "Ruined lookout"],
	"old_camp": ["Стоянка углежогов", "Charcoal camp"],
}

static func restore(world_data: Dictionary) -> void:
	var sites: Variant = world_data.get("expedition_sites")
	if not sites is Dictionary:
		world_data.erase("expedition_sites")
		return
	for id: String in sites.keys():
		var site: Variant = sites[id]
		if not site is Dictionary or not LOOT.has(site.get("kind")) \
				or typeof(site.get("x")) not in [TYPE_INT, TYPE_FLOAT] \
				or typeof(site.get("y")) not in [TYPE_INT, TYPE_FLOAT] \
				or not site.get("opened") is bool:
			# The mine of older versions becomes a rare place, see rare_places.gd.
			if site is Dictionary and site.get("kind") == "old_mine" and typeof(site.get("x")) in [TYPE_INT, TYPE_FLOAT] \
					and typeof(site.get("y")) in [TYPE_INT, TYPE_FLOAT]:
				world_data.get_or_add("mine_spots", []).append([int(site.x), int(site.y)])
			sites.erase(id)

static func seed_near(sim: RefCounted, origin: Vector2i) -> void:
	var sites: Dictionary = sim.data.get("expedition_sites", {})
	var prefix := "%d_%d_" % [origin.x, origin.y]
	for kind: String in LOOT:
		if sites.has(prefix + kind):
			return
	var queue: Array[Vector2i] = [origin]
	var depths := {origin: 0}
	var head := 0
	var candidates: Array[Vector2i] = []
	while head < queue.size():
		var cell := queue[head]
		head += 1
		var depth := int(depths[cell])
		if cell.distance_squared_to(origin) >= 225 and sim.world.is_buildable(cell) and not sim.world._is_road(cell):
			candidates.append(cell)
		if depth >= MAX_START_WALK:
			continue
		for offset in World.DIRECTIONS:
			var other := cell + offset
			if depths.has(other) or not sim.world.contains_cell(other) or not sim.can_move(Vector2(other)):
				continue
			depths[other] = depth + 1
			queue.append(other)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(sim.data.seed), origin.x, origin.y, "expeditions"])
	for kind: String in LOOT:
		var best_score := -INF
		var chosen := origin
		for cell in candidates:
			var score := rng.randf() * 8.0 - absf(cell.distance_to(origin) - float(TARGET_DISTANCE[kind]))
			if score > best_score and _clear(sim, cell, sites):
				best_score = score
				chosen = cell
		if chosen != origin:
			sites[prefix + kind] = {"x": chosen.x, "y": chosen.y, "kind": kind, "opened": false}
	if not sites.is_empty():
		sim.data.expedition_sites = sites

static func _clear(sim: RefCounted, cell: Vector2i, sites: Dictionary) -> bool:
	var start := Vector2i(maxi(0, roundi(float(cell.x) / World.SPAWN_SPACING)),
		maxi(0, roundi(float(cell.y) / World.SPAWN_SPACING))) * World.SPAWN_SPACING
	if cell.distance_squared_to(start) < 81:
		return false
	for place: Dictionary in sites.values():
		if Vector2i(place.x, place.y).distance_squared_to(cell) < 100:
			return false
	for camp: Dictionary in sim.data.rescue_camps.values():
		if Vector2i(camp.x, camp.y).distance_squared_to(cell) < 64:
			return false
	for x in range(-1, 2):
		for y in range(-1, 2):
			var tile := cell + Vector2i(x, y)
			if sim.footprint.has(tile) or not sim.world.contains_cell(tile) \
					or not sim.world.is_walkable(tile) or not sim.world.resource_at(tile).is_empty():
				return false
	return true

static func visit(sim: RefCounted, player: Dictionary, point: Vector2) -> void:
	var sites: Dictionary = sim.data.get("expedition_sites", {})
	for id: String in sites:
		var site: Dictionary = sites[id]
		if site.opened or absf(point.x - float(site.x)) > REVEAL_DISTANCE:
			continue
		var cell := Vector2i(site.x, site.y)
		if sim.footprint.has(cell) or point.distance_squared_to(Vector2(cell)) > REVEAL_DISTANCE * REVEAL_DISTANCE \
				or not sim.can_reach_resource(player, cell):
			continue
		# The ground limit applies to the whole reward before any drops are created.
		if sim.drop_materials(Vector2(cell), LOOT[site.kind], "site_" + id):
			site.opened = true
			sim.grant_xp(sim.hero_id(player), sim.Heroes.XP.site)
		return

static func known(sim: RefCounted, explored: Dictionary, sight: Array) -> Dictionary:
	var result := {}
	var sites: Dictionary = sim.data.get("expedition_sites", {})
	for id: String in sites:
		var site: Dictionary = sites[id]
		var cell := Vector2i(site.x, site.y)
		if sim.footprint.has(cell) or not Fog.has_explored(cell, explored):
			continue
		var mark := {"x": cell.x, "y": cell.y, "kind": site.kind}
		if Fog.is_in_sight(cell, sight):
			mark.opened = site.opened
		result[id] = mark
	return result
