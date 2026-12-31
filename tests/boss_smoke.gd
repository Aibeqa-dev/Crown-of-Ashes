extends "res://tests/clan_smoke.gd"
## Leaders of the raids: who comes, what their moves do and how to avoid them.

var village: Dictionary
var sim: RefCounted

func _run() -> void:
	check_order()
	check_slam()
	check_leap()
	check_fire()
	check_howl()
	check_rage()
	check_fall()
	check_reload()
	check_fight()
	for path in paths:
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if not _passed:
		quit(1)
		return
	print("BOSS_SMOKE_OK leaders, moves, rage, loot, reload and a whole raid")
	quit(0)

func check_order() -> void:
	_check(Bosses.leaders(1).is_empty(), "the first raid has no leader")
	var met := {}
	for wave in range(2, 6):
		met[Bosses.leaders(wave)[0]] = true
	_check(met.size() == Bosses.BOSSES.size(), "every leader comes once in four raids")
	var pair := Bosses.leaders(Bosses.PAIR_WAVE)
	_check(pair.size() == 2 and pair[0] != pair[1], "two different leaders come later")
	_check(RaidRules.warrior(6, 0).health > RaidRules.warrior(2, 0).health, "a leader returns stronger")
	for kind: String in Bosses.BOSSES:
		_check(ResourceLoader.exists("res://art/ash/people/%s.glb" % kind) and ResourceLoader.exists("res://art/ash/tools/%s.glb" % Bosses.BOSSES[kind].weapon), kind + " has a body and a weapon")
		for item: String in Bosses.BOSSES[kind].loot:
			_check(item in Sim.Items.STORABLE, "%s drops a real item: %s" % [kind, item])

func check_slam() -> void:
	var boss := meet("boss_gundar", Vector2(1.2, 0))
	step()
	_check(boss.has("cast") and float(village.player.health) == 100.0, "the slam is announced before it hurts")
	sim.refresh_spatial()
	var seen: Dictionary = sim.snapshot(village.id).bandits.values().filter(func(b: Dictionary) -> bool: return b.variant == "boss_gundar")[0]
	_check(seen.has("cast") and seen.cast.move == "slam" and seen.cast.spots.size() == 1, "clients see where the slam lands")
	settle(boss)
	_check(float(village.player.health) < 80.0, "the slam hurts whoever stays, health %s" % village.player.health)
	village.player.health = 100.0
	boss.move_at = 0.0
	boss.attack_at = INF
	step()
	_check(boss.has("cast"), "the slam comes again")
	move_to(village.player, Sim.position(boss) + Vector2(5, 0))
	settle(boss)
	_check(float(village.player.health) == 100.0, "stepping out of the circle avoids the slam")

func check_leap() -> void:
	var boss := meet("boss_ragna", Vector2(5, 0))
	var goal := Sim.position(village.player)
	step()
	_check(boss.has("cast") and boss.cast.move == "leap", "the leap is announced")
	settle(boss)
	_check(Sim.position(boss).distance_to(goal) < 0.2 and float(village.player.health) < 90.0, "she lands on her target")

func check_fire() -> void:
	var boss := meet("boss_morana", Vector2(6, 0))
	var start := Sim.position(boss)
	step()
	_check(boss.has("cast") and boss.cast.spots.size() == 1, "the seer marks one place")
	settle(boss)
	_check(float(village.player.health) < 90.0, "the fire burns from afar")
	for _i in 4:
		step()
	_check(Sim.position(boss) == start and boss.state == "waiting", "the seer keeps her distance")
	var hurt: Dictionary = other_raider()
	move_to(hurt, start + Vector2(1, 0))
	hurt.health = 10.0
	step()
	_check(float(hurt.health) > 10.0, "the seer heals her own")

func check_howl() -> void:
	var boss := meet("boss_ulf", Vector2(5, 0))
	var pack: Dictionary = other_raider()
	move_to(pack, Sim.position(boss) + Vector2(0, 1))
	step()
	_check(boss.has("cast") and not Bosses.frenzied(sim, pack), "the howl is announced")
	settle(boss)
	_check(Bosses.frenzied(sim, pack) and Bosses.pace(sim, pack) > 1.0, "raiders around him rage")
	_check(Bosses.damage(sim, sim.data.first_raid, pack, 9.0) > float(pack.damage), "raging raiders hit harder")
	sim.clock += Bosses.FRENZY_SECONDS
	_check(not Bosses.frenzied(sim, pack), "the rage passes")

func check_rage() -> void:
	var boss := meet("boss_ragna", Vector2(20, 0))
	var calm := Bosses.swing_interval(boss, 1.0)
	boss.health = float(boss.max_health) * 0.4
	_check(Bosses.swing_interval(boss, 1.0) < calm, "a wounded berserker strikes faster")
	_check(Bosses.swing_interval({}, 1.4) == 1.4, "ordinary raiders keep their pace")

