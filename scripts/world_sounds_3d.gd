extends Node3D
## Sounds that belong to a place in the world: steps, blows, animals, fires, water and voices.
## It only watches the snapshots and the visible actors, so the server knows nothing about it.

## Tells what sounds and where. Nothing is played without a sound card, but the signal still comes.
signal heard(cue: String, place: Vector2)

const Library = preload("res://scripts/sound_library.gd")
const Voices = preload("res://scripts/world_voices.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Items = preload("res://scripts/inventory_system.gd")

enum { STEP, NATURE, WORK, FIGHT, VOICE }

const ACTORS := ["players", "npcs", "bandits", "animals"]
const PLAYERS := 30
## The ear hangs above the watched place and a little toward the camera, so sounds nearby do not jump from side to side.
const EAR := Vector3(0.0, 3.0, 3.0)
const FULL_REACH := 5.0
const REACH := 32.0
const STEP_REACH := 12.0
const CUE_DB := -5.0
## In a crowd every further sound gets quieter, and one cue sounds in a few places at once at most.
const CROWD := 2
const CROWD_DB := -0.9
const SAME_CUE := 4
## Steps of a crowd come no closer together than this.
const STEP_GAP := 0.055
const LOOPS := {"fire": 3, "wildfire": 2, "stream": 1, "cart": 2}
const LOOP_DB := {"fire": -3.0, "wildfire": 1.0, "stream": -2.0, "cart": 2.0}
const LOOP_REACH := {"fire": 13.0, "wildfire": 24.0, "stream": 10.0, "cart": 18.0}
const LOOP_FADE := 40.0
const SEARCH_SECONDS := 0.4
const HEAVY_WEAPONS := ["axe", "pickaxe", "iron_pickaxe", "hammer", "war_axe", "maul", "cleaver", "seer_staff", "shovel", "iron_shovel", "club"]
const FIRE_KINDS := ["campfire", "bonfire"]
## Seconds between the calls of a grazing animal.
const CALLS := {"pig": Vector2(6.0, 19.0), "chicken": Vector2(4.0, 13.0)}
const HURT_CALLS := {"pig": "pig-squeal", "chicken": "chicken-alarm", "wolf": "wolf-yelp", "bear": "bear-growl"}
const STEP_DB := {"players": -5.0, "npcs": -9.0, "bandits": -8.0, "animals": -14.0}

var voices := Voices.new()

var _world: RefCounted
var _ground: Callable
var _motion: Node3D
var _entities: Dictionary
var _resources: Dictionary
var _fires: Dictionary
var _wear: Callable
var _ear: AudioListener3D
var _pool: Array[AudioStreamPlayer3D] = []
var _loops := {}
var _wanted := {}
var _waiting: Array[Dictionary] = []
var _frame: Dictionary = {}
var _own_id := ""
var _focus := Vector2.ZERO
var _step_wait := 0.0
var _search_wait := 0.0
var _far_wait := 20.0
var _was_night := false
## Raiders and animals whose death has been heard.
var _dead := {}
## Raiders who die on their knees: how long after the snapshot the blade comes down.
var late: Dictionary[String, float] = {}
var _rng := RandomNumberGenerator.new()

func setup(world: RefCounted, ground: Callable, motion: Node3D, entities: Dictionary, resources: Dictionary,
		fires: Dictionary, wear: Callable) -> void:
	_world = world
	_ground = ground
	_motion = motion
	_entities = entities
	_resources = resources
	_fires = fires
	_wear = wear
	_rng.randomize()
	voices.setup(self, entities)
	if DisplayServer.get_name() == "headless":
		return
	_ear = AudioListener3D.new()
	add_child(_ear)
	_ear.make_current()
	for index in PLAYERS:
		_pool.append(_speaker())
	for kind: String in LOOPS:
		_loops[kind] = []
		for index in int(LOOPS[kind]):
			var player := _speaker()
			player.stream = Library.loop(kind)
			player.volume_db = -LOOP_FADE
			_loops[kind].append(player)

## Plays one take of a cue at a place on the map. Louder kinds push out steps when every player is taken.
func play_at(cue: String, place: Vector2, gain_db := 0.0, kind := WORK, delay := 0.0, pitch := 1.0) -> void:
	if delay > 0.0:
		_waiting.append({"cue": cue, "place": place, "gain": gain_db, "kind": kind, "left": delay, "pitch": pitch})
		return
	if place.distance_squared_to(_focus) > REACH * REACH:
		return
	heard.emit(cue, place)
	if _pool.is_empty():
		return
	var stream := Library.cue(cue)
	var player := _free_player(kind)
	if stream == null or player == null:
		return
	var busy := 0
	var same := 0
	for other in _pool:
		if other.playing and other != player:
			busy += int(int(other.get_meta(&"kind")) != STEP)
			same += int(other.stream == stream)
	if same >= SAME_CUE:
		return
	var crowd := CROWD_DB * maxi(0, busy - CROWD) * (0.3 if kind == VOICE else 1.0)
	player.set_meta(&"kind", kind)
	player.stream = stream
	player.volume_db = CUE_DB + gain_db + crowd
	player.pitch_scale = pitch
	player.position = _ground.call(place) + Vector3.UP * (0.1 if kind == STEP else 1.0)
	player.play()

## Compares two snapshots. The actors already show the new one.
func observe(previous: Dictionary, frame: Dictionary, own_id: String, language: String) -> void:
	var initial := previous.is_empty()
	_frame = frame
	_own_id = own_id
	if not initial:
		_observe_deaths(previous, frame)
		_observe_buildings(previous.get("buildings", {}), frame.get("buildings", {}))
	for entity: Dictionary in _entities.values():
		if entity.group in ACTORS:
			_observe_actor(entity, frame.get(entity.group, {}).get(entity.id, {}), initial)
	voices.observe(previous, frame, own_id, language)

## Follows the picture between the snapshots.
func advance(delta: float, focus: Vector2, yaw: float) -> void:
	_focus = focus
	if _ear != null:
		_ear.rotation.y = yaw
		_ear.position = _ground.call(focus) + EAR.rotated(Vector3.UP, yaw)
	for index in range(_waiting.size() - 1, -1, -1):
		var next := _waiting[index]
		next.left -= delta
		if next.left <= 0.0:
			_waiting.remove_at(index)
			play_at(next.cue, next.place, next.gain, next.kind, 0.0, next.pitch)
	_step_wait -= delta
	for entity: Dictionary in _entities.values():
		if entity.group in ACTORS:
			_follow_steps(entity, delta)
			if entity.group == "animals":
				_call_out(entity, delta)
	_call_from_afar(delta)
	_search_wait -= delta
	if _search_wait <= 0.0:
		_search_wait = SEARCH_SECONDS
		_search_loops()
	_blend_loops(delta)
	voices.advance(delta, focus)

## What the last snapshot says about an actor.
func record_of(entity: Dictionary) -> Dictionary:
	return _frame.get(entity.group, {}).get(entity.id, {})

## The surface under a foot: grass, dirt, stone, snow, mud, water or ice.
func surface_at(place: Vector2, depth := 0.0) -> String:
	var cell := Vector2i(place.round())
	var terrain: String = _world.terrain(cell)
	if terrain in ["water", "river"]:
		if _motion.ice.is_wet(cell) or _motion.ice.is_open_puddle(cell):
			return "water"
		return "dirt" if _world.is_bridged(cell) else "ice"
	if depth > 0.04 or _motion.climate.y > 0.3:
		return "snow"
	if terrain in ["hill", "mountain"]:
		return "stone"
	var bare := float(_wear.call(place)) > 0.35
	if terrain == "swamp" or (bare and _motion.climate.x > 0.5):
		return "mud"
	return "dirt" if bare else "grass"

func _observe_actor(entity: Dictionary, data: Dictionary, initial: bool) -> void:
	if data.is_empty():
		return
	var health := float(data.get("health", data.get("hp", 0.0)))
	var hits := int(data.get("combat_hits", 0))
	var before: Dictionary = entity.get("heard", {})
	var swing: bool = entity.swing
	var state := str(data.get("state", ""))
	var now := {"health": health, "hits": hits, "swing": swing, "state": state, "respawns": int(data.get("respawns", 0)),
		"dead": data.get("fallen", {}).has("dead")}
	entity.heard = now
	if initial or before.is_empty():
		return
	var place: Vector2 = entity.target
	var died: bool = now.dead and not before.dead
	var returned: bool = now.respawns > int(before.respawns)
	if entity.group == "players" and returned and before.dead:
		return
	if entity.group == "players" and (died or returned or (health <= 0.0 and float(before.health) > 0.0)):
		# Whoever only falls and waits for a friend cries out in pain, and dies later or not at all.
		voices.cry(entity, "hurt" if data.has("fallen") and not now.dead else "death")
		play_at("body-fall", place, 0.0, FIGHT, 0.5)
		return
	if entity.group == "npcs" and health <= 0.0 and float(before.health) > 0.0:
		voices.cry(entity, "hurt" if data.has("fallen") else "death")
		play_at("body-fall", place, 0.0, FIGHT, 0.5)
		return
	if swing and not before.swing:
		_swish(entity, data, place)
	if hits > int(before.hits) and entity.block:
		play_at("shield-block", place, 0.0, FIGHT)
	elif health < float(before.health) - 0.01:
		_wound(entity, place, float(before.health) - health)
	if entity.group == "animals" and state == "flee" and before.state != "flee" and entity.spec == "chicken":
		play_at("chicken-alarm", place, 0.0, NATURE)
	if entity.spec == "bear" and state in ["rise", "cast"] and before.state != state:
		play_at("bear-roar", place, 4.0, FIGHT)

func _swish(entity: Dictionary, data: Dictionary, place: Vector2) -> void:
	if entity.has("engine"):
		return
	if entity.group == "animals":
		if entity.spec == "wolf":
			play_at("wolf-growl", place, 1.0, FIGHT)
		elif entity.spec == "bear":
			play_at("bear-growl", place, 1.0, FIGHT)
		return
	var held := Items.base_item(str(data.get("held_item", data.get("tool", ""))))
	if held == "bow":
		# The server reports the shots of raiders itself.
		if entity.group != "bandits":
			play_at("arrow-shot", place, 0.0, FIGHT)
		return
	if held in HEAVY_WEAPONS or data.get("variant", "") == "brute":
		play_at("swing-heavy", place, -2.0 if entity.group == "bandits" else -4.0, FIGHT)
	else:
		play_at("swing", place, -2.0, FIGHT)

func _wound(entity: Dictionary, place: Vector2, damage: float) -> void:
	if entity.has("engine"):
		play_at("ram-hit", place, -8.0, FIGHT)
		return
	var blow: Dictionary = entity.get("blow", {})
	var delay := float(blow.get("delay", 0.0))
	if delay > 0.0:
		play_at("arrow-hit", place, 0.0, FIGHT, delay)
	elif _is_own(entity):
		# The client already plays the blow that the player takes.
		if damage >= 2.0:
			voices.cry(entity, "hurt")
		return
	elif not blow.is_empty() or damage >= 3.0:
		play_at("hit", place, -4.0, FIGHT)
		if entity.group != "animals" and _rng.randf() < 0.5 and _iron_nearby(entity, place):
			play_at("sword", place, -4.0, FIGHT)
	if entity.group == "animals":
		if HURT_CALLS.has(entity.spec):
			play_at(HURT_CALLS[entity.spec], place, 0.0, NATURE, delay)
	elif damage >= 2.0:
		voices.cry(entity, "hurt", delay)

func _is_own(entity: Dictionary) -> bool:
	return entity.group == "players" and entity.id == _own_id

# Iron rings when it meets somebody who is armed too.
func _iron_nearby(victim: Dictionary, place: Vector2) -> bool:
	if victim.group == "npcs" and str(victim.get("held_item", "")).is_empty():
		return false
	for entity: Dictionary in _entities.values():
		if entity != victim and entity.group in ["players", "npcs", "bandits"] and entity.swing \
				and str(entity.get("held_item", "")) in ["iron_sword", "dawn_blade", "iron_knife", "cleaver", "war_axe"] \
				and place.distance_squared_to(entity.target) < 6.0:
			return true
	return false

# Whoever leaves the snapshot has fallen only if new loot carries the name. The others have gone out of sight.
func _observe_deaths(previous: Dictionary, frame: Dictionary) -> void:
	var known: Dictionary = previous.get("drops", {})
	var drops: Dictionary = frame.get("drops", {})
	for id: String in drops:
		var source := str(drops[id].get("group", ""))
		if known.has(id) or source.is_empty():
			continue
		for group: String in ["bandits", "animals"]:
			if frame.get(group, {}).has(source) or not previous.get(group, {}).has(source):
				continue
			var data: Dictionary = previous[group][source]
			var place := Vector2(float(data.x), float(data.y))
			if _silenced(group + ":" + source):
				continue
			if group == "animals":
				var spec := str(data.get("species", "pig"))
				if HURT_CALLS.has(spec):
					play_at(HURT_CALLS[spec], place, 1.0, NATURE)
				play_at("body-fall", place, -5.0, FIGHT, 0.45)
			else:
				var wait: float = late.get(source, 0.0)
				late.erase(source)
				voices.last_words(source, str(data.get("variant", "")), place, wait)
				play_at("body-fall", place, 0.0, FIGHT, wait + 0.55)

# A defeated raider may leave several things behind.
func _silenced(key: String) -> bool:
	if _dead.has(key):
		return true
	_dead[key] = true
	if _dead.size() > 200:
		_dead.clear()
	return false

func _observe_buildings(before: Dictionary, now: Dictionary) -> void:
	for id: String in before:
		var old: Dictionary = before[id]
		var place := Vector2(float(old.x), float(old.y))
		if not now.has(id):
			# A building in full view that is gone was torn down. Others have only been left behind.
			if float(old.get("progress", 0.0)) >= 100.0 and place.distance_to(_focus) < 14.0:
				play_at("stone-break" if str(old.get("type", "")).begins_with("stone") else "gate-break", place, 0.0, FIGHT)
		elif Placement.gate_open(now[id]) != Placement.gate_open(old):
			play_at("gate-open" if Placement.gate_open(now[id]) else "gate-close", place)

func _follow_steps(entity: Dictionary, delta: float) -> void:
	var node: Node3D = entity.node
	var place := Vector2(node.position.x, node.position.z)
	var moved: Vector2 = place - entity.get("heard_at", place)
	entity.heard_at = place
	if entity.has("engine") or delta <= 0.0:
		return
	var speed := moved.length() / delta
	var swims: bool = entity.get("swim_pose", false)
	if swims != entity.get("heard_swim", swims):
		if swims:
			play_at("splash", place)
	entity.heard_swim = swims
	var animation: AnimationPlayer = entity.animation
	if speed < 0.6 or speed > 14.0 or not is_instance_valid(animation) or not animation.is_playing() or entity.spec == "chicken":
		return
	var length := maxf(animation.current_animation_length, 0.01)
	var phase := int(animation.current_animation_position / length * 2.0) % 2
	if phase == int(entity.get("heard_phase", phase)):
		entity.heard_phase = phase
		return
	entity.heard_phase = phase
	if place.distance_squared_to(_focus) > STEP_REACH * STEP_REACH:
		return
	var own := _is_own(entity)
	if not own:
		if _step_wait > 0.0:
			return
		_step_wait = STEP_GAP
	if swims:
		play_at("stroke", place, -2.0 if own else -6.0, STEP)
		return
	var gain := float(STEP_DB[entity.group]) + (3.0 if entity.running else 0.0) - (9.0 if entity.crouch else 0.0)
	if entity.spec == "boss_gundar":
		gain += 4.0
	var surface := surface_at(place, float(entity.get("snow_depth", 0.0)))
	play_at("step-" + surface, place, gain, STEP)
	# Shoes on wet grass.
	if surface == "grass" and _motion.climate.x > 0.7 and _rng.randf() < 0.5:
		play_at("step-mud", place, gain - 6.0, STEP)

func _call_out(entity: Dictionary, delta: float) -> void:
	if entity.spec == "wolf":
		var hunts: bool = entity.get("heard", {}).get("state", "") == "hunt"
		entity.call_in = float(entity.get("call_in", _rng.randf_range(0.0, 2.0))) - (delta if hunts else 0.0)
		if entity.call_in <= 0.0:
			entity.call_in = _rng.randf_range(2.5, 6.0)
			play_at("wolf-growl", entity.target, 0.0, NATURE)
		return
	if not CALLS.has(entity.spec):
		return
	var pause: Vector2 = CALLS[entity.spec]
	entity.call_in = float(entity.get("call_in", _rng.randf_range(0.5, pause.y))) - delta
	if entity.call_in > 0.0:
		return
	entity.call_in = _rng.randf_range(pause.x, pause.y)
	# Hens sleep at night.
	if entity.spec == "chicken" and _is_night():
		return
	play_at(entity.spec, entity.target, -5.0, NATURE)

# Voices that nobody sees: owls and wolves at night, a rooster in the morning. By day wild birds are heard only from the passing flock.
func _call_from_afar(delta: float) -> void:
	if _frame.is_empty():
		return
	var night := _is_night()
	if _was_night and not night:
		for entity: Dictionary in _entities.values():
			if entity.group == "animals" and entity.spec == "chicken":
				play_at("rooster", entity.target, 0.0, NATURE)
				play_at("rooster", entity.target + Vector2(9.0, -6.0), -4.0, NATURE, 3.4)
				break
	_was_night = night
	_far_wait -= delta
	if _far_wait > 0.0:
		return
	_far_wait = _rng.randf_range(28.0, 75.0)
	if not night or _motion.climate.x > 0.3 or not _woods_nearby():
		return
	var place := _focus + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(12.0, 17.0)
	var winter := Calendar.is_winter(float(_frame.get("calendar_time", 0.0)))
	play_at("wolf-howl" if _rng.randf() < (0.7 if winter else 0.35) else "owl", place, -3.0, NATURE)

func _is_night() -> bool:
	return Calendar.is_night(float(_frame.get("calendar_time", 0.0)))

func _woods_nearby() -> bool:
	var trees := 0
	for record: Dictionary in _resources.values():
		if record.source == "wood":
			trees += 1
	return trees >= 6

func _search_loops() -> void:
	var places := {"fire": [], "wildfire": [], "stream": [], "cart": []}
	for entity: Dictionary in _entities.values():
		if entity.group == "camps" or (entity.group == "buildings" and entity.spec in FIRE_KINDS):
			places.fire.append(Vector2(entity.node.position.x, entity.node.position.z))
		elif entity.has("engine"):
			var place := Vector2(entity.node.position.x, entity.node.position.z)
			if place.distance_to(entity.get("rolled_from", place)) > 0.05:
				places.cart.append(place)
			entity.rolled_from = place
	for fire: Dictionary in _fires.values():
		places.wildfire.append(fire.place)
	var water := _nearest_stream()
	if water != Vector2.INF:
		places.stream.append(water)
	for kind: String in places:
		var near: Array = places[kind].filter(func(place: Vector2) -> bool: return place.distance_to(_focus) < float(LOOP_REACH[kind]))
		near.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(_focus) < b.distance_squared_to(_focus))
		_wanted[kind] = near.slice(0, int(LOOPS[kind]))

