extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const Forts = preload("res://scripts/fortifications.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Pack = preload("res://scripts/pack_inventory.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var sim := Sim.new()
	var path := "user://td-forts-%d.json" % Time.get_ticks_usec()
	_check(sim.open(1848, path).is_empty(), "Test world")
	var hero := sim.login(1, "9".repeat(48), "Mason")
	Worlds.settle(sim, hero, 1, "oakwood")
	var owner := sim.settlement_owner(hero)
	var center := Vector2i(Sim.position(sim.data.buildings[sim.altar_id(owner)]).round())
	var player: Dictionary = sim.data.players[hero]
	player.bag = Pack.new_bag()
	var wall := Worlds.build(sim, owner, "wood_fence", center)
	_near(sim, player, wall)
	_check(sim.use_building(hero, player, wall, "fortify") == "cost", "No construction without supplies")
	for item: String in ["plank", "nails", "stone", "clay", "iron_ingot", "metal_parts", "rope"]:
		Pack.add(player.bag, item, 45)
	# Isolate each structure's bill by topping up supplies before work on the next one.
	var structures := [wall, Worlds.build(sim, owner, "watchtower", center), Worlds.build(sim, owner, "ballista", center)]
	for id: String in structures:
		player.bag = Pack.new_bag()
		for item: String in ["plank", "nails", "stone", "clay", "iron_ingot", "metal_parts", "rope"]:
			Pack.add(player.bag, item, 45)
		_near(sim, player, id)
		var building: Dictionary = sim.data.buildings[id]
		var previous := float(building.hp)
		for target in range(2, 6):
			_check(sim.use_building(hero, player, id, "fortify") == "fence_upgrade_started", "Schedule tier %d for %s" % [target, building.type])
			_check(Forts.level(building) == target - 1, "Tier changes only when work finishes")
			sim.worker_system.work(sim, building, 100.0, player)
			_check(Forts.level(building) == target and float(building.hp) > previous, "Finish tier %d for %s" % [target, building.type])
			previous = float(building.hp)
	var finished: Dictionary = sim.data.buildings[wall]
	_near(sim, player, wall)
	sim.Places.grant(sim, "ballista")
	_check(sim.use_building(hero, player, wall, "mount_ballista") == "fence_upgrade_started", "Mounting a ballista is a paid project")
	sim.worker_system.work(sim, finished, 100.0, player)
	_check(finished.get("mounted_ballista", false), "Ballista mounted at wall height")
	_check(finished.type == "stone_fence" and Forts.deck_height(finished) == Forts.WALK_HEIGHT, "Fortified stone wall is walkable")
	_near(sim, player, wall)
	_check(sim.use_building(hero, player, wall, "ascend_fort") == "fort_climbed" and player.get("fort_stand") == wall, "Ascend the wall")
	var where := Sim.position(player)
	Forts.walk(sim, player, owner, Vector2(0.1, 0.0))
	_check(Sim.position(player).distance_to(where) > 0.05, "Walk on the deck")
	Forts.walk(sim, player, owner, Vector2(6.0, 0.0))
	_check(Sim.position(player).distance_to(where) < 0.2, "Cannot walk off the deck")
	_check(sim.use_building(hero, player, wall, "descend_fort") == "fort_descended", "Descend to clear ground")
	_near(sim, player, wall)
	_check(sim.use_building(hero, player, wall, "ascend_fort") == "fort_climbed", "Re-enter the wall")
	_check(sim.save() == OK, "Save during use of a fort")
	var again := Sim.new()
	_check(again.open(1848, path).is_empty() and Forts.level(again.data.buildings[wall]) == 5, "Reload upgraded fort")
	again._damage_building(wall, 90000.0)
	_check(not again.data.players[hero].has("fort_stand") and not again.data.buildings.has(wall), "Destroying the wall releases the player")
	var legacy := {"type": "stone_fence", "progress": 100.0, "hp": 101.0}
	_check(Forts.level(legacy) == 3 and float(legacy.hp) == 101.0, "Legacy stone wall maps to tier 3 without resetting damage")
	if failed == 0:
		print("FORTIFICATIONS_SMOKE_OK upgrades, payments, wall deck, destruction and save")
	quit(mini(failed, 1))

func _near(sim: Sim, player: Dictionary, building: String) -> void:
	var point := sim.entrance_of(sim.data.buildings[building])
	player.x = float(point.x)
	player.y = float(point.y)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failed += 1
		printerr("FORTIFICATIONS_FAILED ", message)