func check_fall() -> void:
	var boss := meet("boss_gundar", Vector2(20, 0))
	var id: String = sim.data.bandits.find_key(boss)
	var raid: Dictionary = sim.data.first_raid
	var pack := other_raider()
	var before := Bosses.damage(sim, raid, pack, 9.0)
	var morale := float(village.player.get("morale", 50.0))
	_check(sim.raid.summary().bosses.size() == 1, "the leader is on the scoreboard")
	_check(sim.raid.hit(id, 100000.0, Sim.position(boss)) == "bandit_defeated", "a leader can fall")
	_check(sim.raid.summary().bosses.is_empty() and Bosses.damage(sim, raid, pack, 9.0) < before, "raiders lose heart without a leader")
	_check(float(village.player.morale) > morale, "defenders cheer")
	var dropped := {}
	for drop: Dictionary in sim.data.drops.values():
		if drop.get("group", "") == id:
			dropped[drop.item] = int(drop.qty)
	_check(dropped == Bosses.BOSSES.boss_gundar.loot, "a leader leaves a trophy: %s" % dropped)
	_check(not RaidRules.schedule_next(raid, 0).has("leaderless"), "the next raid starts with fresh courage")

func check_reload() -> void:
	var boss := meet("boss_gundar", Vector2(1.2, 0))
	step()
	_check(boss.has("cast") and sim.save() == OK, "save in the middle of a move")
	var again := Sim.new()
	_check(again.open(0, village.path).is_empty(), "reload in the middle of a move")
	again.login(1, KEY, "Алёна")
	var copy: Dictionary = again.data.bandits[sim.data.bandits.find_key(boss)]
	_check(copy.variant == "boss_gundar" and copy.has("cast"), "the move survives a reload")
	for _i in 16:
		again.clock += RaidRules.SIM_STEP
		again.raid.advance(RaidRules.SIM_STEP)
	_check(not copy.has("cast"), "the move ends after a reload")

## Nobody helps the village, so the raid runs through every branch: siege, breach, moves and leaving.
func check_fight() -> void:
	for kind: String in Bosses.BOSSES:
		var boss := meet(kind, Vector2(3, 0))
		for npc: Dictionary in sim.data.bandits.values():
			npc.attack_at = 0.0
		boss.attack_at = 0.0
		var hp := float(sim.data.buildings[village.altar].hp)
		var casts := 0
		var casting := false
		var hero: String = sim.sessions[1]
		for _i in 480:
			step()
			# The hero keeps coming back into the fight, as a player does.
			if sim.fallen.is_dead(hero):
				sim.respawn(hero, village.player)
			casts += int(boss.has("cast") and not casting)
			casting = boss.has("cast")
			_check(is_finite(float(boss.x)) and sim.can_move(Sim.position(boss)), kind + " stays on open ground")
			if not _passed or sim.data.first_raid.state != "active":
				break
		var center: Dictionary = sim.data.buildings.get(village.altar, {})
		_check(center.is_empty() or float(center.hp) < hp, kind + " wrecks the settlement")
		_check(casts > 0, kind + " uses the move, %d times" % casts)

func meet(kind: String, offset: Vector2) -> Dictionary:
	village = found_village("")
	sim = village.sim
	sim.data.first_raid.wave = Bosses.ORDER.find(kind) + Bosses.FIRST_WAVE
	begin_raid(sim)
	sim.clock += 5.0
	for id in members(sim):
		var bandit: Dictionary = sim.data.bandits[id]
		bandit.attack_at = INF
		if bandit.variant == kind:
			var spot := Sim.position(village.player)
			move_to(village.player, spot + offset if sim.can_move(spot + offset) else spot)
			move_to(bandit, Sim.position(village.player) - offset)
			village.player.health = 100.0
			for guard in 40:
				if sim.can_move(Sim.position(bandit)):
					break
			_check(sim.can_move(Sim.position(bandit)), kind + " stands on open ground")
			return bandit
	_check(false, kind + " leads the raid")
	return {}

func other_raider() -> Dictionary:
	for id in members(sim):
		if not Bosses.is_boss(sim.data.bandits[id].variant):
			return sim.data.bandits[id]
	return {}

func step() -> void:
	sim.clock += RaidRules.SIM_STEP
	sim.raid.advance(RaidRules.SIM_STEP)

func settle(boss: Dictionary) -> void:
	for _i in 40:
		step()
		if not boss.has("cast") and not boss.has("leap"):
			return
	_check(false, "the move ends")
