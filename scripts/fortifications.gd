extends RefCounted

const Economy = preload("res://scripts/economy_catalog.gd")
const Placement = preload("res://scripts/building_placement.gd")
const WallLadder = preload("res://scripts/fort_ladder_path.gd")
const LADDER_COST := {"wood": 3, "rope": 1}

const MAX_LEVEL := 5
## Archers and ballistas need a strong wall. Heroes can walk on any finished one.
const GUARD_LEVEL := 4
const WALK_HEIGHT := 1.80
## Reserve room for the hero's feet between the walk line and the parapet.
const WALK_MARGIN := minf(0.40, WallLadder.HALF_WIDTH - 0.22)
const GALLERY_MARGIN := 0.28
const WALL_GUARD_OFFSETS := [Vector2(-0.23, -0.23), Vector2(0.23, 0.23)]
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
	return (building.get("type") == "watchtower" and level(building) >= 3) or takes_guards(building)

static func deck_height(building: Dictionary) -> float:
	if float(building.get("progress", 0.0)) < 100.0:
		return 0.0
	if building.get("type") == "watchtower" and level(building) >= 3:
		return TOWER_HEIGHT
	if Placement.is_fence(str(building.type)) and not Placement.is_gate(building):
		return WALK_HEIGHT
	return 0.0

static func is_wall_deck(building: Dictionary) -> bool:
	return (building.get("type") in Placement.FENCE_KINDS and not Placement.is_gate(building)
		and deck_height(building) > 0.0)

static func takes_guards(building: Dictionary) -> bool:
	return is_wall_deck(building) and level(building) >= GUARD_LEVEL

## The covered span is accessible from a wall, never from the road below.
## It carries no ladders, firing posts or mounted equipment of its own.
static func has_gallery(building: Dictionary) -> bool:
	return Placement.gate_span(building) > 1 and float(building.get("progress", 0.0)) >= 100.0

static func _opens_toward(building: Dictionary, axis: Vector2i) -> bool:
	if has_gallery(building):
		return Placement.gate_along(building.gate_axis) == axis.abs()
	return is_wall_deck(building)

static func wall_armed(building: Dictionary) -> bool:
	return building.get("mounted_ballista", false) or building.get("fort_project", {}).get("mount", false)

## An order reserves a place immediately and remains on the NPC after arrival.
## Keep pending orders at the back so a recall cancels a journey first.
static func guards_at(npcs: Dictionary, owner: String, id: String) -> Array[Dictionary]:
	var guards: Array[Dictionary] = []
	for npc: Dictionary in npcs.values():
		if npc.get("owner") != owner:
			continue
		if npc.get("fort_stand") == id:
			guards.push_front(npc)
		elif npc.get("fort_order") == id:
			guards.append(npc)
	return guards

## Keep the surviving archer's spot when another one is recalled and replaced.
## A guard from a legacy save standing in the middle takes the first free spot.
static func place_wall_guard(sim: RefCounted, actor: Dictionary, building: Dictionary, id: String) -> bool:
	var center: Vector2 = sim.position(building)
	var free := WALL_GUARD_OFFSETS.duplicate()
	for other: Dictionary in guards_at(sim.data.npcs, building.owner, id):
		if other.get("fort_stand") == id and not is_same(other, actor):
			free.erase(WALL_GUARD_OFFSETS[int(other.x > center.x)])
	if free.is_empty():
		return false
	var preferred: Vector2 = WALL_GUARD_OFFSETS[int(actor.has("fort_stand") and actor.x > center.x)]
	var spot: Vector2 = center + (preferred if free.has(preferred) else free[0])
	actor.x = spot.x
	actor.y = spot.y
	return true

