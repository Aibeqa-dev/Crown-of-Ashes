extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const Forts = preload("res://scripts/fortifications.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const CENTER := Vector2i(-3, 20)

var sim := Sim.new()
var failed := false
var hero: String
var owner: String

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var path := "user://wall-guards-%d.json" % Time.get_ticks_usec()
	_check(sim.open(1848, path).is_empty(), "Create the village")
	hero = sim.login(1, "7".repeat(48), "Archer")
	Worlds.settle(sim, hero, 5, "oakwood")
	var mate := sim.login(2, "8".repeat(48), "Mason")
	owner = sim.settlement_owner(hero)
	var fighters := sim.fighter_ids(owner)
	if fighters.size() < 2 or owner != sim.settlement_owner(mate):
		_check(false, "Two players and at least two guards")
		quit(1)
		return

	# The east wall was built from outside. All archers are now inside.
	Worlds.clear_glade(sim, CENTER)
	var east := CENTER + Vector2i(3, 0)
	var inside := east + Vector2i.LEFT
	var outside := east + Vector2i.RIGHT
	var post := _wall(east, outside)
	for dx in range(-3, 4):
		for dy in range(-3, 4):
			var tile := CENTER + Vector2i(dx, dy)
			if max(abs(dx), abs(dy)) == 3 and tile != east:
				_wall(tile, tile + Vector2i.DOWN)
	for id in fighters:
		_put(sim.data.npcs[id], CENTER)
	var player: Dictionary = sim.data.players[hero]
	_put(player, inside)
	_put(sim.data.players[mate], inside + Vector2i.UP)
	_check(sim.entrance_of(sim.data.buildings[post]) == outside, "Initial entrance is on the unreachable side")
	_check(sim.raid.route_to(sim, CENTER, outside, false, null).is_empty(), "Enclosed courtyard")
	sim.clock += 0.3
	for peer in [1, 2]:
		_check(_command(peer, post, "post_wall_guard") == "fort_guard_order", "Reserve one spot")
	sim.refresh_spatial()
	for id: String in [hero, mate]:
		var frame := sim.snapshot(id)
		var orders := Forts.guards_at(frame.residents, owner, post)
		_check(orders.size() == 2 and Forts.guards_at(frame.npcs, owner, post).size() == 2,
			"Both clients count both orders before arrival")
		for guard in orders:
			_check(not guard.has("fort_stand"), "Pending orders are distinct from stationed guards")
	sim.clock += 0.3
	_check(_command(1, post, "post_wall_guard") == "fort_guard_full", "Two pending orders fill the section")
	_check(_command(2, post, "mount_ballista") == "fort_guard_busy", "No mount over an order")
	_check(sim.save() == OK, "Save orders in transit")
	sim = Sim.new()
	_check(sim.open(1848, path).is_empty(), "Load without cached routes")
	for i in 20:
		sim.clock += 0.3
		for id in fighters:
			sim.raid.tick_guard(id, sim.data.npcs[id], 0.3)
	for id in fighters.slice(0, 2):
		_check(sim.data.npcs[id].get("fort_stand") == post, "Find the interior approach after loading")

	_check(sim.save() == OK, "Save the ascent side")
	sim = Sim.new()
	_check(sim.open(1848, path).is_empty(), "Restore stationed archers")
	for i in 2:
		_check(sim.post_wall_guard(owner, post, true) == "fort_guard_recalled", "Recall one archer")
	var landed := {}
	for id in fighters.slice(0, 2):
		var guard: Dictionary = sim.data.npcs[id]
		var tile := Vector2i(Sim.position(guard))
		_check(not guard.has("fort_order") and not guard.has("fort_stand") and not guard.has("fort_side"), "Release order and landing side")
		_check(tile == inside or not sim.raid.route_to(sim, tile, inside, false, null).is_empty(), "Return to the same courtyard")
		landed[tile] = true
	_check(landed.size() == 2 and landed.has(inside), "Use two different interior landing cells")

	hero = sim.login(1, "7".repeat(48), "Archer")
	player = sim.data.players[hero]
	_put(player, inside)
	player.bag = Pack.new_bag()
	Pack.add(player.bag, "wood", 3)
	Pack.add(player.bag, "rope", 1)
	sim.clock += 0.3
	_check(_command(1, post, "install_fort_ladder") == "fort_ladder_installed", "Install stairs")
	sim.clock += 0.3
	_check(_command(1, post, "ascend_fort") == "fort_ladder_ascending", "Use the inner stairs")
	sim.clock += 3.1
	if player.has("fort_climb"):
		Forts.advance_climb(sim, player)
	_check(player.get("fort_stand") == post, "Stand on own wall")
	_check(_command(1, post, "post_wall_guard") == "fort_guard_order", "Assign from deck")
	sim.clock += 0.3
	_check(_command(1, post, "recall_wall_guard") == "fort_guard_recalled", "Recall from deck")
	# An archer stationed before the arrival side was saved can use the stairs.
	for id in fighters:
		_put(sim.data.npcs[id], inside)
	var legacy: Dictionary = sim.data.npcs[fighters[0]]
	legacy.fort_order = post
	sim.raid.tick_guard(fighters[0], legacy, 0.3)
	legacy.erase("fort_side")
	sim.clock += 0.3
	_check(_command(1, post, "recall_wall_guard") == "fort_guard_recalled", "Recall legacy guard from deck")
	_check(Sim.position(legacy).x < east.x, "Use the stair side for legacy guards")
	var opposite: String = sim.footprint[CENTER + Vector2i(-3, 0)]
	sim.clock += 0.3
	_check(_command(1, opposite, "post_wall_guard") == "near_entrance", "A different section still requires proximity")

	# Enclose the only accessible approach after a new order. It must expire.
	for id in fighters:
		_put(sim.data.npcs[id], CENTER)
	_check(sim.post_wall_guard(owner, opposite) == "fort_guard_order", "Order before construction")
	_wall(CENTER + Vector2i(-2, 0), CENTER)
	for i in 10:
		sim.clock += 0.3
		sim.raid.tick_guard(fighters[0], sim.data.npcs[fighters[0]], 0.3)
	_check(Forts.guards_at(sim.data.npcs, owner, opposite).is_empty(), "Release an unreachable reservation")
	_check(sim.post_wall_guard(owner, opposite) == "fort_guard_unreachable", "Do not reserve unreachable posts")
	if not failed:
		print("WALL_GUARDS_SMOKE_OK two clients, inside approach, post and recall, landing side, save and blocked routes")
	quit(int(failed))

func _wall(tile: Vector2i, from: Vector2i) -> String:
	_put(sim.data.players[hero], from)
	var id := sim.place_building(owner, "stone_fence", tile, {}, 0, hero)
	var wall: Dictionary = sim.data.buildings[id]
	wall.progress = 100.0
	wall.fort_level = Forts.WALK_LEVEL
	sim.building_finished(wall)
	return id

func _command(peer: int, post: String, verb: String) -> String:
	return sim.command(peer, "use_building", [post, verb])

func _put(actor: Dictionary, tile: Vector2i) -> void:
	actor.x = tile.x
	actor.y = tile.y

func _check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		printerr("WALL_GUARDS_FAILED ", message)
