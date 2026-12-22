extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const Sites = preload("res://scripts/expedition_sites.gd")
const TOKEN := "wildlands-cache-smoke-first"
const GUEST_TOKEN := "wildlands-cache-smoke-second"
var save_path := "user://wildlands-cache-smoke-%d.json" % Time.get_ticks_usec()

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var passed := _verify()
	for suffix in ["", ".bak", ".tmp"]:
		var path := ProjectSettings.globalize_path(save_path + suffix)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	if passed:
		print("WILDLANDS_CACHE_OK placement, construction, fog, whole reward, competition, pickup and legacy reload")
	quit(0 if passed else 1)

func _verify() -> bool:
	var legacy := Sim.new()
	if not _check(legacy.open(1848, save_path).is_empty(), "create world"):
		return false
	var owner := legacy.login(1, TOKEN, "Explorer", {}, 1)
	Sim.Pack.add(legacy.data.players[owner].bag, "branch", 7)
	legacy.data.players[owner].bag = legacy.data.players[owner].bag.slice(0, Sim.Pack.LEGACY_SLOT_COUNT)
	legacy.data.version = Sim.Saves.TEAM_SETTLEMENT_VERSION
	legacy.data.erase("expedition_sites")
	if not _check(legacy.save() == OK, "prepare existing v13 world"):
		return false

	var sim := Sim.new()
	if not _check(sim.open(0, save_path).is_empty() and not sim.data.has("expedition_sites")
			and sim.login(1, TOKEN, "Explorer") == owner, "open old world and preserve profile"):
		return false
	var player: Dictionary = sim.data.players[owner]
	var sites: Dictionary = sim.data.get("expedition_sites", {})
	if not _check(sites.size() == 3 and Sim.Pack.summary(player.bag).branch == 7
			and Sites.known(sim, {}, []).is_empty(), "retain inventory, seed three sites and hide unsurveyed land"):
		return false
	var cache_id := ""
	var origin := Vector2i(player.spawn_x, player.spawn_y)
	for id: String in sites:
		var site: Dictionary = sites[id]
		var cell := Vector2i(site.x, site.y)
		var path: Array[Vector2i] = sim.world.find_path(origin, cell, sim.navigation_blockers(), 2500)
		if not _check(not path.is_empty() and path.size() <= 42 and sim.world.resource_at(cell).is_empty(), "reachable site %s" % id):
			return false
		if site.kind == "ruins":
			cache_id = id
	if not _check(not cache_id.is_empty(), "ruins are among seeded locations"):
		return false

	var site: Dictionary = sites[cache_id]
	var cell := Vector2i(site.x, site.y)
	_stand(player, cell)
	if not _check(not sim.snapshot(owner).sites[cache_id].opened and sim.can_build_at(cell), "visible unopened site allows construction"):
		return false
	var building := sim.place_building(sim.settlement_owner(owner), "warning_sign", cell, {})
	sim.advance(0.05)
	if not _check(sim.data.buildings[building].progress == 0.0 and not site.opened and sim.data.drops.is_empty()
			and not sim.snapshot(owner).get("sites", {}).has(cache_id), "unfinished building conceals and protects the site"):
		return false
	sim._destroy_building(building, sim.data.buildings[building])
	var guest := sim.login(2, GUEST_TOKEN, "Visitor", {}, 1)
	_stand(sim.data.players[guest], cell)

	for index in range(Sim.MAX_GROUND_PILES):
		sim.data.drops["fill_%d" % index] = {"x": origin.x, "y": origin.y, "item": "stone", "qty": 1}
	var serial := int(sim.data.next_id)
	sim.advance(0.05)
	sim.data.drops.erase("fill_0")
	sim.advance(0.05)
	if not _check(not site.opened and sim.data.drops.size() == Sim.MAX_GROUND_PILES - 1
			and int(sim.data.next_id) == serial, "insufficient space leaves drops, counter and cache unchanged"):
		return false
	sim.data.drops.erase("fill_1")
	sim.advance(0.05)
	sim.advance(0.05)
	if not _check(site.opened and sim.data.drops.size() == Sim.MAX_GROUND_PILES
			and int(sim.data.next_id) == serial + 2, "two visitors grant only one whole reward"):
		return false
	for index in range(2, Sim.MAX_GROUND_PILES):
		sim.data.drops.erase("fill_%d" % index)
	sim.refresh_spatial()
	var expected: Dictionary = Sites.LOOT[site.kind]
	var reward := {}
	var nail_drop := ""
	for id: String in sim.snapshot(guest).drops:
		var drop: Dictionary = sim.data.drops.get(id, {})
		if drop.get("group") == "site_" + cache_id:
			reward[drop.item] = int(drop.qty)
			if drop.item == "nails":
				nail_drop = id
	if not _check(reward == expected and sim.snapshot(guest).sites[cache_id].opened
			and sim.command(2, "pickup", [nail_drop]) == "picked_up:5", "server snapshot and normal pickup convey the documented loot"):
		return false

	var outside_sight := cell + (Vector2i.UP if cell.y >= 0 else Vector2i.DOWN) * 26
	_stand(player, outside_sight)
	var distant: Dictionary = sim.snapshot(owner).sites.get(cache_id, {})
	if not _check(not distant.is_empty() and not distant.has("opened"), "explored marker does not reveal opened status through fog"):
		return false
	_stand(player, cell)
	if not _check(sim.save() == OK, "save opened cache and remaining reward"):
		return false
	var restored := Sim.new()
	if not _check(restored.open(999, save_path).is_empty() and restored.login(1, TOKEN, "Explorer") == owner
			and restored.login(2, GUEST_TOKEN, "Visitor") == guest, "reload both profiles in the same world"):
		return false
	restored.advance(0.05)
	var remaining: Dictionary = restored.data.drops.values()[0] if restored.data.drops.size() == 1 else {}
	return _check(restored.data.expedition_sites[cache_id].opened and remaining.get("item") == "cloth"
		and int(remaining.get("qty", 0)) == 2 and Sim.Pack.summary(restored.data.players[guest].bag).nails == 5,
		"remaining and collected loot both survive reload without respawning")

func _stand(player: Dictionary, cell: Vector2i) -> void:
	player.x = cell.x
	player.y = cell.y

func _check(condition: bool, message: String) -> bool:
	if not condition:
		printerr("WILDLANDS_CACHE_FAILED ", message)
	return condition
