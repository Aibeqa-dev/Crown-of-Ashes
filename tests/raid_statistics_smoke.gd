extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const Stats = preload("res://scripts/raid_statistics.gd")
const ReportUI = preload("res://scripts/raid_reward_ui.gd")
const Book = preload("res://scripts/raid_record_book.gd")
const Worlds = preload("res://tests/boss_worlds.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var sim := Sim.new()
	var path := "user://td-report-%d.json" % Time.get_ticks_usec()
	_check(sim.open(1848, path).is_empty(), "Fresh world")
	var hero := sim.login(1, "1".repeat(48), "Mason")
	var owner := sim.settlement_owner(hero)
	Worlds.settle(sim, hero, 1, "oakwood")
	var raid: Dictionary = sim.data.first_raid
	raid.state = "active"
	raid.owner = owner
	raid.target = sim.altar_id(owner)
	raid.size = 2
	raid.spawned_count = 2
	var origin := Sim.position(sim.data.buildings[raid.target])
	var wall := Worlds.build(sim, owner, "wood_fence", Vector2i(origin.round()))
	var turret := Worlds.build(sim, owner, "ballista", Vector2i(origin.round()))
	var pit := Worlds.build(sim, owner, "spike_pit", Vector2i(origin.round()))
	Stats.begin(sim, raid)
	_add(sim, raid, "leader", "boss_ulf", origin)
	_add(sim, raid, "warrior", "", origin + Vector2(4, 0))
	_add(sim, raid, "ram", "ram", origin + Vector2(0, 4))
	Stats.fired(raid, turret, "ballista", "ballista")
	Stats.fired(raid, pit, "spike_pit", "trap")
	sim.raid.hit("leader", 14, origin, true, "", "hero")
	sim.raid.hit("leader", 150, origin, true, "", "ballista", turret)
	sim.raid.hit("warrior", 30, origin, true, "", "guard")
	_check(sim.raid.hit("warrior", 30, origin, true, "", "guard") == "miss", "Defeated raiders cannot be counted twice")
	sim._damage_building(wall, 20)
	sim._damage_building(wall, 10)
	sim._damage_building(pit, 999)
	Stats.defender(raid, "guard", {"owner": owner}, false)
	Stats.defender(raid, "guard", {"owner": owner}, false)
	sim.clock += 22.0
	sim.raid.hit("ram", 30, origin, true, "", "trap", pit)
	sim.grant_combat_xp(hero, 15, true)
	var report: Dictionary = sim.data.td_reports[owner]
	_check(report.victory and int(report.duration) == 22, "One victory report")
	_check(int(report.kills) == 2 and int(report.bosses) == 1 and int(report.engines) == 1, "All enemy types accounted for")
	_check(float(report.damage.hero) == 14.0 and float(report.damage.ballista) == 16.0 and float(report.damage.trap) == 30.0
		and float(report.damage.guard) == 30.0, "Damage is separated and overkill excluded")
	_check(int(report.damaged) == 1 and int(report.destroyed) == 1 and int(report.downed) == 1 and not report.repair.is_empty(),
		"Damage, casualties and repairs are counted once")
	_check(int(report.experience) == 75 and not report.loot.is_empty(), "Report includes credited XP and drops")
	_check(report.devices.size() == 2 and report.devices[0].uses == 1, "Per-structure data")
	sim.raid.finish_raid(sim, raid, true)
	_check(int(sim.data.td_records[owner].kills) == 2 and int(sim.data.raids_repelled[owner]) == 1, "Repeated completion does not inflate records")
	_check(sim.save() == OK, "Save results")
	var again := Sim.new()
	_check(again.open(1848, path).is_empty() and int(again.data.td_reports[owner].kills) == 2, "Reload report")
	var archive := Book.new()
	archive.observe(report)
	archive.observe(report)
	_check(archive.totals().kills == 2, "Records book merges the same world without duplicating")
	var panel := ReportUI.new()
	var host := Control.new()
	root.add_child(host)
	host.add_child(panel)
	panel.setup("ru")
	panel.refresh(sim.RaidRewards.offer(sim, owner), hero, report)
	_check(panel.visible and panel._showing_report, "Results are presented before rewards")
	var scroll := panel._cards.get_child(0) as ScrollContainer
	_check(is_instance_valid(scroll), "A long report can be scrolled")
	panel._cards.get_child(1).pressed.emit()
	_check(not panel._showing_report, "Player can proceed to rewards")
	if failed == 0:
		print("RAID_STATISTICS_SMOKE_OK source attribution, damage, casualties, rewards, reload and records")
	quit(mini(failed, 1))

func _add(sim: Sim, raid: Dictionary, id: String, variant: String, at: Vector2) -> void:
	sim.data.bandits[id] = {"variant": variant, "raid_id": raid.id, "state": "advance", "health": 30.0, "max_health": 30.0,
		"x": at.x, "y": at.y}

func _check(condition: bool, message: String) -> void:
	if not condition:
		failed += 1
		printerr("TD_STATISTICS_FAILED ", message)