# Rings of cells around the hero, so the first open water found is the nearest.
func _nearest_stream() -> Vector2:
	var center := Vector2i(_focus.round())
	for ring in range(0, int(LOOP_REACH.stream) + 1):
		for step in range(-ring, ring + 1):
			for cell: Vector2i in [Vector2i(step, -ring), Vector2i(step, ring), Vector2i(-ring, step), Vector2i(ring, step)]:
				if _motion.ice.is_open_water(center + cell) and _world.terrain(center + cell) == "river":
					return Vector2(center + cell)
	return Vector2.INF

func _blend_loops(delta: float) -> void:
	for kind: String in _loops:
		var free: Array = _wanted.get(kind, []).duplicate()
		var idle: Array[AudioStreamPlayer3D] = []
		# A player keeps the source it already has, so the flames do not swap places.
		for player: AudioStreamPlayer3D in _loops[kind]:
			var at := Vector2(player.position.x, player.position.z)
			var kept := -1
			for index in free.size():
				if at.distance_squared_to(free[index]) < 9.0:
					kept = index
					break
			if player.playing and kept >= 0:
				var place: Vector3 = _ground.call(free[kept]) + Vector3.UP * 0.4
				player.position = player.position.lerp(place, 1.0 - exp(-6.0 * delta))
				player.volume_db = move_toward(player.volume_db, float(LOOP_DB[kind]), LOOP_FADE * delta)
				free.remove_at(kept)
			else:
				idle.append(player)
		for player in idle:
			if player.playing:
				player.volume_db -= LOOP_FADE * delta
				if player.volume_db <= -LOOP_FADE:
					player.stop()
			elif not free.is_empty() and player.stream != null:
				player.position = _ground.call(free.pop_front()) + Vector3.UP * 0.4
				player.volume_db = -LOOP_FADE * 0.6
				player.play(randf() * player.stream.get_length())

func _free_player(kind: int) -> AudioStreamPlayer3D:
	var weakest: AudioStreamPlayer3D = null
	for player in _pool:
		if not player.playing:
			return player
		if weakest == null or int(player.get_meta(&"kind")) < int(weakest.get_meta(&"kind")):
			weakest = player
	return weakest if int(weakest.get_meta(&"kind")) < kind else null

func _speaker() -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	player.unit_size = FULL_REACH
	player.max_db = 0.0
	player.max_distance = REACH
	player.panning_strength = 0.8
	add_child(player)
	return player