static func install_ladder(sim: RefCounted, owner: String, player: Dictionary, building: Dictionary) -> String:
	if not is_wall_deck(building) or player.has("fort_stand") or building.owner != owner or building.has("fort_ladder"):
		return "denied"
	if not sim.construction_allowed(building):
		return "rebuild_center_first"
	var center := Vector2i(sim.position(building).round())
	var actor: Vector2 = sim.position(player)
	var chosen := Vector2i.ZERO
	var distance := WallLadder.FOOT_REACH ** 2
	for side: Vector2i in SIDES:
		var foot := center + side
		var near := actor.distance_squared_to(Vector2(foot))
		if near <= distance and _ladder_landing(sim, foot) and not sim.trenches.reserved_for_digging(foot):
			chosen = side
			distance = near
	if chosen == Vector2i.ZERO:
		return "fort_ladder_near"
	var payment: Dictionary = sim.prepare_payment(owner, player, LADDER_COST)
	if payment.is_empty():
		return "cost"
	sim.commit_payment(player, payment)
	building.fort_ladder = [chosen.x, chosen.y]
	var total: Dictionary = building.get("fort_paid", {})
	for item: String in LADDER_COST:
		total[item] = int(total.get(item, 0)) + int(LADDER_COST[item])
	building.fort_paid = total
	sim.emit_world_sound("construction-complete", Vector2(center + chosen))
	return "fort_ladder_installed"

## The last usable stair must stay on an occupied connected walk.
static func _last_exit_in_use(sim: RefCounted, id: String) -> bool:
	var occupied := {}
	for online: String in sim.sessions.values():
		var guest: Dictionary = sim.data.players[online]
		if guest.get("fort_climb", {}).get("wall") == id:
			return true
		if guest.has("fort_stand"):
			occupied[guest.fort_stand] = true
	if occupied.is_empty():
		return false
	return not has_exit(sim, id, id, occupied)

## A wide gate counts as a single node with two ends, three tiles apart.
## During removal, an unoccupied stretch needs no alternative stair.
static func has_exit(sim: RefCounted, id: String, removing := "", occupied := {}) -> bool:
	var pending: Array[String] = [id]
	var seen := {id: true}
	var needed := removing.is_empty()
	while not pending.is_empty():
		var current: String = pending.pop_back()
		var wall: Dictionary = sim.data.buildings[current]
		var cell := Vector2i(sim.position(wall).round())
		var side := WallLadder.direction(wall)
		if current != removing and side != Vector2i.ZERO and _ladder_landing(sim, cell + side):
			return true
		needed = needed or occupied.has(current)
		for step: Vector2i in SIDES:
			if not _opens_toward(wall, step):
				continue
			var edge := cell + step * (2 if has_gallery(wall) else 1)
			var neighbor: String = sim.footprint.get(edge, "")
			if neighbor.is_empty() or seen.has(neighbor):
				continue
			var next: Dictionary = sim.data.buildings.get(neighbor, {})
			if next.get("owner") == wall.owner and _opens_toward(next, step):
				seen[neighbor] = true
				pending.append(neighbor)
	return not needed

static func remove_ladder(sim: RefCounted, player: Dictionary, id: String, building: Dictionary) -> String:
	var side := WallLadder.direction(building)
	if side == Vector2i.ZERO or player.has("fort_stand"):
		return "denied"
	var foot: Vector2 = sim.position(building) + Vector2(side)
	if sim.position(player).distance_squared_to(foot) > WallLadder.FOOT_REACH ** 2:
		return "fort_ladder_near"
	if _last_exit_in_use(sim, id):
		return "fort_ladder_busy"
	var bag: Array = player.bag.duplicate(true)
	for item: String in LADDER_COST:
		if sim.Pack.add(bag, item, LADDER_COST[item]) != LADDER_COST[item]:
			return "bag_full"
	player.bag = bag
	var paid: Dictionary = building.get("fort_paid", {})
	for item: String in LADDER_COST:
		var remaining := int(paid.get(item, 0)) - int(LADDER_COST[item])
		if remaining > 0:
			paid[item] = remaining
		else:
			paid.erase(item)
	# Offline heroes resume on the ground if their way down is removed.
	var online: Array = sim.sessions.values()
	for hero: String in sim.data.players:
		if online.has(hero):
			continue
		var guest: Dictionary = sim.data.players[hero]
		if guest.get("fort_stand") == id:
			guest.x = foot.x
			guest.y = foot.y
			guest.erase("fort_stand")
			guest.erase("fort_height")
		elif guest.get("fort_climb", {}).get("wall") == id:
			cancel_climb(sim, guest)
	building.erase("fort_ladder")
	return "fort_ladder_removed"

