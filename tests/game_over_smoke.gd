extends SceneTree
## The game ends when raiders break the main council yard, and only then.

const Sim = preload("res://scripts/simulation.gd")
const Rules = preload("res://scripts/raid_rules.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const HERO := "555555555555555555555555555555555555555555555555"
const FRIEND := "666666666666666666666666666666666666666666666666"
const SIEGE_LIMIT := 900.0

var path := "user://game-over-%d.json" % Time.get_ticks_usec()
var sim: Sim
var hero: String
var owner: String
var center: String
var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_open_world()
	_outpost_and_site()
	_own_demolition()
	_open_world()
	_lost_raid()
	_after_loading()
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("GAME_OVER_SMOKE_OK" if _passed else "GAME_OVER_SMOKE_FAILED")
	quit(0 if _passed else 1)

func _open_world() -> void:
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	sim = Sim.new()
	_check(sim.open(1848, path).is_empty(), "open a world")
	hero = sim.login(1, HERO, "Mason")
	Worlds.settle(sim, hero, 1, "oakwood")
	owner = sim.settlement_owner(hero)
	center = sim.altar_id(owner)
	_check(not center.is_empty() and sim.snapshot(hero).game_over.is_empty(), "a village stands and the game goes on")

func _outpost_and_site() -> void:
	var middle := Vector2i(Sim.position(sim.data.buildings[center]))
	var outpost: String = sim.place_building(owner, "settlement_center", middle + Vector2i(14, 0), {})
	_break(outpost)
	_check(_plays(), "a building site of an outpost is no loss of the game")
	outpost = sim.place_building(owner, "settlement_center", middle + Vector2i(14, 0), {})
	sim.data.buildings[outpost].progress = 100.0
	sim.building_finished(sim.data.buildings[outpost])
	_break(outpost)
	_check(_plays() and not sim.center_rebuild_required(owner), "a lost outpost hall neither")

func _own_demolition() -> void:
	var player: Dictionary = sim.data.players[hero]
	var door: Vector2i = sim.entrance_of(sim.data.buildings[center])
	player.x = door.x
	player.y = door.y
	sim.data.first_raid.merge({"state": "active", "owner": owner}, true)
	sim.clock += 1.0
	_check(sim.command(1, "demolish", [center]) == "demolish_under_raid" and sim.data.buildings.has(center), "nobody takes the yard down during a raid")
	sim.data.first_raid.state = "completed"
	sim.clock += 1.0
	_check(sim.command(1, "demolish", [center]).begins_with("demolished") and _plays() and sim.center_rebuild_required(owner),
		"between raids the village may move its yard")

func _lost_raid() -> void:
	var raid := Rules._schedule_at({"state": "scheduled", "id": "last-raid", "serial": 10, "wave": 10,
		"target": "", "owner": "", "loot_pending": {}}, 19 * 60, 19 * 1440)
	sim.data.first_raid = raid
	sim.data.raids_repelled[owner] = 9
	sim.calendar_offset = float(raid.due_at) - sim.clock + 0.2
	sim.raid.advance(0.0)
	_check(raid.state == "active", "the tenth raid begins")
	# The heroes are far away, and the few guards cannot stop twenty raiders.
	var player: Dictionary = sim.data.players[hero]
	player.x += 60.0
	var began := sim.clock
	while _plays() and sim.clock - began < SIEGE_LIMIT:
		player.health = 100.0
		sim.advance(0.1)
	print("  the yard fell after %.0f s" % (sim.clock - began))
	_check(not _plays() and not sim.data.buildings.has(center), "raiders break the yard by themselves and the game is over")
	var record: Dictionary = sim.snapshot(hero).game_over
	_check(int(record.get("day", 0)) == 20 and int(record.get("wave", 0)) == 10 and int(record.get("repelled", 0)) == 9
		and int(record.get("kills", 0)) == int(raid.get("td_stats", sim.data.get("td_reports", {}).get(owner, {})).get("kills", -1)), "the record tells the day, the wave and the kills: %s" % record)
	var clock := sim.clock
	var place := Sim.position(player)
	sim.input_for(1, Vector2.RIGHT, false, false)
	for _step in 20:
		sim.advance(0.1)
	_check(sim.clock == clock and Sim.position(player) == place, "the world stands still")
	_check(sim.command(1, "build", ["campfire", Vector2i(place) + Vector2i(2, 0), 0]) == "game_over", "and takes no orders")

func _after_loading() -> void:
	# The finished world was written down without any wish of the players.
	var deadline := Time.get_ticks_msec() + 20000
	while sim._writing != null and Time.get_ticks_msec() < deadline:
		sim.advance(0.1)
		OS.delay_msec(10)
	var record: Dictionary = sim.data.game_over
	sim = Sim.new()
	_check(sim.open(1848, path).is_empty() and not _plays(), "a finished game stays finished after loading")
	var guest := sim.login(2, FRIEND, "Archer")
	var seen: Dictionary = sim.snapshot(guest).game_over
	_check(["day", "wave", "repelled", "kills"].all(func(key: String) -> bool: return int(seen[key]) == int(record[key])), "a friend who comes later sees the same end")

func _break(id: String) -> void:
	sim._damage_building(id, 1.0e6)
	_check(not sim.data.buildings.has(id), "the building falls")

func _plays() -> bool:
	return not sim.data.has("game_over")

func _check(condition: bool, message: String) -> void:
	print("  ", "ok   " if condition else "FAIL ", message)
	_passed = _passed and condition
