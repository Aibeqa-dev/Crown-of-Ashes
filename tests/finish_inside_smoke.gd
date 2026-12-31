extends SceneTree
## A building is finished although people stand inside, and nobody is left in its walls.

const Sim = preload("res://scripts/simulation.gd")
const World = preload("res://scripts/world_system.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Prediction = preload("res://scripts/player_prediction.gd")
const SITE := Vector2i(8, 0)

class FlatWorld extends World:
	func _terrain_value(_cell: Vector2i) -> int:
		return Tile.PLAIN

	func resource_at(_cell: Vector2i) -> String:
		return ""

var sim: Sim
var owner := ""
var player: Dictionary
var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_open_village()
	_check_closed_site()
	_check_first_stroke()
	_check_every_cell()
	_check_resident()
	_check_raider_and_ladder()
	_check_behind_fence()
	_check_fence()
	_check_no_ground()
	if _passed:
		print("FINISH_INSIDE_OK closed site, first stroke, house from every cell, resident, raider, ladder waits, house by a fence, fence, no free ground")
	quit(0 if _passed else 1)

func _open_village() -> void:
	sim = Sim.new()
	_check(sim.open(1848, "user://finish-inside-%d.json" % Time.get_ticks_usec()).is_empty(), "Open a world")
	sim.world = FlatWorld.new(1848)
	sim.last_save = INF
	var id := sim.login(1, "ab".repeat(24), "Строитель")
	owner = sim.settlement_owner(id)
	player = sim.data.players[id]
	sim.data.bandits.clear()
	sim.data.rescue_camps.clear()
	sim.data.expedition_sites.clear()
	var center := _place("settlement_center", Vector2i.ZERO)
	center.progress = 100.0
	sim.building_finished(center)

func _place(kind: String, cell: Vector2i) -> Dictionary:
	return sim.data.buildings[sim.place_building(owner, kind, cell, {})]

func _remove(building: Dictionary) -> void:
	var id: String = sim.data.buildings.find_key(building)
	for cell in Placement.building_cells(building):
		sim.footprint.erase(cell)
	sim.by_owner[owner].erase(id)
	sim.data.buildings.erase(id)
	sim._route_footprint_dirty = true

func _stand(actor: Dictionary, cell: Vector2) -> void:
	actor.x = cell.x
	actor.y = cell.y

## Works on a building that lacks only the last stroke.
func _finish(building: Dictionary) -> bool:
	building.progress = 99.9
	sim.worker_system.construct(sim, building, 1.0)
	return float(building.progress) >= 100.0

func _is_outside(actor: Dictionary, building: Dictionary) -> bool:
	var cell := Vector2i(Sim.position(actor).round())
	return cell not in Placement.building_cells(building) and not sim.footprint.has(cell) and sim.can_move(Vector2(cell))

## The host and the guest's own prediction agree on it.
func _check_closed_site() -> void:
	var house := _place("house", SITE)
	var cells := Placement.building_cells(house)
	var inside := Vector2(cells[0])
	var guest := Prediction.new()
	guest.setup(sim.world)
	for progress: float in [0.0, 1.0, 50.0, 100.0]:
		house.progress = progress
		guest._built = {cells[0]: house}
		var enters := sim._hero_passes(inside + Vector2.LEFT, inside, false)
		_check(enters == (progress == 0.0), "Walk into the site at %d %%: %s" % [progress, enters])
		_check(guest._free(inside + Vector2.LEFT, inside) == enters, "The guest meets the same site")
	house.progress = 50.0
	_check(sim._hero_passes(inside, inside + Vector2.LEFT, false), "Whoever is still inside can leave")
	_remove(house)

func _check_first_stroke() -> void:
	var house := _place("house", SITE)
	var entrance := sim.entrance_of(house)
	for cell in Placement.building_cells(house):
		_stand(player, Vector2(cell))
		var could_build := sim.near_entrance(player, house)
		house.progress = 0.0
		sim.worker_system.construct(sim, house, 0.1)
		_check(float(house.progress) > 0.0 and float(house.progress) < 99.0, "The work begins")
		_check(_is_outside(player, house), "The hero is out of the site from %s" % cell)
		_check(not could_build or sim.near_entrance(player, house), "The builder at %s can go on, entrance %s" % [cell, entrance])
	_remove(house)

func _check_every_cell() -> void:
	var house := _place("house", SITE)
	for cell in Placement.building_cells(house):
		_stand(player, Vector2(cell) + Vector2(0.2, -0.1))
		_check(_finish(house), "The house is finished around the hero at %s" % cell)
		_check(_is_outside(player, house), "The hero stands outside after %s" % cell)
		_check(Sim.position(player).distance_to(Vector2(cell)) < 4.0, "The hero is not taken far from %s" % cell)
		var way: Array[Vector2i] = sim.world.find_path(Vector2i(Sim.position(player)), sim.entrance_of(house), sim.navigation_blockers())
		_check(Vector2i(Sim.position(player)) == sim.entrance_of(house) or not way.is_empty(), "The hero can walk on")
	var before := Vector2(house.x, house.y) + Vector2(20.0, 0.0)
	_stand(player, before)
	_check(_finish(house) and Sim.position(player) == before, "Whoever is not inside stays where they are")
	_remove(house)

func _check_resident() -> void:
	var house := _place("house", SITE)
	sim.send_rescued_resident(owner, {"name": "Житель"}, "", SITE, SITE)
	var npc: Dictionary = sim.data.npcs.values()[0]
	_stand(npc, Vector2(SITE))
	_check(_finish(house) and _is_outside(npc, house), "A resident steps out too")
	_stand(npc, Vector2(-30, -30))
	_remove(house)

func _check_raider_and_ladder() -> void:
	var house := _place("house", SITE)
	var raider := {"x": float(SITE.x), "y": float(SITE.y), "health": 50.0}
	sim.data.bandits["raider"] = raider
	_check(_finish(house) and _is_outside(raider, house), "A raider inside does not hold the work up")
	_stand(raider, Vector2(SITE))
	raider.leap = {}
	_check(not _finish(house), "A leaping raider lands first")
	_stand(player, Vector2(SITE))
	sim.data.bandits.clear()
	player.fort_climb = {}
	_check(not _finish(house), "A hero on a ladder is not pulled off it")
	player.erase("fort_climb")
	_check(_finish(house), "The work goes on after that")
	_remove(house)

## A closed fence right behind the house: the nearest free cells are outside of the village.
func _check_behind_fence() -> void:
	var house := _place("house", SITE)
	var cells := Placement.building_cells(house)
	var entrance := sim.entrance_of(house)
	var ring: Array[Dictionary] = []
	var area := Rect2i(cells[0], cells[-1] - cells[0] + Vector2i.ONE).grow(1)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			if cell not in cells and cell != entrance:
				ring.append(_place("wood_fence", cell))
				ring[-1].progress = 100.0
	for cell in cells:
		_stand(player, Vector2(cell))
		_check(_finish(house) and _is_outside(player, house), "Step out of the fenced house")
	for part in ring:
		_remove(part)
	# A gap one cell wide, closed at both ends, lies behind the house.
	var back := area.position.y if entrance.y > cells[0].y else area.end.y - 1
	var away := -1 if back == area.position.y else 1
	ring.clear()
	for x in range(area.position.x - 1, area.end.x + 1):
		ring.append(_place("wood_fence", Vector2i(x, back + away)))
	for x: int in [area.position.x, area.end.x - 1]:
		ring.append(_place("wood_fence", Vector2i(x, back)))
	for part in ring:
		part.progress = 100.0
	_stand(player, Vector2(cells[1].x, back - away))
	_check(_finish(house), "Finish the house with a gap behind it")
	_check(int(player.y) != back and int(player.y) != back + away * 2, "Nobody is locked in the gap or put behind the fence: %s" % Sim.position(player))
	for part in ring:
		_remove(part)
	_remove(house)

func _check_fence() -> void:
	var line: Array[Dictionary] = []
	for y in range(-3, 4):
		line.append(_place("wood_fence", SITE + Vector2i(0, y)))
		line[-1].progress = 100.0
	_stand(player, Vector2(SITE))
	_check(_finish(line[3]) and Sim.position(player) == Vector2(SITE + Vector2i.LEFT), "From the middle of a fence toward the village")
	var raider := {"x": float(SITE.x), "y": float(SITE.y), "health": 50.0}
	sim.data.bandits["raider"] = raider
	_check(_finish(line[3]) and Sim.position(raider) == Vector2(SITE + Vector2i.RIGHT), "A raider is not let into the village")
	sim.data.bandits.clear()
	_stand(player, Vector2(SITE) + Vector2(0.3, 0.0))
	_check(_finish(line[3]) and Sim.position(player) == Vector2(SITE + Vector2i.RIGHT), "Otherwise to the nearer side")
	for part in line:
		_remove(part)

func _check_no_ground() -> void:
	var fence := _place("wood_fence", SITE)
	for y in range(-4, 5):
		for x in range(-4, 5):
			if Vector2i(x, y) != Vector2i.ZERO:
				sim.footprint[SITE + Vector2i(x, y)] = sim.footprint[Vector2i.ZERO]
	_stand(player, Vector2(SITE))
	_check(not _finish(fence) and Sim.position(player) == Vector2(SITE), "Without free ground the work waits as before")

func _check(passed: bool, what: String) -> bool:
	if not passed:
		_passed = false
		push_error("FINISH_INSIDE_FAILED: " + what)
		printerr("FINISH_INSIDE_FAILED: " + what)
	return passed