static func climb_wall(sim: RefCounted, player: Dictionary, id: String, building: Dictionary, down: bool) -> String:
	if not is_wall_deck(building):
		return "denied"
	var side := WallLadder.direction(building)
	if side == Vector2i.ZERO:
		return "fort_ladder_missing"
	if player.has("fort_climb") or player.has("fort_stand") != down or (down and player.fort_stand != id):
		return "denied"
	var center := Vector2i(sim.position(building).round())
	var foot := center + side
	var actor: Vector2 = sim.position(player)
	if not down and actor.distance_squared_to(Vector2(foot)) > WallLadder.FOOT_REACH ** 2:
		return "fort_ladder_near"
	if not _ladder_landing(sim, foot):
		return "fort_ladder_blocked"
	for online: String in sim.sessions.values():
		var guest: Dictionary = sim.data.players[online]
		if guest.get("fort_climb", {}).get("wall") == id:
			return "fort_ladder_busy"
	player.erase("fort_stand")
	player.erase("fort_height")
	player.fort_climb = {
		"wall": id, "started_at": sim.clock, "down": down, "height": deck_height(building),
		"start_x": actor.x, "start_y": actor.y, "center_x": center.x, "center_y": center.y, "foot_x": foot.x, "foot_y": foot.y,
	}
	return "fort_ladder_descending" if down else "fort_ladder_ascending"

## A friend throws the hero onto the nearest part of the walk. It needs no ladder.
static func toss_up(sim: RefCounted, player: Dictionary, id: String) -> void:
	var wall: Dictionary = sim.data.buildings[id]
	var from: Vector2 = sim.position(player)
	var margin := Vector2.ONE * WALK_MARGIN
	var middle: Vector2 = sim.position(wall)
	var landing := from.clamp(middle - margin, middle + margin)
	player.erase("below_deck")
	player.fort_climb = {
		"wall": id, "started_at": sim.clock, "down": false, "toss": true, "height": deck_height(wall),
		"start_x": from.x, "start_y": from.y, "center_x": landing.x, "center_y": landing.y, "foot_x": roundi(from.x), "foot_y": roundi(from.y),
	}

## Down to free ground beside the wall, on the side that the hero looks to if there is room.
static func jump_down(sim: RefCounted, player: Dictionary, direction: Vector2) -> String:
	var id := str(player.get("fort_stand", ""))
	var wall: Dictionary = sim.data.buildings.get(id, {})
	if not is_wall_deck(wall) or player.has("fort_climb"):
		return "denied"
	var middle := Vector2i(sim.position(wall).round())
	var from: Vector2 = sim.position(player)
	var foot := Vector2i.MAX
	var best := -INF
	for side: Vector2i in SIDES:
		var along := Vector2(side).dot(direction)
		if along > best and _ladder_landing(sim, middle + side):
			best = along
			foot = middle + side
	if foot == Vector2i.MAX:
		return "jump_blocked"
	player.erase("fort_stand")
	player.erase("fort_height")
	player.fort_climb = {
		"wall": id, "started_at": sim.clock, "down": true, "toss": true, "height": deck_height(wall),
		"start_x": from.x, "start_y": from.y, "center_x": middle.x, "center_y": middle.y, "foot_x": foot.x, "foot_y": foot.y,
	}
	return "jumped_down"

