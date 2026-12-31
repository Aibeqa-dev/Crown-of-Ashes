extends RefCounted
## What the river does to people: the ice under them, falling through it, and finding the way out.

const Raids = preload("res://scripts/raid_system.gd")
const Services = preload("res://scripts/settlement_services.gd")
const RiverIce = preload("res://scripts/river_ice.gd")

var _simulation: WeakRef

func _init(simulation: RefCounted) -> void:
	_simulation = weakref(simulation)

## Everyone who is in or on the water now, before a bridge comes down over it.
func people_in_river() -> Dictionary:
	var sim: RefCounted = _simulation.get_ref()
	var low := {"players": [], "bandits": []}
	if sim.sessions.is_empty():
		# The world is being opened, and its people already stand where they belong.
		return low
	for id: String in sim.sessions.values():
		var player: Dictionary = sim.data.players[id]
		var cell := Vector2i(sim.position(player).round())
		if sim.world.is_water(cell) and (player.get("below_deck", false) or not sim.world.is_bridged(cell)):
			low.players.append(player)
	for bandit: Dictionary in sim.data.bandits.values():
		var cell := Vector2i(sim.position(bandit).round())
		if sim.world.is_water(cell) and not sim.world.is_bridged(cell) and not bandit.has("leap"):
			low.bandits.append(bandit)
	return low

## A new deck lifts nobody up. Heroes stay below it, and raiders are pushed aside.
func keep_below(low: Dictionary) -> void:
	var sim: RefCounted = _simulation.get_ref()
	for player: Dictionary in low.players:
		if sim.world.is_bridged(Vector2i(sim.position(player).round())):
			player.below_deck = true
	for bandit: Dictionary in low.bandits:
		var cell := Vector2i(sim.position(bandit).round())
		if not sim.world.is_bridged(cell):
			continue
		var aside := cell
		for x in range(-3, 4):
			for y in range(-3, 4):
				var next := cell + Vector2i(x, y)
				if (sim.ice.is_wet(next) or sim.can_cross(Vector2(next))) and not sim.world.is_bridged(next) and not sim.navigation_blockers().has(next) \
						and (aside == cell or next.distance_squared_to(cell) < aside.distance_squared_to(cell)):
					aside = next
		bandit.x = float(aside.x)
		bandit.y = float(aside.y)

func _advance_ice(delta: float) -> void:
	var sim: RefCounted = _simulation.get_ref()
	if not sim.ice.firm:
		return
	var people: Array[Vector3] = []
	for id: String in sim.intents:
		var place: Vector2 = sim.position(sim.data.players[id])
		people.append(Vector3(place.x, place.y, 1.0))
	for bandit: Dictionary in sim.data.bandits.values():
		if float(bandit.health) > 0.0:
			people.append(Vector3(float(bandit.x), float(bandit.y),
				RiverIce.LEADER_WEIGHT if Raids.Bosses.is_boss(bandit.get("variant", "")) else 1.0))
	var events: Dictionary = sim.ice.advance(people, sim.clock, delta)
	if events.has("creak"):
		sim.emit_world_sound("ice-crack", events.creak)
	if not events.has("broken"):
		return
	break_ice(events.broken)

## Whoever stands on these cells falls into the water.
func break_ice(broken: Array[Vector2i]) -> void:
	var sim: RefCounted = _simulation.get_ref()
	if broken.is_empty():
		return
	sim.emit_world_sound("ice-break", Vector2(broken[0]))
	for id: String in sim.intents.keys():
		if Vector2i(sim.position(sim.data.players[id]).round()) in broken:
			_plunge(id)

## The ice gave way under a hero.
func _plunge(id: String) -> void:
	var sim: RefCounted = _simulation.get_ref()
	var player: Dictionary = sim.data.players[id]
	var intent: Dictionary = sim.intents[id]
	for busy: String in ["dash", "work_on", "bow_draw"]:
		intent.erase(busy)
	intent.plunged_until = sim.clock + RiverIce.PLUNGE_SECONDS
	player.stamina = maxf(0.0, float(player.stamina) - RiverIce.PLUNGE_STAMINA)
	player.warmth = maxf(0.0, float(player.get("warmth", Services.DEFAULT_WARMTH)) - RiverIce.PLUNGE_WARMTH)
	sim._apply_player_damage(id, player, RiverIce.PLUNGE_DAMAGE)

## Raiders do not swim well. In the water they cannot fight, lose health and look for the nearest edge.
## A puddle does them no harm, they only have to climb out of it.
func _advance_sunk(delta: float) -> void:
	var sim: RefCounted = _simulation.get_ref()
	for id: String in sim.sunk.keys():
		if not sim.data.bandits.has(id):
			sim.sunk.erase(id)
	for id: String in sim.data.bandits.keys():
		var bandit: Dictionary = sim.data.bandits[id]
		if bandit.has("leap") or float(bandit.health) <= 0.0:
			continue
		if not sim.in_water(sim.position(bandit)):
			if sim.sunk.erase(id):
				bandit.state = "waiting"
				if not sim.ice.firm:
					sim.raid.leave_stranded(sim, [id])
			continue
		var deep: bool = sim.afloat(sim.position(bandit))
		var damage := RiverIce.DROWNING * delta
		if not sim.sunk.has(id):
			sim.sunk[id] = {"since": sim.clock, "path": sim.raid.crossing(sim, id)}
			damage = RiverIce.PLUNGE_DAMAGE
			bandit.erase("cast")
			bandit.state = "sunk"
			bandit.swing_until = 0.0
			sim.raid.forget_actor_route(id)
		_paddle(bandit, sim.sunk[id], delta)
		if not deep:
			continue
		var system: RefCounted = sim.rescue if bandit.has("camp_id") else sim.raid
		system.hit(id, damage, sim.position(bandit), true)

func _paddle(bandit: Dictionary, state: Dictionary, delta: float) -> void:
	var sim: RefCounted = _simulation.get_ref()
	if sim.clock - float(state.since) < RiverIce.FLOUNDER_SECONDS:
		return
	var path: Array = state.get("path", [])
	if path.is_empty() or not (sim.ice.is_wet(path[0]) or sim.can_cross(Vector2(path[0]))):
		if sim.clock < float(state.get("search_at", 0.0)):
			return
		state.search_at = sim.clock + 1.0
		var dry := func(cell: Vector2i) -> bool:
			return not sim.navigation_blockers().has(cell) and sim.can_cross(Vector2(cell))
		var shore := func(cell: Vector2i) -> bool: return dry.call(cell) and not sim.world.is_bridged(cell)
		var here := Vector2i(sim.position(bandit).round())
		path = sim.ice.way_out(here, func(cell: Vector2i) -> bool: return shore.call(cell) and not sim.is_obstacle(cell))
		if path.is_empty():
			path = sim.ice.way_out(here, shore)
		if path.is_empty():
			# Walls close the banks all around, so the deck is the only way out.
			path = sim.ice.way_out(here, dry)
		state.path = path
		if path.is_empty():
			return
	var before: Vector2 = sim.position(bandit)
	var place := before.move_toward(Vector2(path[0]), RiverIce.PADDLE_SPEED * delta)
	Raids.face(bandit, place - before)
	bandit.x = place.x
	bandit.y = place.y
	if place.is_equal_approx(Vector2(path[0])):
		path.pop_front()
