extends SceneTree
## Every animal and a person fall as loose bodies: on flat ground, on a slope and out of a run. Also measures the price.
## godot --headless --path . -s tests/ragdoll_smoke.gd

const Models = preload("res://scripts/world_models_3d.gd")
const Fallen = preload("res://scripts/fallen_body_3d.gd")
const Carcass = preload("res://scripts/carcass_3d.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const World = preload("res://scripts/world_system.gd")
const Sim = preload("res://scripts/simulation.gd")
const Scene = preload("res://World3D.tscn")
const Pose = preload("res://scripts/fall_pose_3d.gd")
const STEP := 1.0 / 60.0

var _failed := false
var _models: Models
var _tilt := 0.0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_models = Models.new()
	seed(7)
	for tilt: float in [0.0, 0.35]:
		_tilt = tilt
		for species: String in ["pig", "chicken", "wolf", "deer", "bear"]:
			for turn in 8:
				_drop_animal(species, turn)
		for turn in 6:
			_drop_person(turn)
	_check_marks()
	await _check_view()
	if not _failed:
		print("RAGDOLL_OK every animal and a person fall, lie on the ground and come to rest")
	quit(int(_failed))

func _ground(point: Vector2) -> Vector3:
	return Vector3(point.x, point.x * _tilt, point.y)

func _drop(visual: Node3D, turn: int, momentum: Vector2) -> Dictionary:
	var body := Fallen.new()
	root.add_child(body)
	var push := Vector2.ZERO if turn == 0 else Vector2.from_angle(TAU * turn / 7.0) * 2.4
	body.setup(visual, Transform3D(Basis(Vector3.UP, 0.4), Vector3.ZERO), push, 0.0, _ground,
		func(_at: Vector2) -> bool: return false, func(_at: Vector3) -> void: pass, momentum)
	body.set_process(false)
	var frames := 0
	var spent := 0
	while not body._loose.asleep and frames < 400:
		var began := Time.get_ticks_usec()
		body._process(STEP)
		spent += Time.get_ticks_usec() - began
		frames += 1
	return {"body": body, "seconds": frames * STEP, "cost": float(spent) / frames}

func _drop_animal(species: String, turn: int) -> void:
	var visual := _models.animal_model(species)
	visual.scale = Vector3.ONE * Models.ANIMAL_SCALE[species]
	var fall := _drop(visual, turn, Vector2(0.0, 1.6) if turn % 2 == 1 else Vector2.ZERO)
	var carcass: Carcass = fall.body._loose
	var label := "%s %d on %.2f" % [species, turn, _tilt]
	var up: float = (visual.get_node("Body") as Node3D).global_basis.y.normalized().dot(Vector3(-_tilt, 1.0, 0.0).normalized())
	var worst := 0.0
	for index in carcass._lengths.size():
		var now := carcass._at[carcass._links[index * 2]].distance_to(carcass._at[carcass._links[index * 2 + 1]])
		worst = maxf(worst, absf(now / carcass._lengths[index] - 1.0))
	var deepest := INF
	var highest := -INF
	for part: MeshInstance3D in [visual.get_node("Body").get_child(0)]:
		for vertex: Vector3 in part.mesh.get_faces():
			var at := part.global_transform * vertex
			deepest = minf(deepest, at.y - _ground(Vector2(at.x, at.z)).y)
			highest = maxf(highest, at.y - _ground(Vector2(at.x, at.z)).y)
	if "--verbose" in OS.get_cmdline_user_args():
		print("%s: up %.2f, %.1f s, %.0f us, stretch %.3f, from %.3f to %.3f" % [label, up, fall.seconds, fall.cost, worst, deepest, highest])
	_check(absf(up) < 0.65, "%s lies on its side: %.2f" % [label, up])
	_check(worst < 0.06, "%s keeps its shape: %.3f" % [label, worst])
	_check(deepest > -0.10, "%s stays above the ground: %.3f" % [label, deepest])
	fall.body.free()

func _drop_person(turn: int) -> void:
	var visual := _models.instantiate_model("player", true)
	visual.scale = Avatar.visual_scale({})
	Avatar.apply(visual, {}, "", "rival")
	var fall := _drop(visual, turn, Vector2.ZERO)
	var rig: Skeleton3D = visual.find_children("*", "Skeleton3D", true, false)[0]
	if "--verbose" in OS.get_cmdline_user_args():
		print("person %d: %.1f s, %.0f us" % [turn, fall.seconds, fall.cost])
	for bone: String in ["Head", "Pelvis", "ShinL", "ShinR"]:
		var at := (rig.global_transform * rig.get_bone_global_pose(rig.find_bone(bone))).origin
		var height := at.y - _ground(Vector2(at.x, at.z)).y
		_check(height > -0.05 and height < 0.42, "a person %d on %.2f lies on the ground: %s at %.2f" % [turn, _tilt, bone, height])
	fall.body.free()

## The host names the dead for a moment, even when nothing falls out of them.
func _check_marks() -> void:
	var sim := Sim.new()
	_check(sim.open(1848, "user://ragdoll-%d.json" % Time.get_ticks_usec()).is_empty(), "open a world")
	sim.mark_slain("near", Vector2(3.0, 0.0))
	sim.mark_slain("far", Vector2(300.0, 0.0))
	_check(sim.nearby_slain(Vector2.ZERO) == ["near"], "only those nearby are named")
	sim.clock += Sim.SLAIN_LIFETIME
	_check(sim.nearby_slain(Vector2.ZERO).is_empty(), "the dead are named only for a moment")

func _check_view() -> void:
	for quality: String in ["high", "low"]:
		var view := Scene.instantiate()
		root.add_child(view)
		view.setup(World.new(1848))
		view.set_process(false)
		view.motion.set_process(false)
		view.set_display_preferences(quality, false, "E")
		view.snap_focus(Vector2.ZERO)
		var frame := {"game_time": 0.0, "players": {"hero": {"x": 0.0, "y": 0.0, "health": 100.0, "appearance": {}}}, "bandits": {}, "animals": {}, "drops": {}}
		for index in 30:
			frame.bandits["b%d" % index] = {"x": index % 6 - 2.5, "y": 2.0 + index / 6, "health": 60.0, "held_item": "stone_knife"}
		for _index in 40:
			frame.game_time += 0.16
			view.set_snapshot(frame.duplicate(true), "hero")
			for _step in 4:
				view._process(STEP)
		_check(view._entities.size() >= 31, "the army is in view")
		frame.bandits.clear()
		frame.slain = []
		for index in 30:
			frame.slain.append("b%d" % index)
		frame.players.hero.merge({"health": 0.0, "snow": "fall", "fallen": {"left": 20.0}}, true)
		frame.game_time += 0.16
		view.set_snapshot(frame.duplicate(true), "hero")
		var bodies: Array[Node] = view.motion.get_children().filter(func(child: Node) -> bool: return child is Fallen)
		_check(bodies.size() == 30, "every raider without loot falls on %s: %d" % [quality, bodies.size()])
		_check(bodies.all(func(body: Fallen) -> bool: return body._loose != null), "and is loose")
		_check(view._entities["players:hero"].node.find_children("FallPose", "", true, false).size() == 1, "a wounded hero falls loose on " + quality)
		var worst := 0
		for _step in 100:
			var began := Time.get_ticks_usec()
			for body in bodies:
				if is_instance_valid(body) and not body.is_queued_for_deletion():
					body._process(STEP)
			worst = maxi(worst, Time.get_ticks_usec() - began)
		print("thirty bodies at once on %s: the worst frame takes %.1f ms" % [quality, worst * 0.001])
		frame.players.hero.snow = "crawl"
		frame.game_time += 1.4
		view.set_snapshot(frame.duplicate(true), "hero")
		var pose: Pose = view._entities["players:hero"].node.find_children("FallPose", "", true, false)[0]
		for _step in 200:
			if is_instance_valid(pose) and not pose.is_queued_for_deletion():
				pose._process_modification_with_delta(STEP)
		_check(not is_instance_valid(pose) or pose.is_queued_for_deletion(), "the lying clip takes over")
		view.queue_free()
		await process_frame

func _check(condition: bool, label: String) -> void:
	if not condition:
		_failed = true
		printerr("RAGDOLL_FAILED ", label)
