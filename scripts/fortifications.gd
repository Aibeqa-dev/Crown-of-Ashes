extends RefCounted

const Economy = preload("res://scripts/economy_catalog.gd")
const Placement = preload("res://scripts/building_placement.gd")

const MAX_LEVEL := 5
const WALK_LEVEL := 4
const WALK_HEIGHT := 1.80
const TOWER_HEIGHT := 3.87
const SIDES := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const WALL_STRENGTH := [95.0, 156.0, 260.0, 365.0, 510.0]
const GATE_STRENGTH := [95.0, 169.0, 260.0, 390.0, 550.0]
const GENERAL_STRENGTH := [1.0, 1.3, 1.65, 2.05, 2.5]
const TIER_COST := [
	{}, {"plank": 4, "nails": 2}, {"stone": 8, "clay": 2},
	{"stone": 10, "iron_ingot": 2}, {"stone": 16, "iron_ingot": 4, "metal_parts": 2},
]
const DURATION := [0.0, 6.0, 10.0, 16.0, 24.0]
const MOUNT_COST := {"plank": 8, "iron_ingot": 3, "metal_parts": 2, "rope": 3}

static func supports(building: Dictionary) -> bool:
	return Placement.is_fence(str(building.get("type", ""))) or building.get("type") in ["watchtower", "ballista"]

static func level(building: Dictionary) -> int:
	return clampi(int(building.get("fort_level", 3 if building.get("type") == "stone_fence" else 1)), 1, MAX_LEVEL)

static func new_strength(building: Dictionary, tier: int) -> float:
	if Placement.is_fence(str(building.type)):
		return (GATE_STRENGTH if Placement.is_gate(building) else WALL_STRENGTH)[tier - 1]
	return roundf(float(Economy.BUILDINGS[building.type].hit_points) * float(GENERAL_STRENGTH[tier - 1]))

static func upgrade_price(building: Dictionary) -> Dictionary:
	if level(building) >= MAX_LEVEL:
		return {}
	var result: Dictionary = TIER_COST[level(building)].duplicate()
	if building.type in ["watchtower", "ballista"]:
		result.plank = int(result.get("plank", 0)) + 4
	return result

static func begin(sim: RefCounted, owner: String, player: Dictionary, building: Dictionary, mount: bool) -> String:
	if not supports(building) or float(building.progress) < 100.0 or building.has("upgrade_to"):
		return "denied"
	if not sim.construction_allowed(building):
		return "rebuild_center_first"
	var current := level(building)
	var tier := current if mount else current + 1
	if tier > MAX_LEVEL:
		return "healthy_building"
	if mount and not can_mount(building):
		return "denied"
	if mount and (not sim.has_completed_building(owner, "smith") or not sim.Places.has_boon(sim, "ballista")):
		return "prerequisite"
	if tier >= 4 and not sim.has_completed_building(owner, "smith"):
		return "prerequisite"
	var price := MOUNT_COST if mount else upgrade_price(building)
	var payment: Dictionary = sim.prepare_payment(owner, player, price)
	if payment.is_empty():
		return "cost"
	sim.commit_payment(player, payment)
	building.upgrade_to = "stone_fence" if building.type == "wood_fence" and tier >= 3 else building.type
	building.upgrade_progress = 0.0
	building.fort_project = {"tier": tier, "cost": price, "seconds": 14.0 if mount else DURATION[tier - 1], "mount": mount}
	return "fence_upgrade_started"

static func complete(building: Dictionary) -> void:
	var project: Dictionary = building.fort_project
	if project.mount:
		building.mounted_ballista = true
	else:
		var old: float = building.get("max_hp", Economy.BUILDINGS[building.type].hit_points)
		var hp := roundf(new_strength(building, int(project.tier)) * (1.0 + float(building.get("raid_fort_bonus", 0.0))))
		building.hp = minf(hp, float(building.hp) + maxf(0.0, hp - old))
		building.max_hp = hp
		building.fort_level = int(project.tier)
		building.type = building.upgrade_to
		building.erase("mended")
	var tally: Dictionary = building.get("fort_paid", {})
	for item: String in project.cost:
		tally[item] = int(tally.get(item, 0)) + int(project.cost[item])
	building.fort_paid = tally
	building.erase("fort_project")
	building.erase("upgrade_to")
	building.erase("upgrade_progress")

static func can_mount(building: Dictionary) -> bool:
	if building.get("mounted_ballista", false):
		return false
	return (building.get("type") == "watchtower" and level(building) >= 3) or deck_height(building) == WALK_HEIGHT

static func deck_height(building: Dictionary) -> float:
	if float(building.get("progress", 0.0)) < 100.0:
		return 0.0
	if building.get("type") == "watchtower" and level(building) >= 3:
		return TOWER_HEIGHT
	if level(building) >= WALK_LEVEL and Placement.is_fence(str(building.type)) and not Placement.is_gate(building):
		return WALK_HEIGHT
	return 0.0

static func ascend(sim: RefCounted, actor: Dictionary, owner: String, id: String) -> String:
	var building: Dictionary = sim.data.buildings.get(id, {})
	var height := deck_height(building)
	if height <= 0.0 or building.owner != owner or sim.position(actor).distance_to(sim.position(building)) > 2.0:
		return "denied"
	actor.x = float(building.x)
	actor.y = float(building.y)
	actor.fort_stand = id
	actor.fort_height = height
	return "fort_climbed"

static func descend(sim: RefCounted, actor: Dictionary, preferred := Vector2.INF) -> bool:
	if not actor.has("fort_stand"):
		return false
	var at: Vector2 = sim.position(actor)
	var cell := Vector2i(at.round())
	var best := Vector2.INF
	var distance := INF
	for range_step in range(1, 4):
		for side: Vector2i in SIDES:
			var foot := cell + side * range_step
			if not sim.can_cross(Vector2(foot)) or sim.is_obstacle(foot):
				continue
			var score: float = Vector2(foot).distance_squared_to(preferred) if preferred.is_finite() else range_step
			if score < distance:
				best = Vector2(foot)
				distance = score
		if best.is_finite():
			break
	if not best.is_finite() and (not sim.can_cross(at) or sim.is_obstacle(cell)):
		return false
	if best.is_finite():
		actor.x = best.x
		actor.y = best.y
	actor.erase("fort_stand")
	actor.erase("fort_height")
	return true

static func walk(sim: RefCounted, player: Dictionary, owner: String, step: Vector2) -> void:
	var at: Vector2 = sim.position(player)
	var current: Dictionary = sim.data.buildings.get(player.fort_stand, {})
	if deck_height(current) <= 0.0 or current.get("owner") != owner:
		descend(sim, player)
		return
	for offset: Vector2 in [Vector2(step.x, 0.0), Vector2(0.0, step.y)]:
		var next := at + offset
		var id: String = sim.footprint.get(Vector2i(next.round()), "")
		var building: Dictionary = sim.data.buildings.get(id, {})
		if building.get("owner") == owner and deck_height(building) > 0.0 and deck_height(building) == deck_height(current):
			at = next
			player.fort_stand = id
	player.x = at.x
	player.y = at.y

static func below_damage(building: Dictionary) -> float:
	return 0.60 if level(building) >= 5 else 0.85
