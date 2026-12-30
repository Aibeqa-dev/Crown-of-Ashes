extends RefCounted

const Placement = preload("res://scripts/building_placement.gd")
const Fortifications = preload("res://scripts/fortifications.gd")

const INSTALL := {"iron_ingot": 4, "metal_parts": 1, "plank": 2}
const REFILL := {"animal_fat": 2, "firewood": 1}
const RELOAD := 18.0
const REACH := 2.4
const DAMAGE := 47.0

static func can_install(gate: Dictionary) -> bool:
	return Placement.is_gate(gate) and Fortifications.level(gate) >= 4 and not gate.get("oil_cauldron", false)

static func use(sim: RefCounted, owner: String, player: Dictionary, gate: Dictionary, action: String) -> String:
	if not Placement.is_gate(gate):
		return "denied"
	if action == "install_oil":
		if not can_install(gate):
			return "denied"
		var payment: Dictionary = sim.prepare_payment(owner, player, INSTALL)
		if payment.is_empty():
			return "cost"
		sim.commit_payment(player, payment)
		gate.oil_cauldron = true
		sim.emit_world_sound("construction-complete", sim.position(gate))
		return "oil_installed"
	if not gate.get("oil_cauldron", false):
		return "denied"
	if action == "oil_guard":
		gate.oil_guard = not gate.get("oil_guard", false)
		return "oil_guard_set" if gate.oil_guard else "oil_guard_removed"
	return pour(sim, owner, player, gate)

static func pour(sim: RefCounted, owner: String, player: Dictionary, gate: Dictionary) -> String:
	var raid: Dictionary = sim.data.first_raid
	if raid.state != "active" or not gate.get("oil_cauldron", false):
		return "denied"
	if sim.clock < float(gate.get("oil_ready_at", 0.0)):
		return "oil_reloading"
	var middle: Vector2 = sim.position(gate)
	var out := Vector2(Placement.gate_across(gate.gate_axis))
	var home: Dictionary = sim.data.settlements.get(owner, {})
	if not home.is_empty() and (sim.position(home) - middle).dot(out) > 0:
		out = -out
	var target := middle + out * 1.45
	var foes: Array[String] = []
	for id: String in sim.raid.living_ids(sim, raid.id):
		var at: Vector2 = sim.position(sim.data.bandits[id])
		if (at - middle).dot(out) > 0.0 and at.distance_squared_to(target) <= REACH * REACH:
			foes.append(id)
	if foes.is_empty():
		return "oil_no_targets"
	var payment: Dictionary = sim.prepare_payment(owner, player, REFILL)
	if payment.is_empty():
		return "cost"
	sim.commit_payment(player, payment)
	gate.oil_ready_at = sim.clock + RELOAD / sim.RaidRewards.factor(sim.data, owner, "reload_speed")
	sim.emit_world_sound("fire-burst", target)
	var device: String = sim.footprint.get(Vector2i(middle.round()), "")
	sim.RaidStats.fired(raid, device, "oil_cauldron", "trap")
	for id in foes:
		var bandit: Dictionary = sim.data.bandits.get(id, {})
		if not bandit.is_empty():
			sim.raid.hit(id, DAMAGE * sim.RaidRewards.factor(sim.data, owner, "trap_power"), sim.position(bandit), true, "", "trap", device)
	return "oil_poured"

static func automatic(sim: RefCounted, gate: Dictionary) -> void:
	if sim.clock < float(gate.get("oil_ready_at", 0.0)) or sim.data.first_raid.state != "active":
		return
	var origin: Vector2 = sim.position(gate)
	for npc: Dictionary in sim.data.npcs.values():
		if npc.get("owner") == gate.owner and sim.raid.is_guard(npc) and not npc.has("raid_recover_at") \
				and float(npc.get("health", 0.0)) > 0.0 and sim.position(npc).distance_squared_to(origin) <= 16.0:
			pour(sim, gate.owner, {"bag": []}, gate)
			return
