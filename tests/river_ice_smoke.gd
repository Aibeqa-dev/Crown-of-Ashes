extends SceneTree
## Winter ice: crossing, cracks under a crowd, the fall, raiders on the ice, refreezing, the thaw and the view.

const Sim = preload("res://scripts/simulation.gd")
const Ice = preload("res://scripts/river_ice.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Scene = preload("res://World3D.tscn")
const SwimMotion = preload("res://scripts/swim_motion_3d.gd")
const SnapshotStream = preload("res://scripts/snapshot_stream.gd")
const Prediction = preload("res://scripts/player_prediction.gd")
const STEP := 0.05
const WINTER := Calendar.YEAR_SECONDS - Calendar.SEASON_SECONDS
const FROZEN := WINTER + 240.0

var sim: Sim
var ids: Array[String] = []
# Dry cells on both banks and the way across. The river is at least four cells wide here.
var near := Vector2i.ZERO
var far := Vector2i.ZERO
var ahead := Vector2i.ZERO
var middle := Vector2.ZERO
var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check_calendar()
	_open()
	if far == near:
		_check(false, "No river near the start")
	else:
		_check_crossing()
		_open()
		_check_guest()
		_open()
		_check_crowd()
		_open()
		_check_chase()
		_open()
		_check_thaw()
		_open()
		_check_reload()
		for quality: String in ["high", "low"]:
			_open()
			_check_view(quality)
	if _passed:
		print("RIVER_ICE_OK calendar, crossing, guest, crowd, fall, raiders, refreezing, thaw, reload and view")
	quit(0 if _passed else 1)

func _check_calendar() -> void:
	var before := Calendar.ice(0.0)
	for second in range(1, int(Calendar.YEAR_SECONDS) + 60):
		var now := Calendar.ice(second)
		_check(absf(now - before) < 0.03, "Ice grows and melts slowly: %d" % second)
		_check(now == 0.0 or Calendar.is_winter(second), "Ice lies only in winter: %d" % second)
		before = now
	_check(Calendar.ice(FROZEN) == 1.0 and Calendar.ice(WINTER + 20.0) < Ice.BEARS, "Ice needs a morning to grow")

func _open() -> void:
	sim = Sim.new()
	_check(sim.open(1848, "user://river-ice-smoke-%d.json" % Time.get_ticks_usec()).is_empty(), "A fresh world opens")
	ids.clear()
	for peer in range(1, 5):
		ids.append(sim.login(peer, "ice-check-%d" % peer, "Путник %d" % peer))
	sim.data.bandits.clear()
	for camp: Dictionary in sim.data.rescue_camps.values():
		camp.guards.clear()
	if far == near:
		_find_river()
	_set_time(FROZEN)
	_scatter()

func _find_river() -> void:
	var bounds: Rect2i = sim.world.map_bounds().grow(-14)
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			for heading: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
				var width := 1
				while width < 7 and _river(cell + heading * width, heading):
					width += 1
				if width < 5 or not _dry(cell) or not _dry(cell - heading) or not _dry(cell + heading * width) or not _dry(cell + heading * (width + 1)):
					continue
				near = cell
				far = cell + heading * width
				ahead = heading
				middle = Vector2(cell) + Vector2(heading) * roundf(width / 2.0)
				return

func _river(cell: Vector2i, heading: Vector2i) -> bool:
	for side in range(-2, 3):
		if not sim.world.is_swimmable(cell + Vector2i(heading.y, heading.x) * side):
			return false
	return true

func _dry(cell: Vector2i) -> bool:
	return sim.can_move(Vector2(cell)) and sim.world.resource_at(cell).is_empty()

## Everyone waits far from the others.
func _scatter() -> void:
	for index in ids.size():
		_put(index, Vector2(near - ahead) + Vector2(ahead.y, ahead.x) * index * 3.0)

func _put(index: int, place: Vector2) -> void:
	sim.data.players[ids[index]].x = place.x
	sim.data.players[ids[index]].y = place.y

func _at(index: int) -> Vector2:
	return Sim.position(sim.data.players[ids[index]])

func _set_time(calendar: float) -> void:
	sim.calendar_offset = calendar - sim.clock
	sim.ice.select(calendar)

func _pass(seconds: float) -> void:
	for _step in roundi(seconds / STEP):
		sim.advance(STEP)

func _check_crossing() -> void:
	var tile := near + ahead
	_check(sim.can_cross(Vector2(tile)) and not sim.can_move(Vector2(tile)), "Ice bears heroes, residents stay on the bank")
	_check(sim.world.find_path(near, far, {}, 12).is_empty() and not sim.world.find_path(near, far, {}, 12, Vector2i.ZERO, 0, sim.ice).is_empty(), "The way over the ice is shorter")
	_put(0, Vector2(near))
	var fastest := 0.0
	for _step in 200:
		var before := _at(0)
		sim.input_for(1, Vector2(ahead), true, false)
		sim.advance(STEP)
		fastest = maxf(fastest, before.distance_to(_at(0)) / STEP)
		sim.refresh_spatial()
		_check(not sim.snapshot(ids[0]).players[ids[0]].swimming, "Nobody swims on ice")
		if Vector2i(_at(0).round()) == far:
			break
	_check(Vector2i(_at(0).round()) == far and fastest > Sim.RUN_SPEED * 0.9, "A hero runs across the frozen river")
	_check(sim.ice.cells.is_empty(), "One person leaves no cracks")
	_check(sim.raid.open_cell(sim, tile), "Raiders may cross")
	_set_time(WINTER - 100.0)
	_check(not sim.can_cross(Vector2(tile)) and sim.afloat(Vector2(tile)), "In autumn the river is open")

## A guest gets the ice as changes in the stream and moves its own hero over it just as the host does.
func _check_guest() -> void:
	var sender := SnapshotStream.Sender.new()
	var receiver := SnapshotStream.Receiver.new()
	var guest := Prediction.new()
	guest.setup(sim.world)
	_put(0, Vector2(near))
	var worst := 0.0
	var crossed := false
	for turn in 60:
		sim.input_for(1, Vector2(ahead), true, false, turn + 1)
		var frame := _deliver(sender, receiver)
		guest.observe(frame, frame.players[ids[0]])
		guest.sent(turn + 1, Vector2(ahead), true, false)
		sim.advance(STEP)
		guest.advance(STEP)
		worst = maxf(worst, guest.position.distance_to(_at(0)))
		if Vector2i(_at(0).round()) == far:
			crossed = true
			break
	_check(crossed and worst < 0.02, "The guest's hero runs over the ice with the host: %.3f apart" % worst)
	# The last input lasts for a moment and would carry the hero out of the crowd.
	_pass(0.5)
	_gather(4)
	_pass(3.3)
	var hole := _deliver(sender, receiver)
	_check(float(hole.get("ice", {}).get(Vector2i(middle), 0.0)) >= Ice.BROKEN, "The guest sees the hole")
	_check(hole.players[ids[0]].swimming, "The guest's hero swims in the hole")
	guest.observe(hole, hole.players[ids[0]])
	guest.sent(100, Vector2(ahead), true, false)
	var from := guest.position
	guest.advance(STEP)
	_check(from.distance_to(guest.position) <= Sim.World.SWIM_SPEED * STEP + 0.001, "The guest does not run on open water")
	_scatter()
	_set_time(WINTER - 100.0)
	_check(not _deliver(sender, receiver).has("ice"), "The guest forgets the ice after the thaw")

func _deliver(sender: SnapshotStream.Sender, receiver: SnapshotStream.Receiver) -> Dictionary:
	sim.refresh_spatial()
	var update := sender.pack(sim.snapshot(ids[0]))
	sender.confirm(update.serial)
	return receiver.restore(update.serial, update.bytes)

func _gather(count: int) -> void:
	for index in count:
		_put(index, middle + Vector2.from_angle(TAU * index / 4.0) * 0.45)

func _check_crowd() -> void:
	_gather(3)
	_pass(8.0)
	_check(sim.ice.cells.is_empty(), "Three people may stand together")
	_gather(4)
	var health := float(sim.data.players[ids[0]].health)
	_pass(1.3)
	var cell := Vector2i(middle)
	_check(sim.ice.cells.get(cell, 0.0) > 0.3 and sim.ice.is_solid(cell), "Under four people the ice cracks first")
	_check(sim.world_sounds.any(func(event: Dictionary) -> bool: return event.cue == "ice-crack"), "Cracks are heard")
	_check(float(sim.snapshot(ids[0]).get("ice", {}).get(cell, 0.0)) > 0.3, "Cracks are sent")
	_pass(2.0)
	_check(not sim.ice.is_solid(cell) and sim.world_sounds.any(func(event: Dictionary) -> bool: return event.cue == "ice-break"), "Then it breaks")
	for index in 4:
		var player: Dictionary = sim.data.players[ids[index]]
		_check(sim.afloat(_at(index)), "Everyone falls in: %d" % index)
		_check(float(player.health) <= health - Ice.PLUNGE_DAMAGE + 0.1 and float(player.warmth) < 60.0, "The fall hurts and chills: %.1f, %.1f" % [player.health, player.warmth])
	_check(sim.command(1, "use_skill", ["dash", Vector2.RIGHT]) != "", "No skills in the water")
	_check(sim.ice.is_solid(near + ahead) and sim.ice.cells.size() < 60, "The ice holds away from the hole")
	for _step in 120:
		sim.input_for(1, -Vector2(ahead), true, false)
		sim.advance(STEP)
		if not sim.afloat(_at(0)):
			break
	_check(not sim.afloat(_at(0)), "A hero climbs out on the edge")
	_scatter()
	_pass(Ice.REFREEZE_SECONDS + 1.0)
	_check(sim.ice.is_solid(cell) and sim.ice.cells.get(cell, 0.0) > 0.4, "The hole freezes over and stays thin for a while")
	_pass(Ice.HEAL_SECONDS)
	_check(sim.ice.cells.is_empty(), "Later the ice is whole again")

func _raid(places: Array[Vector2]) -> Array[String]:
	var owner: String = sim.settlement_owner(ids[0])
	var center := near - ahead * 9
	var altar := Worlds.build(sim, owner, "settlement_center", center)
	var raid: Dictionary = sim.data.first_raid
	raid.merge({"state": "active", "owner": owner, "target": altar, "spawned_at": sim.clock - 1.0, "spawned_minute": 0,
		"siege_origin": [sim.data.buildings[altar].x, sim.data.buildings[altar].y]}, true)
	var group: Array[String] = []
	for index in places.size():
		var id := "bandit_ice_%d" % index
		sim.data.bandits[id] = {"raid_id": raid.id, "variant": "", "x": places[index].x, "y": places[index].y, "health": 42.0, "max_health": 42.0,
			"state": "advance", "attack_at": 0.0, "swing_until": 0.0, "held_item": "stone_knife", "damage": 9.0, "structure": 1.0}
		group.append(id)
	return group

func _check_chase() -> void:
	var places: Array[Vector2] = []
	for index in 6:
		places.append(Vector2(far + ahead) + Vector2(index % 3 - 1, index / 3) * 0.3)
	var group := _raid(places)
	for index in 4:
		sim.intents[ids[index]].grace_until = INF
	_put(0, Vector2(near))
	sim.intents[ids[0]].grace_until = 0.0
	var fell := {}
	var landed := {}
	for _step in 500:
		sim.data.players[ids[0]].health = 100.0
		_put(0, Vector2(near))
		sim.advance(STEP)
		for id in group:
			if sim.sunk.has(id):
				fell[id] = true
				_check(sim.is_pinned(id), "A raider in the water cannot fight")
			elif fell.has(id) and sim.data.bandits.has(id):
				landed[id] = true
	_check(fell.size() >= 3, "The crowd of raiders breaks the ice: %d" % fell.size())
	_check(landed.size() + 6 - sim.data.bandits.size() >= fell.size(), "Everyone climbs out or drowns: %d of %d" % [landed.size(), fell.size()])
	for id in landed:
		_check(not sim.data.bandits.has(id) or float(sim.data.bandits[id].health) < 35.0, "The water weakens them")
	print("ICE_CHASE fell=%d landed=%d alive=%d" % [fell.size(), landed.size(), sim.data.bandits.size()])

func _check_thaw() -> void:
	for index in 4:
		sim.intents[ids[index]].grace_until = INF
	var group := _raid([middle, Vector2(near)] as Array[Vector2])
	_put(1, middle)
	_set_time(Calendar.YEAR_SECONDS - 60.0)
	sim.data.bandits[group[0]].x = middle.x
	_check(sim.ice.firm, "The ice still holds")
	for _step in 1200:
		_put(1, middle)
		var bandit: Dictionary = sim.data.bandits.get(group[0], {})
		if sim.ice.firm and not bandit.is_empty():
			bandit.x = middle.x
			bandit.y = middle.y
		sim.advance(STEP)
		if not sim.ice.firm:
			break
	_check(not sim.ice.firm and sim.afloat(_at(1)), "In the end the ice lets people down")
	_pass(0.2)
	_check(sim.sunk.has(group[0]) and not sim.sunk.has(group[1]), "A raider on the river falls in")
	_check(sim.data.bandits.has(group[1]), "Raiders on the near bank stay")
	_pass(20.0)
	_check(sim.sunk.is_empty(), "Nobody is left in the water")
	# A raider beyond the river finds no way without the ice.
	var walled: Dictionary = sim.data.bandits.get(group[1], {})
	if not walled.is_empty():
		sim.raid.leave_stranded(sim, [group[1]])
		_check(sim.data.bandits.has(group[1]), "Who can reach the village goes on")

func _check_reload() -> void:
	_gather(4)
	_pass(3.5)
	_scatter()
	_check(not sim.ice.cells.is_empty() and sim.save() == OK, "Save a world with a hole")
	var again := Sim.new()
	_check(again.open(1848, sim.save_path).is_empty() and again.ice.firm and again.ice.is_solid(Vector2i(middle)), "A loaded winter has whole ice")

func _check_view(quality: String) -> void:
	var view: Node3D = Scene.instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_display_preferences(quality, false, "E")
	view.set_process(false)
	view.snap_focus(middle)
	var group := _raid([middle + Vector2(0.4, 0.4)] as Array[Vector2])
	for id in ids:
		sim.intents[id].grace_until = INF
	_gather(4)
	_show(view)
	var hero: Dictionary = view._entities["players:" + ids[0]]
	var raider: Dictionary = view._entities["bandits:" + group[0]]
	_check(not hero.swim_pose and not raider.swim_pose, "People stand on the ice")
	view._process(0.05)
	_check(float(view._terrain._water_material.get_shader_parameter("ice")) == 1.0, "The water is drawn frozen")
	for _step in 80:
		# The raider would rather go for the village.
		if sim.sunk.is_empty():
			sim.data.bandits[group[0]].merge({"x": middle.x, "y": middle.y}, true)
		sim.advance(STEP)
		_show(view)
		view._process(0.05)
	_check(hero.swim_pose and raider.swim_pose, "People swim in the hole")
	_check(raider.animation.current_animation in [SwimMotion.SWIM, SwimMotion.TREAD] and raider.visual.position.y < -0.1, "A raider keeps the head above the water")
	_check(view._terrain._water_material.get_shader_parameter("ice_marks") != null, "The hole is drawn")
	for _step in 160:
		sim.advance(STEP)
		_show(view)
		view._process(0.05)
	_check(not sim.data.bandits.has(group[0]) or (not raider.swim_pose and raider.visual.position.y == 0.0), "A raider stands up after climbing out")
	view.queue_free()

func _show(view: Node3D) -> void:
	sim.refresh_spatial()
	view.set_snapshot(sim.snapshot(ids[0]), ids[0])

func _check(ok: bool, label: String) -> void:
	if not ok and _passed:
		_passed = false
		printerr("RIVER_ICE_FAILED ", label)
	elif not ok:
		printerr("  also: ", label)