static func advance_climb(sim: RefCounted, player: Dictionary) -> void:
	var climb: Dictionary = player.fort_climb
	var wall: Dictionary = sim.data.buildings.get(climb.wall, {})
	if not is_wall_deck(wall) or (WallLadder.direction(wall) == Vector2i.ZERO and not climb.has("toss")):
		cancel_climb(sim, player)
		return
	var share := WallLadder.progress(climb, sim.clock)
	var where := WallLadder.sample(climb, share)
	player.x = where.x
	player.y = where.z
	if share < 1.0:
		return
	if not bool(climb.down) or not _ladder_landing(sim, Vector2i(WallLadder.point(climb, "foot_x", "foot_y"))):
		if bool(climb.down) or not climb.has("toss"):
			player.x = float(wall.x)
			player.y = float(wall.y)
		player.fort_stand = str(climb.wall)
		player.fort_height = deck_height(wall)
	player.erase("fort_climb")

static func cancel_climb(sim: RefCounted, player: Dictionary) -> void:
	var climb: Dictionary = player.fort_climb
	var foot := Vector2i(WallLadder.point(climb, "foot_x", "foot_y"))
	var fallback := Vector2i(int(player.spawn_x), int(player.spawn_y))
	var landing: Vector2i = foot if _ladder_landing(sim, foot) else sim._clear_standing_cell(foot, fallback)
	player.x = float(landing.x)
	player.y = float(landing.y)
	player.erase("fort_climb")

static func _ladder_landing(sim: RefCounted, foot: Vector2i) -> bool:
	return not sim.footprint.has(foot) and sim.can_move(Vector2(foot)) and sim._obstacle_radius(foot) <= 0.0

static func ascend(sim: RefCounted, actor: Dictionary, owner: String, id: String) -> String:
	var building: Dictionary = sim.data.buildings.get(id, {})
	var height := deck_height(building)
	if height <= 0.0 or building.owner != owner or sim.position(actor).distance_to(sim.position(building)) > 2.0:
		return "denied"
	if actor.has("fort_order") and is_wall_deck(building):
		var foot := Vector2i(sim.position(actor).round())
		var side := SIDES.find(foot - Vector2i(sim.position(building)))
		if side < 0 or sim.footprint.has(foot) or not sim.world.is_walkable(foot):
			return "denied"
		if actor.fort_order != id or actor.get("owner") != owner or wall_armed(building) or not place_wall_guard(sim, actor, building, id):
			return "denied"
		actor.fort_side = side
	else:
		actor.x = float(building.x)
		actor.y = float(building.y)
	actor.fort_stand = id
	actor.fort_height = height
	return "fort_climbed"

## If a second archer comes down, find free ground connected to the first
## landing, without crossing the wall or jumping through another building.
static func _guard_landing(sim: RefCounted, cell: Vector2i, side: Vector2i, occupied: Dictionary) -> Vector2:
	var queue: Array[Vector2i] = [cell + side]
	var seen := {cell + side: true}
	var index := 0
	while index < queue.size():
		var foot := queue[index]
		index += 1
		if sim.footprint.has(foot) or not sim.can_move(Vector2(foot)) or sim.is_obstacle(foot):
			continue
		if not occupied.has(foot):
			return Vector2(foot)
		for offset: Vector2i in SIDES:
			var next := foot + offset
			if not seen.has(next) and Vector2(next - cell).dot(Vector2(side)) >= 0 and cell.distance_squared_to(next) <= 9:
				seen[next] = true
				queue.append(next)
	return Vector2.INF

