extends "res://tests/two_sessions.gd"
## Two players in one siege over ENet: the guest sees the ram, the catapult and its stone, and breaks an engine.
## godot --headless --path . -s tests/siege_network_smoke.gd -- --port=24697

const Sim = preload("res://scripts/simulation.gd")
const Worlds = preload("res://tests/boss_worlds.gd")

var guest_stones := {}
var host_stones := {}

func _run() -> void:
	if not await _start("Осада", "siege-net", 24697, func(who: String, frame: Dictionary) -> void:
		_remember(frame, host_stones if who == "host" else guest_stones)):
		_finish()
		return
	var sim: RefCounted = host.simulation
	Worlds.settle(sim, host_id, 3, "oakwood")
	for id: String in sim.data.npcs.keys():
		sim.data.npcs.erase(id)
	sim.calendar_offset += float(sim.data.first_raid.due_at) - sim.calendar_time() + 0.1
	await _wait_for(func() -> bool: return _kinds(guest_frame) == ["catapult", "ram"] and _kinds(host_frame) == ["catapult", "ram"], "Both hear of the ram and the catapult")
	# Only the crews stay, and nobody harms the players while they watch.
	for id: String in sim.data.bandits.keys():
		if sim.data.bandits[id].get("raid_id", "") != "" and not sim.data.bandits[id].has("crew") and sim.data.bandits[id].variant not in ["ram", "catapult"]:
			sim.data.bandits.erase(id)
	var catapult := _engine(sim, "catapult")
	var ram := _engine(sim, "ram")
	await _wait_for(func() -> bool:
		_guard(sim)
		return not guest_stones.is_empty() and not host_stones.is_empty(), "Both see a stone in the air", 1200)
	for id: String in guest_stones:
		if host_stones.has(id):
			_check(guest_stones[id] == host_stones[id], "The stone falls on the same place for both")
	# The guest walks up to the catapult and cuts it.
	var bandit: Dictionary = sim.data.bandits[catapult]
	var guest_player: Dictionary = sim.data.players[guest_id]
	bandit.health = 30.0
	guest_player.x = float(bandit.x) + 0.8
	guest_player.y = float(bandit.y)
	await _wait_for(func() -> bool: return guest_frame.get("bandits", {}).get(catapult, {}).get("variant", "") == "catapult", "The guest sees the catapult close by")
	_check(is_equal_approx(float(guest_frame.bandits[catapult].max_health), float(bandit.max_health)), "The guest knows its strength")
	sim.raid.hit(catapult, 1000.0, Sim.position(guest_player), false)
	await _wait_for(func() -> bool: return _kinds(guest_frame) == ["ram"] and _kinds(host_frame) == ["ram"], "Both see the catapult broken")
	for id: String in sim.data.bandits.keys():
		if id != ram and sim.data.bandits[id].get("raid_id", "") != "":
			sim.data.bandits.erase(id)
	await _wait_for(func() -> bool:
		return guest_frame.get("raid", {}).get("engines", []).is_empty() and not sim.data.bandits.has(ram), "The ram without people falls apart for both")
	await _wait_for(func() -> bool: return guest_frame.get("raid", {}).get("repelled", false), "The guest hears that the raid is repelled")
	for suffix: String in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	_finish()

func _guard(sim: RefCounted) -> void:
	for id: String in [host_id, guest_id]:
		sim.data.players[id].health = 100.0

func _remember(frame: Dictionary, stones: Dictionary) -> void:
	for stone: Dictionary in frame.get("raid", {}).get("stones", []):
		stones[stone.id] = stone.spots

func _kinds(frame: Dictionary) -> Array:
	var found: Array = frame.get("raid", {}).get("engines", []).map(func(engine: Dictionary) -> String: return engine.variant)
	found.sort()
	return found

func _engine(sim: RefCounted, kind: String) -> String:
	for id: String in sim.data.bandits:
		if sim.data.bandits[id].variant == kind:
			return id
	return ""
