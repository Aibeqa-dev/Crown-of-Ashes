extends "res://tests/army_load.gd"
## Checks that an army shares its turns out over the ticks and comes into view one by one:
## godot --headless --path . -s res://tests/army_smoke.gd

var failed := false

func _run() -> void:
	_begin(RAIDS[3])
	var raid: Dictionary = sim.data.first_raid
	var army: Array[String] = sim.raid.living_ids(sim, raid.id)
	_check(int(raid.size) == Rules.group_size(int(raid.wave), int(raid.day), HEROES)
		and army.size() <= sim.raid.MAX_ACTIVE and sim.raid.pending(raid) > 0, "the army waits in bounded groups")
	_check_turns(raid, army)
	await _check_arrivals()
	print("ARMY_SMOKE_FAILED" if failed else "ARMY_SMOKE_OK turns over several ticks, everybody acts, arrivals one by one, the crowd moves in groups")
	quit(int(failed))

func _check(good: bool, what: String) -> void:
	if not good:
		failed = true
		print("  FAIL ", what)

func _check_turns(raid: Dictionary, army: Array[String]) -> void:
	var turns := {}
	var most := 0
	for _index in 120:
		var before: Array = sim.raid._turns.duplicate()
		_tick()
		var after: Array = sim.raid._turns
		var begun: bool = after.size() > before.size()
		var living: Array = sim.raid.living_ids(sim, raid.id)
		# Turns that are late by more than a step are dropped, not taken.
		var queue: Array = before.slice(-living.size()) + living if begun else before
		var done: int = queue.size() - after.size()
		most = maxi(most, done)
		for id: String in queue.slice(0, done):
			turns[id] = int(turns.get(id, 0)) + 1
	_check(raid.state == "active", "the raid goes on")
	_check(most > 0 and most <= 20, "no more than 20 raiders think within one tick, not %d" % most)
	var idle := army.filter(func(id: String) -> bool: return sim.data.bandits.has(id) and int(turns.get(id, 0)) < 8)
	_check(idle.is_empty(), "everybody has had enough turns in two seconds, %d had not" % idle.size())
	# A long step still moves the whole army at once.
	sim.raid.advance(Rules.SIM_STEP)
	sim.raid.advance(Rules.SIM_STEP)
	_check(sim.raid._turns.size() <= army.size() / 2, "a long step leaves nobody behind")

func _check_arrivals() -> void:
	view = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_process(false)
	view.snap_focus(Sim.position(sim.data.players[hero]))
	sim.refresh_spatial()
	var full: Dictionary = sim.snapshot(hero).duplicate(true)
	# Put a crowd near the camera to test rendering separately from the live raid cap.
	var front := Sim.position(sim.data.players[hero])
	full.bandits.clear()
	for index in range(36):
		var angle := TAU * index / 36.0
		var at := front + Vector2.from_angle(angle) * (2.8 + 0.55 * (index % 3))
		full.bandits["render_%02d" % index] = {"x": at.x, "y": at.y, "health": 42.0, "max_health": 42.0,
			"raid_id": full.raid.id, "state": "advance", "facing_x": -cos(angle), "facing_y": -sin(angle), "variant": ""}
	var empty := full.duplicate(true)
	empty.bandits = {}
	view.set_snapshot(empty, "")
	_check(_raiders() == 0, "nobody is there yet")
	view.set_snapshot(full.duplicate(true), "")
	_check(_raiders() == 1, "one raider appears with the snapshot, not %d" % _raiders())
	view._process(0.01)
	view._process(0.01)
	_check(_raiders() == 2, "and one more with a frame, not %d" % _raiders())
	for _index in 90:
		view._process(0.01)
	var visible: int = full.bandits.keys().filter(func(id: String) -> bool:
		return view._entity_visible("bandits", id, full.bandits[id], view._point(full.bandits[id]))).size()
	_check(visible > 20 and _raiders() == visible, "all %d are in view at last, not %d" % [visible, _raiders()])
	_check_crowd(full)
	_check_rehearsal()
	view.queue_free()
	await process_frame

## The raiders far from the middle take a snapshot over a few frames, and nobody is left with frozen clips.
func _check_crowd(full: Dictionary) -> void:
	view.motion._crowd_in = 0.0
	view._process(0.01)
	var crowd: Array = view._entities.values().filter(func(entity: Dictionary) -> bool: return entity.get("crowd", false))
	# Siege engines move in their own way.
	var walkers: int = view._entities.values().filter(func(entity: Dictionary) -> bool:
		return entity.group == "bandits" and entity.has("body_motion")).size()
	_check(crowd.size() == walkers - Motion.DETAILED_RAIDERS, "all but the nearest are the crowd, not %d" % crowd.size())
	var moved := full.duplicate(true)
	for id: String in moved.bandits:
		moved.bandits[id].x = float(moved.bandits[id].x) + 0.3
	view.set_snapshot(moved, "")
	var behind := func() -> int: return crowd.filter(func(entity: Dictionary) -> bool:
		return absf(entity.target.x - float(moved.bandits[entity.id].x)) > 0.001).size()
	_check(behind.call() == crowd.size(), "the crowd waits for its turn")
	view._process(0.01)
	_check(behind.call() > 0 and behind.call() < crowd.size(), "a part of the crowd follows with a frame")
	for _index in view.LATE_FRAMES:
		view._process(0.01)
	_check(behind.call() == 0, "the whole crowd has followed, %d have not" % behind.call())
	var before: Array = crowd.map(func(entity: Dictionary) -> float: return entity.animation.current_animation_position)
	for _index in view.HIDDEN_FRAMES * 2:
		view._process(0.01)
	var still := 0
	for index in crowd.size():
		still += int(is_equal_approx(crowd[index].animation.current_animation_position, before[index]))
	_check(still == 0, "every clip in the crowd goes on, %d stand still" % still)
	var one: Dictionary = crowd[0]
	view.motion.fall(one)
	_check(one.animation.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE, "whoever falls gets the clips back")

## Everything a battle needs is ready when the world opens, and blows share their paint.
func _check_rehearsal() -> void:
	var Avatar := preload("res://scripts/world_avatar_3d.gd")
	view.prepare_battle()
	for body: String in ["archer", "guard", "shieldman", "farmer"]:
		_check(Avatar._bodies.has(body) and Avatar._cloth.has(Avatar._bodies[body][0]), "the %s is ready" % body)
	for hero: String in ["hero_m0", "hero_f3"]:
		_check(Avatar._heads.has(Avatar._bodies[hero][0]), "%s can fall and wake up in shorts" % hero)
	_check(is_instance_valid(view._rehearsal), "the fighters are drawn once")
	for _index in view.REHEARSAL_FRAMES:
		view._process(0.01)
	_check(view._rehearsal == null, "and then leave")
	var paints := {}
	for serial in 2:
		var burst: Node3D = view.Impact.new()
		view.add_child(burst)
		burst.burst("stone-hit", serial, false)
		for bit: MeshInstance3D in burst._bits:
			paints[bit.material_override] = true
	_check(paints.size() == 2, "two blows use the same two paints, not %d" % paints.size())

func _raiders() -> int:
	return view._entities.values().filter(func(entity: Dictionary) -> bool: return entity.group == "bandits").size()