static func descend(sim: RefCounted, actor: Dictionary, preferred := Vector2.INF) -> bool:
	if not actor.has("fort_stand"):
		return false
	var at: Vector2 = sim.position(actor)
	var cell := Vector2i(at.round())
	var best := Vector2.INF
	var distance := INF
	var occupied := {}
	if actor.has("fort_order") and is_wall_deck(sim.data.buildings.get(actor.fort_stand, {})):
		for npc: Dictionary in sim.data.npcs.values():
			if not npc.has("fort_stand"):
				occupied[Vector2i(sim.position(npc).round())] = true
		var side_index := int(actor.get("fort_side", -1))
		# Earlier saves did not record a side. Use the recalling player's approach,
		# or the ladder when the player is already standing on the wall.
		if side_index < 0:
			if preferred.is_finite():
				side_index = SIDES.find(Vector2i(preferred.round()) - cell)
			if side_index < 0:
				side_index = SIDES.find(WallLadder.direction(sim.data.buildings[actor.fort_stand]))
			if not preferred.is_finite() and sim.data.settlements.has(actor.owner):
				preferred = sim.position(sim.data.settlements[actor.owner])
		# A destroyed section no longer blocks a landing on either side.
		if sim.footprint.has(cell) and side_index >= 0 and side_index < SIDES.size():
			best = _guard_landing(sim, cell, SIDES[side_index], occupied)
			if not best.is_finite():
				return false
	for range_step in range(1, 4):
		if best.is_finite():
			break
		for side: Vector2i in SIDES:
			var foot := cell + side * range_step
			if occupied.has(foot) or not sim.can_cross(Vector2(foot)) or sim.is_obstacle(foot):
				continue
			var score: float = Vector2(foot).distance_squared_to(preferred) if preferred.is_finite() else range_step
			if score < distance:
				best = Vector2(foot)
				distance = score
	if not best.is_finite() and (not sim.can_cross(at) or sim.is_obstacle(cell)):
		return false
	if best.is_finite():
		actor.x = best.x
		actor.y = best.y
	actor.erase("fort_stand")
	actor.erase("fort_height")
	actor.erase("fort_side")
	return true

static func walk(sim: RefCounted, player: Dictionary, owner: String, step: Vector2) -> void:
	var at: Vector2 = sim.position(player)
	var current: Dictionary = sim.data.buildings.get(player.fort_stand, {})
	if (deck_height(current) <= 0.0 and not has_gallery(current)) or current.get("owner") != owner:
		descend(sim, player)
		return
	if is_wall_deck(current) or has_gallery(current):
		at = _walk_wall(sim, player, owner, at, step)
	else:
		for offset: Vector2 in [Vector2(step.x, 0.0), Vector2(0.0, step.y)]:
			var next := at + offset
			var id: String = sim.footprint.get(Vector2i(next.round()), "")
			var building: Dictionary = sim.data.buildings.get(id, {})
			if building.get("owner") == owner and deck_height(building) == deck_height(current):
				at = next
				player.fort_stand = id
	player.x = at.x
	player.y = at.y

## A square at the centre of each tile opens only toward adjoining decks.
## Test each axis separately so a diagonal step slides along the parapet.
static func _walk_wall(sim: RefCounted, player: Dictionary, owner: String, at: Vector2, step: Vector2) -> Vector2:
	var cell := Vector2i(at.round())
	for axis in 2:
		if absf(step[axis]) > 1.0:
			continue
		var current: Dictionary = sim.data.buildings[player.fort_stand]
		var margin := Vector2.ONE * WALK_MARGIN
		if has_gallery(current):
			# Keep shoulders clear of the two rows of roof posts.
			margin[1 if current.gate_axis == "x" else 0] = GALLERY_MARGIN
		var low := Vector2(cell) - margin
		var high := Vector2(cell) + margin
		var target := at[axis] + step[axis]
		var other := 1 - axis
		var edge := clampf(target, low[axis], high[axis])
		if target == edge or at[other] < low[other] or at[other] > high[other]:
			at[axis] = edge
			continue
		var neighbor := cell
		neighbor[axis] += 1 if target > edge else -1
		var id: String = sim.footprint.get(neighbor, "")
		var section: Dictionary = sim.data.buildings.get(id, {})
		var along := neighbor - cell
		if section.get("owner") != owner or not _opens_toward(current, along) or not _opens_toward(section, along):
			at[axis] = edge
			continue
		at[axis] = clampf(target, low[axis] - 1.0, high[axis] + 1.0)
		if roundi(at[axis]) == neighbor[axis]:
			if has_gallery(section):
				at[other] = clampf(at[other], cell[other] - GALLERY_MARGIN, cell[other] + GALLERY_MARGIN)
			cell = neighbor
			player.fort_stand = id
	return at

static func below_damage(building: Dictionary) -> float:
	return 0.60 if level(building) >= 5 else 0.85
