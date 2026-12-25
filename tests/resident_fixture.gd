extends RefCounted

const World = preload("res://scripts/world_system.gd")

static func arriving(sim: RefCounted, owner: String, name: String) -> String:
	var altar: String = sim.altar_id(sim.settlement_owner(owner))
	if altar.is_empty():
		return "found_first"
	var entrance: Vector2i = sim.entrance_of(sim.data.buildings[altar])
	for direction: Vector2i in World.DIRECTIONS:
		var start := entrance + direction * 7
		if not sim.footprint.has(start) and sim.can_move(Vector2(start)) and not sim.world.find_path(start, entrance, sim.footprint).is_empty():
			return sim.accept_rescued_resident(sim.settlement_owner(owner), {"name": name, "x": start.x, "y": start.y})
	return "no_path"
