extends RefCounted

const Repairs = preload("res://scripts/repair_cost.gd")
const Demolition = preload("res://scripts/demolition.gd")
const MAX_VISIBLE_DEVICES := 24

static func begin(sim: RefCounted, raid: Dictionary, partial := false) -> void:
	raid.td_stats = {"partial": partial, "at": sim.clock, "kills": 0, "bosses": 0, "engines": 0, "xp": 0,
		"damage": {}, "devices": {}, "damaged": {}, "destroyed": {}, "downed": {}, "lost": {}, "loot": {}, "repair": {}}

static func damage(raid: Dictionary, amount: float, source: String, device: String, killed: bool,
		boss: bool, engine: bool, loot: Dictionary) -> void:
	var stats: Dictionary = raid.get("td_stats", {})
	if stats.is_empty():
		return
	if not source.is_empty():
		stats.damage[source] = float(stats.damage.get(source, 0.0)) + amount
	if not device.is_empty():
		var record := _device(stats, device, source)
		record.damage = float(record.damage) + amount
		record.kills = int(record.kills) + int(killed)
	if killed:
		stats.kills = int(stats.kills) + int(not engine)
		stats.engines = int(stats.engines) + int(engine)
		stats.bosses = int(stats.bosses) + int(boss)
		_add(stats.loot, loot)

static func fired(raid: Dictionary, device: String, kind: String, source: String) -> void:
	var stats: Dictionary = raid.get("td_stats", {})
	if not stats.is_empty() and not device.is_empty():
		var record := _device(stats, device, source)
		record.uses = int(record.uses) + 1
		record.kind = kind

static func _device(stats: Dictionary, id: String, source: String) -> Dictionary:
	return stats.devices.get_or_add(id, {"source": source, "kind": "", "damage": 0.0, "kills": 0, "uses": 0})

static func xp(raid: Dictionary, quantity: int) -> void:
	if raid.has("td_stats"):
		raid.td_stats.xp = int(raid.td_stats.xp) + quantity

static func building_hit(raid: Dictionary, id: String, building: Dictionary, gone: bool) -> void:
	if raid.state != "active" or raid.owner != building.get("owner") or not raid.has("td_stats"):
		return
	var stats: Dictionary = raid.td_stats
	stats.damaged[id] = true
	if gone and not stats.destroyed.has(id):
		stats.destroyed[id] = str(building.type)
		_add(stats.repair, Demolition.worth(building))

static func defender(raid: Dictionary, id: String, actor: Dictionary, gone: bool) -> void:
	if raid.state != "active" or not raid.has("td_stats") or actor.get("owner") != raid.owner:
		return
	var stats: Dictionary = raid.td_stats
	if gone:
		stats.lost[id] = true
	else:
		stats.downed[id] = true

static func finish(sim: RefCounted, raid: Dictionary, repelled: bool) -> void:
	var stats: Dictionary = raid.get("td_stats", {})
	if stats.is_empty():
		return
	var repair: Dictionary = stats.repair.duplicate()
	for id: String in stats.damaged:
		var building: Dictionary = sim.data.buildings.get(id, {})
		if not building.is_empty():
			_add(repair, Repairs.full_price(building))
	var devices: Array[Dictionary] = []
	for id: String in stats.devices:
		var entry: Dictionary = stats.devices[id].duplicate()
		var building: Dictionary = sim.data.buildings.get(id, {})
		if str(entry.kind).is_empty():
			entry.kind = str(building.get("type", stats.destroyed.get(id, "")))
		if not building.is_empty():
			entry.x = int(building.x)
			entry.y = int(building.y)
		entry.id = id
		devices.append(entry)
	devices.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.damage > b.damage if a.damage != b.damage else str(a.id) < str(b.id))
	var world := str(sim.data.get("world_id", ""))
	if world.is_empty():
		world = str(sim.data.seed)
	var owner := str(raid.owner)
	var totals: Dictionary = sim.data.get_or_add("td_records", {}).get_or_add(owner,
		{"wave": 0, "days": 0, "kills": 0, "bosses": 0, "best_kills": 0, "best_bosses": 0})
	if repelled:
		totals.wave = maxi(int(totals.wave), int(raid.wave))
	totals.days = maxi(int(totals.days), int(floor(sim.Calendar.minutes(sim.calendar_time()) / float(sim.Calendar.MINUTES_PER_DAY))) + 1)
	totals.kills = int(totals.kills) + int(stats.kills)
	totals.bosses = int(totals.bosses) + int(stats.bosses)
	totals.best_bosses = maxi(int(totals.get("best_bosses", 0)), int(stats.bosses))
	if repelled:
		totals.best_kills = maxi(int(totals.best_kills), int(stats.kills))
	sim.data.get_or_add("td_reports", {})[owner] = {
		"world": world, "id": str(raid.id), "serial": int(raid.serial), "wave": int(raid.wave),
		"victory": repelled, "partial": stats.partial, "duration": maxf(0.0, sim.clock - float(stats.at)),
		"force": int(raid.size), "kills": int(stats.kills), "bosses": int(stats.bosses), "engines": int(stats.engines),
		"downed": stats.downed.size(), "lost": stats.lost.size(), "destroyed": stats.destroyed.size(),
		"damaged": maxi(0, stats.damaged.size() - stats.destroyed.size()), "experience": int(stats.xp),
		"damage": stats.damage.duplicate(), "loot": stats.loot.duplicate(), "repair": repair,
		"devices": devices.slice(0, MAX_VISIBLE_DEVICES), "device_count": devices.size(), "records": totals.duplicate(),
	}
	raid.erase("td_stats")

static func _add(total: Dictionary, items: Dictionary) -> void:
	for item: String in items:
		total[item] = int(total.get(item, 0)) + int(items[item])
