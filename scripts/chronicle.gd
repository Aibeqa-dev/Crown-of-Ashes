extends RefCounted
## Who did what for the village since the world began: raiders slain, buildings and walls raised, people saved, and whom it lost.
## The world keeps it under "chronicle". The last screen of a game shows it.

const Placement = preload("res://scripts/building_placement.gd")
const KEY := "chronicle"
const DEEDS := ["kills", "built", "walls", "saved", "fell"]
## The deeds of residents, traps and ballistas.
const VILLAGE := "village"
const MOST_NAMES := 60
const MOST_HEROES := 20

## Worlds from before the chronicle know only the graves, so the count of deeds begins on the day it is opened.
static func open(sim: RefCounted) -> void:
	if sim.data.get(KEY) is Dictionary:
		return
	var lost: Array = sim.data.get("graves", []).map(func(grave: Dictionary) -> String: return str(grave.name))
	sim.data[KEY] = {"since": today(sim), "deeds": {}, "lost": lost, "lost_count": lost.size()}

static func today(sim: RefCounted) -> int:
	return floori(sim.Calendar.minutes(sim.calendar_time()) / float(sim.Calendar.MINUTES_PER_DAY)) + 1

## An empty `hero` means that the village did it.
static func add(sim: RefCounted, hero: String, deed: String) -> void:
	var deeds: Dictionary = sim.data[KEY].deeds.get_or_add(VILLAGE if hero.is_empty() else hero, {})
	deeds[deed] = int(deeds.get(deed, 0)) + 1

## Every hero who works on the building at its last stroke has raised it.
static func raised(sim: RefCounted, building: Dictionary) -> void:
	var deed := "walls" if Placement.is_open_sided(building.type) else "built"
	var line: String = building.get("fence_line", "")
	var alone := true
	for hero: String in sim.intents:
		var work: Dictionary = sim.intents[hero]
		var target: Dictionary = sim.data.buildings.get(work.get("work_on", ""), {})
		if is_same(target, building) or (not line.is_empty() and work.get("work_line", "") == line):
			add(sim, hero, deed)
			alone = false
	if alone:
		add(sim, "", deed)

static func lose(sim: RefCounted, name: String) -> void:
	var record: Dictionary = sim.data[KEY]
	record.lost_count = int(record.lost_count) + 1
	record.lost.append(name)
	if record.lost.size() > MOST_NAMES:
		record.lost.pop_front()

static func results(sim: RefCounted) -> Dictionary:
	var record: Dictionary = sim.data[KEY]
	var heroes: Array[Dictionary] = []
	for id: String in sim.data.players:
		if record.deeds.has(id) or id in sim.sessions.values():
			var row := _row(record.deeds.get(id, {}))
			row.merge({"id": id, "name": sim.data.players[id].name})
			heroes.append(row)
	heroes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		for deed: String in ["kills", "saved", "built", "walls"]:
			if a[deed] != b[deed]:
				return a[deed] > b[deed]
		return str(a.name) < str(b.name))
	return {"since": int(record.since), "heroes": heroes.slice(0, MOST_HEROES), "village": _row(record.deeds.get(VILLAGE, {})),
		"lost": record.lost.duplicate(), "lost_count": int(record.lost_count)}

static func _row(deeds: Dictionary) -> Dictionary:
	var row := {}
	for deed: String in DEEDS:
		row[deed] = int(deeds.get(deed, 0))
	return row
