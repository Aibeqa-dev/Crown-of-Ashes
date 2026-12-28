extends SceneTree
## Puddles are shallow: a hero wades through them with a heavy step, while lakes, rivers and trenches stay deep.
## godot --headless --path . -s tests/puddle_smoke.gd
## Draw it into PNG files: godot --path . --resolution 1280x720 -s tests/puddle_smoke.gd -- --out=/some/folder

const Sim = preload("res://scripts/simulation.gd")
const World = preload("res://scripts/world_system.gd")
const Prediction = preload("res://scripts/player_prediction.gd")
const Scene = preload("res://World3D.tscn")
const SnowMotion = preload("res://scripts/snow_motion_3d.gd")
const SwimMotion = preload("res://scripts/swim_motion_3d.gd")
const STEP := 0.05

var sim: Sim
var owner: String
var view: Node3D
var out := ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	sim = Sim.new()
	if not check(sim.open(1848, "user://puddle-smoke-%d.json" % Time.get_ticks_usec()).is_empty(), "start a fresh world"):
		return
	sim.calendar_offset = 100.0 - sim.clock
	owner = sim.login(1, "puddle-check", "Путник")
	# Nobody guards a rare place beside the puddle and strikes the hero.
	sim.data.rescue_camps.clear()
	sim.data.captives.clear()
	sim.data.bandits.clear()
	var player: Dictionary = sim.data.players[owner]
	var bodies := water_bodies()
	for body: Array in bodies:
		for cell: Vector2i in body:
			if sim.world.is_puddle(cell) != (body.size() <= World.PUDDLE_CELLS):
				check(false, "water of %d cells at %s" % [body.size(), cell])
				return
	var course := crossing(bodies)
	if not check(not course.is_empty(), "find a puddle to walk through"):
		return
	var start := Vector2(course[0])
	var direction := Vector2(course[1])
	var puddle: Vector2i = course[0] + course[1]
	view = Scene.instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_display_preferences("high", false, "E")
	view.set_process(false)
	view.snap_focus(start)
	put(player, start)
	view.set_snapshot(snapshot(), owner)
	var actor: Dictionary = view._entities["players:" + owner]

	# The guest's own steps have to agree with the host's, or the hero would jump.
	var prediction := Prediction.new()
	prediction.setup(World.new(int(sim.data.seed), int(sim.data.layout)))
	var frame := snapshot()
	prediction.observe(frame, frame.players[owner])
	var waded := 0
	var clips := {}
	var deepest := 0.0
	for tick in 80:
		var before := Sim.position(player)
		var wet := sim.wades(before)
		sim.input_for(1, direction, true, false, tick + 1)
		prediction.sent(tick + 1, direction, true, false)
		sim.advance(STEP)
		prediction.advance(STEP)
		var after := Sim.position(player)
		if not check(prediction.position.distance_to(after) < 0.16, "the guest agrees with the host at step %d" % tick):
			return
		frame = snapshot()
		prediction.observe(frame, frame.players[owner])
		if not check(not frame.players[owner].swimming, "nobody swims in a puddle"):
			return
		view.set_snapshot(frame, owner)
		view._move_actor(actor, STEP)
		if not check(actor.animation.current_animation not in [SwimMotion.SWIM, SwimMotion.TREAD], "nor looks like a swimmer"):
			return
		if actor.wading:
			clips[actor.animation.current_animation] = true
			deepest = maxf(deepest, actor.sink)
		if wet:
			waded += 1
			if not check(before.distance_to(after) <= World.PUDDLE_SPEED * STEP * 1.15, "the water slows a running hero"):
				return
			if not out.is_empty() and waded in [6, 14]:
				await draw("puddle_%d.png" % waded)
		elif waded > 0 and tick > 40:
			break
	if not check(waded >= 10 and not sim.wades(Sim.position(player)), "wade through to the other side in %d steps" % waded):
		return
	if not check(clips.has(SnowMotion.WADE), "with the heavy step of deep snow: %s" % [clips.keys()]):
		return
	if not check(deepest > 0.03 and deepest < 0.12, "the water covers the feet, not the knees: %.2f" % deepest):
		return

	put(player, Vector2(puddle))
	player.hygiene = 10.0
	sim.input_for(1, Vector2.ZERO, false, false)
	sim.advance(1.0)
	if not check(float(player.hygiene) > 10.0, "a puddle still washes"):
		return
	view.set_snapshot(snapshot(), owner)
	view._move_actor(actor, 1.0, true)
	if not check(actor.animation.current_animation == &"Idle" and absf(actor.visual.position.y) < 0.01, "stand in a puddle upright"):
		return
	if not check(absf(actor.body_motion.ground.call(Vector2(puddle)).y - actor.node.position.y) < 0.01, "the feet stand on the bottom, not on the water"):
		return
	if not out.is_empty():
		# The step fades into the standing pose over the next frames, and the bones that move by themselves need them too.
		for _index in 30:
			view._process(STEP)
			view._move_actor(actor, STEP)
			actor.animation.advance(STEP)
			await process_frame
		await draw("puddle_stand.png")
	if not check_raider(puddle) or not check_ice(puddle) or not check_trench(puddle):
		return
	var lake: Vector2i = bodies.filter(func(body: Array) -> bool: return body.size() > 20)[0][0]
	if not check(sim.afloat(Vector2(lake)) and not sim.wades(Vector2(lake)), "a lake is still deep"):
		return
	print("PUDDLE_SMOKE_OK waded %d steps, %.2f deep" % [waded, deepest])
	quit(0)

