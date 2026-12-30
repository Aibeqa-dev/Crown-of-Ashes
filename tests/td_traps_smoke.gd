extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const Traps = preload("res://scripts/trap_system.gd")
const Gate = preload("res://scripts/gate_defenses.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Pack = preload("res://scripts/pack_inventory.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var sim := Sim.new()
	var path := "user://td-traps-%d.json" % Time.get_ticks_usec()
	_check(sim.open(1848, path).is_empty(), "Open test world")
	var hero := sim.login(1, "8".repeat(48), "Defender")
	Worlds.settle(sim, hero, 1, "oakwood")
	var owner := sim.settlement_owner(hero)
	var raid: Dictionary = sim.data.first_raid
	raid.state = "active"
	raid.owner = owner
	raid.target = sim.altar_id(owner)
	raid.spawned_at = sim.clock
	var center := Vector2i(Sim.position(sim.data.buildings[raid.target]).round())
	var rig := Worlds.build(sim, owner, Traps.LOGS, center)
	var ditch := Worlds.build(sim, owner, Traps.STAKES, center)
	var gate := Worlds.build(sim, owner, "stone_fence", center)
	var gate_record: Dictionary = sim.data.buildings[gate]
	gate_record.fort_level = 4
	gate_record.gate_axis = "z"
	var player: Dictionary = sim.data.players[hero]
	player.bag = Pack.new_bag()
	var logs_at := Sim.position(sim.data.buildings[rig])
	var stakes_at := Sim.position(sim.data.buildings[ditch])
	_add(sim, raid, "under_logs", logs_at)
	_add(sim, raid, "next_to_logs", logs_at + Vector2(0.75, 0))
	sim.traps.advance(0.05)
	_check(float(sim.data.bandits.under_logs.health) == 100.0 - Traps.LOG_DAMAGE and
		float(sim.data.bandits.next_to_logs.health) == 100.0 - Traps.LOG_DAMAGE, "Logs damage more than one target")
	sim.traps.advance(0.1)
	_check(float(sim.data.bandits.under_logs.health) == 100.0 - Traps.LOG_DAMAGE, "Logs cannot hit twice without being reset")
	var rig_record: Dictionary = sim.data.buildings[rig]
	_check(not sim.can_pay_repair(rig_record, player), "Log trap reload requires wood")
	Pack.add(player.bag, "wood", 2)
	sim.worker_system.work(sim, rig_record, 10.0, player)
	_check(Pack.summary(player.bag).get("wood", 0) == 0, "Builder work spends the wood once")
	sim.clock += Traps.LOG_RELOAD + 0.1
	_add(sim, raid, "in_ditch", stakes_at)
	sim.traps.advance(0.05)
	_check(float(sim.data.bandits.in_ditch.health) == 100.0 - Traps.STAKE_DAMAGE and sim.traps.pace("in_ditch") < 1.0,
		"Staked ditch wounds and slows")
	_check(float(sim.data.buildings[ditch].hp) < float(Sim.BUILDINGS.stake_trench.hit_points), "Stakes wear out")
	for item: String in Gate.INSTALL:
		Pack.add(player.bag, item, int(Gate.INSTALL[item]))
	_check(Gate.use(sim, owner, player, gate_record, "install_oil") == "oil_installed", "Install cauldron")
	var outside := Vector2(Gate.Placement.gate_across(gate_record.gate_axis))
	var origin := Sim.position(gate_record)
	if (Sim.position(sim.data.settlements[owner]) - origin).dot(outside) > 0.0:
		outside = -outside
	_add(sim, raid, "outside_gate", origin + outside * 2.0)
	_check(Gate.pour(sim, owner, player, gate_record) == "cost", "Pour requires oil supplies")
	for item: String in Gate.REFILL:
		Pack.add(player.bag, item, int(Gate.REFILL[item]))
	_check(Gate.pour(sim, owner, player, gate_record) == "oil_poured", "Oil cast")
	_check(float(sim.data.bandits.outside_gate.health) == 100.0 - Gate.DAMAGE, "Oil damages enemies outside the gate")
	_check(Gate.pour(sim, owner, player, gate_record) == "oil_reloading", "Cauldron cooldown")
	_check(sim.save() == OK, "Save cooling cauldron")
	var again := Sim.new()
	_check(again.open(1848, path).is_empty() and is_equal_approx(float(again.data.buildings[gate].oil_ready_at), float(gate_record.oil_ready_at)),
		"Fortification mechanism retains its cooldown")
	if failed == 0:
		print("TD_TRAPS_SMOKE_OK log splash and rearm, stake damage and slow, cauldron cost and cooldown")
	quit(mini(failed, 1))

func _add(sim: Sim, raid: Dictionary, id: String, at: Vector2) -> void:
	sim.data.bandits[id] = {"variant": "", "raid_id": raid.id, "state": "advance", "health": 100.0, "max_health": 100.0,
		"x": at.x, "y": at.y, "facing_x": 1.0, "facing_y": 0.0}

func _check(condition: bool, message: String) -> void:
	if not condition:
		failed += 1
		printerr("TD_TRAPS_FAILED ", message)
