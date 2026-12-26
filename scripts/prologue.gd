extends RefCounted
## The first minute of a new hero: they lie asleep on the ground in their underwear, get up and find shorts nearby.
## The player's own game asks for it, so heroes of a bare network session start on their feet as before.
## A hero who left the game asleep still sleeps on return, and the shorts wait until somebody picks them up.

const Drifts = preload("res://scripts/snow_drifts.gd")

const GARMENT := "shorts"
const DROP_ID := "starter_shorts"
# Time to look around before anybody can hurt the hero.
const GRACE_SECONDS := 8.0
# The shorts lie a few steps away, or closer when the place is crowded.
const DISTANCES := [3.4, 2.8, 2.2, 1.5]
const DIRECTIONS := 16
# A tree this many steps toward the usual camera covers the place.
const TO_CAMERA := Vector2(0.593, 0.805)
const HIDDEN_BY := 5

# Hero id: the time when they stand.
var _waking: Dictionary[String, float] = {}

## The stage of the pose, or an empty string for a hero on their feet.
func stage(sim: RefCounted, id: String) -> String:
	if _waking.has(id):
		return Drifts.WAKE
	return Drifts.SLEEP if sim.data.players.get(id, {}).has("asleep") else ""

func holds(sim: RefCounted, id: String) -> bool:
	return not stage(sim, id).is_empty()

## Only a hero who has just been created can start with it.
func begin(sim: RefCounted, id: String) -> bool:
	var intent: Dictionary = sim.intents[id]
	var player: Dictionary = sim.data.players[id]
	if not intent.get("fresh", false) or sim.fallen.has(id):
		return false
	intent.erase("fresh")
	player.bare = true
	player.asleep = true
	var place := _place_for_shorts(sim, player)
	player.shorts = {"x": place.x, "y": place.y}
	shelter(sim, id)
	return true

## Nobody hurts a sleeping hero.
func shelter(sim: RefCounted, id: String) -> void:
	if sim.data.players[id].has("asleep"):
		sim.intents[id].grace_until = INF

func wake(sim: RefCounted, id: String) -> bool:
	if stage(sim, id) != Drifts.SLEEP:
		return false
	sim.data.players[id].erase("asleep")
	_waking[id] = sim.clock + Drifts.WAKE_SECONDS
	sim.intents[id].grace_until = _waking[id] + GRACE_SECONDS
	return true

func advance(clock: float) -> void:
	for id: String in _waking.keys():
		if clock >= _waking[id]:
			_waking.erase(id)

func forget(id: String) -> void:
	_waking.erase(id)

## The shorts as a thing on the ground that only their hero sees.
static func drop(player: Dictionary) -> Dictionary:
	var place: Dictionary = player.get("shorts", {})
	return {} if place.is_empty() else {"x": place.x, "y": place.y, "item": GARMENT, "qty": 1}

# A free place that the hero can walk to in a straight line, away from the first branches and stones, and not behind a tree.
func _place_for_shorts(sim: RefCounted, player: Dictionary) -> Vector2:
	var from: Vector2 = sim.position(player)
	var best := from
	var most := -INF
	for distance: float in DISTANCES:
		for step in DIRECTIONS:
			var place := from + Vector2.from_angle(TAU * step / DIRECTIONS) * distance
			if not _way_is_clear(sim, from, place):
				continue
			var room := 3.0
			for item: String in sim.STARTER_OFFSETS:
				room = minf(room, place.distance_to(Vector2(player.spawn_x, player.spawn_y) + sim.STARTER_OFFSETS[item]))
			for step_aside in range(1, HIDDEN_BY + 1):
				if sim.world.resource_at(Vector2i((place + TO_CAMERA * step_aside).round())) == "wood":
					room -= 1.5
			room += distance * 0.2
			if room > most + 0.01:
				most = room
				best = place
	return best

static func _way_is_clear(sim: RefCounted, from: Vector2, to: Vector2) -> bool:
	var steps := ceili(from.distance_to(to) / 0.4)
	for step in range(1, steps + 1):
		var point := from.lerp(to, float(step) / steps)
		var cell := Vector2i(point.round())
		if not sim.can_move(point) or sim.is_obstacle(cell) or sim._obstacle_radius(cell) > 0.0:
			return false
	return true