## Raiders end up in a puddle when its ice melts. They climb out unharmed.
func check_raider(puddle: Vector2i) -> bool:
	sim.data.bandits["stray"] = {"raid_id": "none", "variant": "", "x": float(puddle.x), "y": float(puddle.y), "health": 42.0, "max_health": 42.0,
		"state": "waiting", "swing_until": 0.0, "attack_at": 0.0}
	for tick in 120:
		sim._advance_sunk(STEP)
		sim.clock += STEP
	var bandit: Dictionary = sim.data.bandits.get("stray", {})
	var safe := check(not bandit.is_empty() and is_equal_approx(float(bandit.health), 42.0) and not sim.in_water(Sim.position(bandit)),
		"a raider climbs out of a puddle unharmed")
	sim.data.bandits.erase("stray")
	sim.sunk.erase("stray")
	return safe

func check_ice(puddle: Vector2i) -> bool:
	sim.ice.firm = true
	var crowd: Array[Vector3] = []
	for index in 6:
		crowd.append(Vector3(puddle.x, puddle.y, 1.0))
	for tick in 200:
		sim.ice.advance(crowd, sim.clock + tick * STEP, STEP)
	var holds := check(sim.ice.is_solid(puddle) and not sim.ice.cells.has(puddle) and not sim.wades(Vector2(puddle)), "a puddle freezes to the bottom")
	sim.ice.firm = false
	return holds

func check_trench(puddle: Vector2i) -> bool:
	for side in World.DIRECTIONS:
		var cell := puddle + side
		if sim.world.is_walkable(cell):
			var dug: Array[Vector2i] = [cell]
			sim.world.set_trenches(dug)
			var right := check(sim.afloat(Vector2(cell)) and sim.wades(Vector2(puddle)), "a trench is deep and leaves the puddle shallow")
			dug.clear()
			sim.world.set_trenches(dug)
			return right
	return check(false, "find a bank to dig")

func water_bodies() -> Array:
	var bodies := []
	var seen := {}
	var bounds: Rect2i = sim.world.map_bounds().grow(-8)
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var first := Vector2i(x, y)
			if seen.has(first) or not sim.world.is_swimmable(first):
				continue
			seen[first] = true
			var body: Array[Vector2i] = [first]
			var index := 0
			while index < body.size():
				for side in World.DIRECTIONS:
					var next := body[index] + side
					if not seen.has(next) and sim.world.is_swimmable(next):
						seen[next] = true
						body.append(next)
				index += 1
			bodies.append(body)
	return bodies

## A dry cell, a direction through one or two cells of a puddle and dry ground behind it.
func crossing(bodies: Array) -> Array:
	for body: Array in bodies:
		if body.size() < 2 or body.size() > 3:
			continue
		for cell: Vector2i in body:
			for side in World.DIRECTIONS:
				var path := [cell - side, cell, cell + side, cell + side * 2, cell + side * 3]
				if path[2] in body and [path[0], path[3], path[4]].all(func(dry: Vector2i) -> bool:
						return sim.world.is_walkable(dry) and sim.can_move(Vector2(dry)) and sim.world.resource_at(dry).is_empty()):
					return [path[0], side]
	return []

func put(player: Dictionary, place: Vector2) -> void:
	player.x = place.x
	player.y = place.y

func snapshot() -> Dictionary:
	sim.refresh_spatial()
	return sim.snapshot(owner).duplicate(true)

func draw(title: String) -> void:
	view.camera.size = 2.6
	for _index in 6:
		view._process(0.0001)
		view.camera.size = 2.6
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(title))
	print("drawn ", title)

func check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("PUDDLE_SMOKE_FAILED ", label)
		quit(1)
	return condition
