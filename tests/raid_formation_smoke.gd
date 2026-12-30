extends SceneTree
## godot --headless --path . -s tests/raid_formation_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Rules = preload("res://scripts/raid_rules.gd")
const World = preload("res://scripts/world_system.gd")
const Raids = preload("res://scripts/raid_system.gd")
var failed := false

class Clearing extends World:
	func is_walkable(cell: Vector2i) -> bool:
		return absi(cell.x) <= 16 and absi(cell.y) <= 10

	func resource_at(_cell: Vector2i) -> String:
		return ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var path := "user://raid-formation-%d.json" % Time.get_ticks_usec()
	var sim := Sim.new()
	_check(sim.open(1848, path).is_empty(), "open a fresh world")
	sim.world = Clearing.new()
	var hero := sim.login(1, "a".repeat(48), "Лада")
	var player: Dictionary = sim.data.players[hero]
	player.x = 0
	player.y = 0
	var owner := sim.settlement_owner(hero)
	var hall := sim.place_building(owner, "settlement_center", Vector2i(7, 0), {})
	var building: Dictionary = sim.data.buildings[hall]
	building.progress = 100.0
	sim.building_finished(building)
	sim.data.first_raid.merge({"state": "active", "owner": owner, "target": hall}, true)
	var ids: Array[String] = []
	for index in 4:
		var id := "formation_%d" % index
		ids.append(id)
		var actor := Rules.warrior(1, index)
		actor.merge({"raid_id": sim.data.first_raid.id, "state": "advance", "x": -6.0, "y": 0.0, "attack_at": 0.0})
		sim.data.bandits[id] = actor
	var sides := {}
	var last := -INF
	var swings := 0
	for step in 50:
		var before := float(player.health)
		_step(sim)
		if before > float(player.health):
			_check(before - float(player.health) <= Rules.BANDIT_DAMAGE, "one fighter hits at a time")
			_check(sim.clock - last >= Raids.STRIKE_GAP, "the group spaces its blows")
			last = sim.clock
			swings += 1
		sides.clear()
		for id in ids:
			var actor: Dictionary = sim.data.bandits[id]
			if actor.state == "attack":
				sides[Vector2i(Sim.position(actor).round())] = true
		if sides.size() == ids.size() and swings >= 4:
			break
	_check(swings >= 4, "attackers reach the hero")
	_check(sides.size() == ids.size(), "a group starting on one tile separates into four attack positions")
	_check(sides.keys().any(func(p: Vector2i) -> bool: return p.y > 0) and sides.keys().any(func(p: Vector2i) -> bool: return p.y < 0),
		"the group attacks from both flanks")
	sim.intents[hero].grace_until = INF
	for id in ids:
		sim.raid.forget_actor_route(id)
		sim.data.bandits[id].merge({"x": 1.0, "y": 0.0, "attack_at": 0.0, "state": "advance"}, true)
	var hp := float(building.hp)
	var approaches := {}
	for step in 48:
		var before := float(building.hp)
		_step(sim)
		_check(before - float(building.hp) <= Raids.STRUCTURE_DAMAGE, "the hall takes one blow at a time")
		if step == 0:
			for id in ids:
				var route: Array = sim.raid.siege_plan(id).get("path", [])
				if not route.is_empty():
					approaches[route.back()] = true
	_check(approaches.size() == ids.size() and float(building.hp) < hp, "four separate approaches lead to the hall")
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if not failed:
		print("RAID_FORMATION_SMOKE_OK flanks, separate siege approaches and staggered attacks")
	quit(int(failed))

func _step(sim: Sim) -> void:
	sim.clock += Rules.SIM_STEP
	sim.raid.advance(Rules.SIM_STEP)

func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr("RAID_FORMATION_SMOKE_FAILED ", label)
