extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const Wildlife = preload("res://scripts/wildlife_system.gd")
const Species = preload("res://scripts/wildlife_catalog.gd")
const SEED := 742190
const PROFILE := "wildlife-smoke-profile"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var base := "user://wildlife-smoke-%d" % Time.get_ticks_usec()
	var sim := Sim.new()
	var second := Sim.new()
	if not _check(sim.open(SEED, base + ".json").is_empty() and second.open(SEED, base + "-second.json").is_empty(), "open worlds"):
		return
	var owner := sim.login(1, PROFILE, "Охотник")
	second.login(1, PROFILE, "Охотник")
	for tick in range(3):
		sim.advance(0.66)
		second.advance(0.66)
	if not _check(sim.data.animals == second.data.animals and not sim.data.animals.is_empty(), "seeded placement and movement agree"):
		return
	var first_by_species := {}
	var counts := {}
	for id in sim.data.animals:
		var row: Dictionary = sim.data.animals[id]
		# The bear of the den lives where its cave is.
		if id == "den_bear":
			first_by_species[row.species] = str(id)
			continue
		var home := Vector2i(row.home_x, row.home_y)
		var rule: Dictionary = Species.SPECIES[row.species]
		var key := "%s:%s" % [Vector2i((Vector2(home) / Species.REGION_SIDE).floor()), row.species]
		counts[key] = int(counts.get(key, 0)) + 1
		if not _check(rule.terrain.has(sim.world.terrain(home)) and sim.can_move(Vector2(home)) and counts[key] <= rule.limit, "habitat and regional limit"):
			return
		if not first_by_species.has(row.species):
			first_by_species[row.species] = str(id)
	if not _check(first_by_species.size() == Species.SPECIES.size(), "both wild species spawned"):
		return
	var pig: String = first_by_species.pig
	var pig_row: Dictionary = sim.data.animals[pig]
	var point := Sim.position(pig_row)
	if not _check(sim.attack_wildlife({"x": point.x + 6.0, "y": point.y}, pig, Vector2.LEFT, "stone_sword") == "miss", "combat checks melee reach"):
		return
	if not _check(sim.wildlife.hit(pig, 6.0, point + Vector2.RIGHT) == "animal_hit" and pig_row.state == "flee" and pig_row.hp < pig_row.max_hp, "hit makes pig flee"):
		return
	for number in range(Sim.MAX_GROUND_PILES):
		sim.data.drops["full%d" % number] = {"x": 0.0, "y": 0.0, "item": "stone", "qty": 1}
	if not _check(sim.wildlife.hit(pig, 99.0, point) == "animal_killed" and pig_row.has("pending_loot") and not Wildlife.visible(pig_row), "full map preserves undropped loot on an exhausted animal"):
		return
	sim.refresh_spatial()
	if not _check(not sim.snapshot(owner).animals.has(pig) and sim.save() == OK, "dead animal hidden in snapshot and saved"):
		return
	var reloaded := Sim.new()
	if not _check(reloaded.open(SEED, base + ".json").is_empty(), "reload with pending loot"):
		return
	reloaded.login(1, PROFILE, "Охотник")
	var saved_row: Dictionary = reloaded.data.animals[pig]
	if not _check(saved_row.has("pending_loot") and not Wildlife.visible(saved_row) and reloaded.data.wildlife_regions == sim.data.wildlife_regions, "depletion, pending loot and visited regions retained after reload"):
		return
	reloaded.data.drops.clear()
	reloaded.advance(0.66)
	if not _check(_loot_valid(reloaded, pig, "pig") and not saved_row.has("pending_loot"), "pig loot placed once capacity frees"):
		return
	var chicken: String = first_by_species.chicken
	var chicken_row: Dictionary = reloaded.data.animals[chicken]
	if not _check(reloaded.wildlife.hit(chicken, 99.0, Sim.position(chicken_row)) == "animal_killed" and _loot_valid(reloaded, chicken, "chicken"), "chicken loot matches configured amounts"):
		return
	var piles: int = reloaded.data.drops.size()
	var pig_home := Vector2i(saved_row.home_x, saved_row.home_y)
	# A new footprint on the old habitat must not conceal a restored animal inside a building.
	reloaded.footprint[pig_home] = "test_footprint"
	reloaded.clock = float(saved_row.respawn_at) + 0.1
	reloaded.wildlife.advance(0.66)
	var recovered: Dictionary = reloaded.data.animals[pig]
	if not _check(Wildlife.visible(recovered) and int(recovered.cycle) == 1 and Vector2i(recovered.home_x, recovered.home_y) != pig_home and reloaded.data.drops.size() == piles, "same pig ID respawns at a new open habitat without duplicate loot"):
		return
	reloaded.data.players[owner].x += 96.0
	reloaded.wildlife.advance(0.66)
	if not _check(reloaded.data.animals.size() > sim.data.animals.size(), "visiting new map regions discovers another population"):
		return
	if not _check(_loot_spread(reloaded, [pig, chicken]), "samples vary and remain inside the pig and chicken loot ranges"):
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(base + ".json"))
	print("WILDLIFE_SMOKE_OK seeded habitat, melee, loot, save/reload, occupied habitat and regional travel")
	quit(0)

func _loot_spread(sim: RefCounted, exclude: Array) -> bool:
	var meat_quantities := {"pig": {}, "chicken": {}}
	for id: String in sim.data.animals:
		var animal: Dictionary = sim.data.animals[id]
		if id in exclude or id == "den_bear" or not Wildlife.visible(animal):
			continue
		if sim.wildlife.hit(id, 99.0, Sim.position(animal)) != "animal_killed" or not _loot_valid(sim, id, animal.species):
			return false
		for drop in sim.data.drops.values():
			if drop.get("group") == id and drop.item in ["raw_meat", "raw_chicken"]:
				meat_quantities[animal.species][int(drop.qty)] = true
	return meat_quantities.pig.size() > 1 and meat_quantities.chicken.size() > 1


func _loot_valid(sim: RefCounted, group: String, species: String) -> bool:
	var expected: Dictionary = Species.SPECIES[species].loot
	var actual := {}
	for drop in sim.data.drops.values():
		if drop.get("group") != group:
			continue
		if actual.has(drop.item) or not expected.has(drop.item):
			return false
		actual[drop.item] = int(drop.qty)
	for item in expected:
		var entry: Dictionary = expected[item]
		var limits: Vector2i = entry.amount
		var quantity := int(actual.get(item, 0))
		if quantity == 0 and float(entry.chance) < 1.0:
			continue
		if quantity < limits.x or quantity > limits.y:
			return false
	return true


func _check(condition: bool, description: String) -> bool:
	if not condition:
		printerr("WILDLIFE_SMOKE_FAILED: " + description)
		quit(1)
	return condition
