extends RefCounted
## The two ends of a world. The village falls with its main council yard, and wins when it stands through the great assault.
## Either way the world stops for everybody. After a victory any player may let it go on without an end.
## The records lie in the saved world, so an end stays an end after loading.

const Chronicle = preload("res://scripts/chronicle.gd")
const KEY := "game_over"
const VICTORY := "victory"

static func record(sim: RefCounted) -> Dictionary:
	return sim.data.get(KEY, {})

static func is_over(sim: RefCounted) -> bool:
	return not record(sim).is_empty()

## The victory that the players still look at. Empty before it and after they have chosen to play on.
static func victory(sim: RefCounted) -> Dictionary:
	var won: Dictionary = sim.data.get(VICTORY, {})
	return {} if won.get("endless", false) else won

static func stands_still(sim: RefCounted) -> bool:
	return is_over(sim) or not victory(sim).is_empty()

static func declare(sim: RefCounted, owner: String) -> void:
	if is_over(sim):
		return
	var raid: Dictionary = sim.data.get("first_raid", {})
	var under_raid := raid_runs(sim, owner)
	var fight: Dictionary = raid.get("td_stats", {}) if under_raid else {}
	sim.data[KEY] = _summary(sim, owner, int(raid.get("wave", 0)) if under_raid else 0, int(fight.get("kills", 0)))
	if sim.data.has(VICTORY):
		sim.data[KEY].won = true

static func declare_victory(sim: RefCounted, raid: Dictionary) -> void:
	if is_over(sim) or sim.data.has(VICTORY):
		return
	sim.data[VICTORY] = _summary(sim, raid.owner, int(raid.wave), 0)
	# The end of this step writes the won world down.
	sim.last_save = -INF

static func play_on(sim: RefCounted) -> String:
	if is_over(sim) or victory(sim).is_empty():
		return ""
	sim.data[VICTORY].endless = true
	sim.last_save = -INF
	return "played_on"

static func raid_runs(sim: RefCounted, owner: String) -> bool:
	var raid: Dictionary = sim.data.get("first_raid", {})
	return raid.get("state") == "active" and raid.get("owner") == owner

static func _summary(sim: RefCounted, owner: String, wave: int, unsettled_kills: int) -> Dictionary:
	return {
		"day": Chronicle.today(sim), "wave": wave,
		"repelled": int(sim.data.raids_repelled.get(owner, 0)),
		"kills": int(sim.data.get("td_records", {}).get(owner, {}).get("kills", 0)) + unsettled_kills,
		"results": Chronicle.results(sim),
	}
