extends RefCounted
## A bandage, a remedy or food used straight from the hotbar. It takes time: the hero walks slowly meanwhile,
## and the thing is spent only at the end. A blow with the weapon, a block or another slot stops it.

const Station = preload("res://scripts/station_work.gd")

const HEALING_SECONDS := {"bandage": 2.0, "remedy": 1.6}
const FOOD_SECONDS := 1.6

static func is_usable(item: String) -> bool:
	return HEALING_SECONDS.has(item) or Station.FOOD_RECOVERY.has(item)

static func seconds(item: String) -> float:
	return float(HEALING_SECONDS.get(item, FOOD_SECONDS))

static func start(sim: RefCounted, id: String, slot: int) -> String:
	var player: Dictionary = sim.data.players[id]
	var intent: Dictionary = sim.intents[id]
	var item := str(player.bag[slot].get("item", ""))
	if not is_usable(item):
		return "denied"
	if intent.has("using") and int(intent.using.slot) == slot:
		return ""
	player.equipped = slot
	for busy: String in ["using", "bow_draw", "work_on", "work_line"]:
		intent.erase(busy)
	if sim.is_swimming(player):
		return "in_water"
	if sim.is_prone(id):
		return "in_snow"
	if not Station.helps(player, item):
		return "healthy"
	sim.fallen.let_go(id)
	sim.teamwork.put_down(sim, id)
	sim.trenches.stop(id)
	sim.river.stop(id)
	intent.using = {"item": item, "slot": slot, "until": sim.clock + seconds(item)}
	return "using_" + (item if HEALING_SECONDS.has(item) else "food")

static func item_of(intent: Dictionary) -> String:
	return str(intent.get("using", {}).get("item", ""))

static func advance(sim: RefCounted) -> void:
	for id: String in sim.intents:
		var intent: Dictionary = sim.intents[id]
		if not intent.has("using"):
			continue
		var task: Dictionary = intent.using
		var player: Dictionary = sim.data.players[id]
		if _is_stopped(sim, id, player, intent, task):
			intent.erase("using")
			intent.used = {"at": sim.clock, "code": "use_stopped"}
		elif sim.clock >= float(task.until):
			intent.erase("using")
			intent.used = {"at": sim.clock, "code": Station.use_item(player, task.item)}

static func _is_stopped(sim: RefCounted, id: String, player: Dictionary, intent: Dictionary, task: Dictionary) -> bool:
	return sim.fallen.has(id) or sim.is_prone(id) or sim.is_swimming(player) or player.has("fort_climb") or sim.active_block(id) \
		or sim.clock < float(intent.get("swing_until", 0.0)) or int(player.equipped) != int(task.slot) \
		or str(player.bag[int(task.slot)].get("item", "")) != str(task.item)
