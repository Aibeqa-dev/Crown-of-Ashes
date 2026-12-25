extends RefCounted

# Camp guards take damage without an active raid. A guard whose post is moved
# away from its camp stands still there and starts no fights.
static func post(sim: RefCounted, cell: Vector2, health := 100.0) -> String:
	var chosen := ""
	var farthest := -1.0
	for id: String in sim.data.bandits:
		var guard: Dictionary = sim.data.bandits[id]
		if not guard.has("camp_id"):
			continue
		var distance: float = cell.distance_to(sim.position(sim.data.rescue_camps[guard.camp_id]))
		if distance > farthest:
			chosen = id
			farthest = distance
	if chosen.is_empty():
		return ""
	sim.data.bandits[chosen].merge({"x": cell.x, "y": cell.y, "base_x": cell.x, "base_y": cell.y, "health": health}, true)
	return chosen
