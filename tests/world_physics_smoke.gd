extends SceneTree

const World = preload("res://scripts/world_system.gd")
const Scene = preload("res://World3D.tscn")
const Fallen = preload("res://scripts/fallen_body_3d.gd")
const Arrow = preload("res://scripts/arrow_flight_3d.gd")
const Remains = preload("res://scripts/tree_remains_3d.gd")
const Trail = preload("res://scripts/actor_trail_3d.gd")
const STEP := 1.0 / 60.0

var view: Node3D
var frame := {}
var _failed := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check_steady_walk()
	await _open()
	_check_turning()
	await _check_melee_hit()
	await _open()
	_check_arrow_and_fall()
	await _open()
	_check_departure()
	_check_respawn_body()
	await _open()
	_check_animal_and_loot()
	_check_tree()
	await _open()
	await _check_reduced_motion()
	if not _failed:
		print("WORLD_PHYSICS_OK steady walk, turning, recoil, arrows, falls, departures, respawns, loot, trees and reduced motion")
	quit(int(_failed))

func _open() -> void:
	if view != null:
		view.queue_free()
		await process_frame
	view = Scene.instantiate()
	root.add_child(view)
	view.setup(World.new(1848))
	view.set_process(false)
	view.set_display_preferences("high", false, "E")
	view.motion.set_process(false)
	view.snap_focus(Vector2.ZERO)
	frame = {
		"game_time": 0.0,
		"players": {
			"hero": {"x": 0.0, "y": 0.0, "health": 100.0, "held_item": "stone_sword", "appearance": {}},
			"rival": {"x": 0.0, "y": 1.4, "health": 100.0, "held_item": "stone_sword", "appearance": {}},
		},
		"bandits": {"thief": {"x": 1.4, "y": 0.0, "health": 60.0, "held_item": "stone_knife", "facing_x": -1.0}},
		"animals": {"pig": {"x": -1.3, "y": 0.0, "species": "pig", "hp": 46.0}},
		"drops": {},
	}
	_sync()
	view.face_target(Vector2(5.0, 0.0))
	_advance(0.6)

func _check_steady_walk() -> void:
	# Residents cover 0.8 of a cell in one server step and 0.2 in the next.
	var trail := Trail.new()
	trail.reset(Vector2.ZERO)
	var server := 0.0
	var at := Vector2.ZERO
	var slowest := INF
	var fastest := 0.0
	var behind := 0.0
	for index in 360:
		if index % 15 == 0:
			server += 0.8 if index % 30 == 0 else 0.2
			trail.push(Vector2(server, 0.0))
		var next := trail.advance(at, STEP, 0.42)
		if index > 90:
			slowest = minf(slowest, at.distance_to(next) / STEP)
			fastest = maxf(fastest, at.distance_to(next) / STEP)
			behind = maxf(behind, server - next.x)
		at = next
	_check(slowest > 1.4 and fastest < 2.6, "a resident walks at a steady pace: %.2f to %.2f" % [slowest, fastest])
	_check(behind < 1.7, "a resident stays close to the server position: %.2f" % behind)
	for _index in 90:
		at = trail.advance(at, STEP, 0.42)
	_check(at.is_equal_approx(Vector2(server, 0.0)) and not trail.moving(), "a resident stops at the server position")

func _check_turning() -> void:
	var node: Node3D = view._entities["players:hero"].node
	_check(absf(angle_difference(node.rotation.y, PI * 0.5)) < 0.01, "the hero finishes the turn toward the target")
	view.face_target(Vector2(0.0, 5.0))
	_advance(STEP)
	_check(node.rotation.y > 0.3 and node.rotation.y < PI * 0.5 - 0.05, "the hero turns through the angles between")
	view.face_target(Vector2(5.0, 0.0))
	_advance(0.6)

func _check_melee_hit() -> void:
	frame.players.hero.swing = true
	frame.bandits.thief.health = 40.0
	_sync()
	var thief: Dictionary = view._entities["bandits:thief"]
	_advance(0.06)
	var offset: Vector3 = thief.visual.global_position - thief.node.global_position
	_check(offset.x > 0.03 and absf(offset.z) < 0.02, "a sword blow pushes the bandit away from the hero")
	_check(thief.animation.current_animation == &"Hit", "a sword blow plays the hit clip at once")
	var rig: Skeleton3D = thief.visual.find_children("*", "Skeleton3D", true, false)[0]
	_check(thief.visual.find_children("EquippedItem", "", true, false).size() == 1, "the bandit holds a weapon")
	var motion: SkeletonModifier3D = thief.body_motion
	var flinch := 0.0
	for _index in 12:
		motion._advance(STEP)
		flinch = maxf(flinch, motion._flinch.length())
	_check(flinch > 0.15, "the torso recoils from the blow")
	var chest := rig.find_bone("Chest")
	var clip_pose := rig.get_bone_pose_rotation(chest)
	motion._process_modification_with_delta(STEP)
	_check(not clip_pose.is_equal_approx(rig.get_bone_pose_rotation(chest)), "the recoil changes the rendered pose")
	_advance(1.5)
	_check(thief.stagger.is_zero_approx() and Vector2(thief.visual.position.x, thief.visual.position.z).is_zero_approx(),
		"the bandit returns to the server position")
	await process_frame

func _check_arrow_and_fall() -> void:
	frame.players.hero.held_item = "bow"
	_sync()
	frame.bandits.thief.x = 6.0
	for _index in 3:
		_sync()
		_advance(0.2)
	view.face_target(Vector2(6.0, 0.0))
	_advance(0.6)
	frame.players.hero.swing = true
	frame.bandits.thief.health = 44.0
	_sync()
	var thief: Dictionary = view._entities["bandits:thief"]
	_check(_children(Arrow).size() == 1, "a bow shot launches one arrow")
	_advance(0.1)
	_check(thief.stagger.is_zero_approx() and thief.animation.current_animation != &"Hit", "the bandit reacts when the arrow arrives")
	_advance(0.35)
	_check(thief.animation.current_animation == &"Hit", "the arrow wound plays the hit clip")
	frame.players.hero.swing = false
	_sync()
	frame.players.hero.swing = true
	frame.bandits.clear()
	frame.drops.loot = {"x": 6.0, "y": 0.0, "item": "wood", "qty": 1, "group": "thief"}
	_sync()
	_check(not view._entities.has("bandits:thief"), "a defeated bandit cannot be targeted")
	var bodies := _children(Fallen)
	_check(bodies.size() == 1, "a defeated bandit leaves a body")
	if bodies.is_empty():
		return
	var body: Node3D = bodies[0]
	var start := body.position.x
	_advance(1.4)
	_check(body.position.x > start + 0.1, "the body slides away from the shot")
	_check(is_equal_approx(body.position.y, view._ground(Vector2(body.position.x, body.position.z)).y), "the body rests on the ground")
	var rig: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	for bone: String in ["Head", "Pelvis", "ShinL", "ShinR"]:
		var height := (rig.global_transform * rig.get_bone_global_pose(rig.find_bone(bone))).origin.y - body.position.y
		_check(height > -0.03 and height < 0.42, "the loose body lies on the ground: %s at %.2f" % [bone, height])
	_advance(Fallen.LIE_SECONDS + Fallen.SINK_SECONDS)
	_check(body.is_queued_for_deletion(), "the body disappears after its timer")

func _check_departure() -> void:
	frame.bandits.clear()
	_sync()
	_check(_children(Fallen).is_empty(), "a bandit who leaves does not fall")

func _check_respawn_body() -> void:
	var model: Node3D = view._entities["players:rival"].visual
	frame.players.rival.merge({"x": 0.0, "y": 9.0, "health": 100.0, "respawns": 1}, true)
	_sync()
	var bodies := _children(Fallen)
	_check(bodies.size() == 1 and absf(bodies[0].position.z - 1.4) < 0.01, "a defeated player leaves a body where they fell")
	_check(view._entities["players:rival"].visual == model and absf(view._entities["players:rival"].node.position.z - 9.0) < 0.01,
		"the player respawns with the same model")

func _check_animal_and_loot() -> void:
	view.face_target(Vector2(-5.0, 0.0))
	frame.players.hero.swing = true
	frame.animals.clear()
	frame.drops.meat = {"x": -1.3, "y": 0.0, "item": "raw_meat", "qty": 2, "group": "pig"}
	_sync()
	var bodies := _children(Fallen)
	_check(bodies.size() == 1, "a hunted pig leaves a body")
	var loot: Node3D = view._entities["drops:meat"].visual
	var lifted := loot.position.y
	_advance(1.6)
	_advance(1.6)
	var trunk: Node3D = bodies[0]._visual.get_node("Body")
	_check(absf(trunk.global_basis.y.normalized().y) < 0.6, "the pig ends on its side: %.2f" % trunk.global_basis.y.normalized().y)
	_check(loot.position.y < lifted - 0.3 and view.motion._tosses.is_empty(), "loot falls and comes to rest")
	view.set_snapshot(frame.duplicate(true), "hero")
	_check(view.motion._tosses.is_empty(), "resting loot is not thrown again")

func _check_tree() -> void:
	var remains := Remains.new()
	var landings: Array[Vector3] = []
	remains.landed.connect(func(base: Vector3, _along: Vector3) -> void: landings.append(base))
	remains.setup(Node3D.new(), Node3D.new(), 0.0, false)
	var tree: Node3D = remains.get_node("FallingTree")
	remains._process(Remains.FALL_SECONDS * 0.4)
	var early := tree.rotation.z
	remains._process(Remains.FALL_SECONDS * 0.4)
	_check(tree.rotation.z > early * 2.5, "the tree falls faster as it leans")
	remains._process(Remains.FALL_SECONDS * 0.25)
	remains._process(0.1)
	_check(landings.size() == 1 and tree.rotation.z < PI * 0.5 - 0.005, "the trunk hits the ground once and springs back")
	remains._process(1.0)
	_check(is_equal_approx(tree.rotation.z, PI * 0.5), "the trunk settles flat")
	remains.free()

func _check_reduced_motion() -> void:
	view.set_display_preferences("high", true, "E")
	frame.players.hero.held_item = "bow"
	frame.players.hero.swing = true
	frame.bandits.clear()
	frame.drops.loot = {"x": 1.4, "y": 0.0, "item": "wood", "qty": 1, "group": "thief"}
	view.face_target(Vector2(0.0, 5.0))
	_sync()
	_check(is_zero_approx(view._entities["players:hero"].node.rotation.y), "reduced motion turns at once")
	_check(_children(Fallen).is_empty() and _children(Arrow).is_empty() and view.motion._tosses.is_empty(),
		"reduced motion adds no bodies, arrows or thrown items")
	_check(not view._entities["players:hero"].body_motion.active, "reduced motion keeps the plain clips")
	await process_frame

func _sync() -> void:
	frame.game_time += 0.16
	view.set_snapshot(frame.duplicate(true), "hero")

func _advance(seconds: float) -> void:
	for _index in roundi(seconds / STEP):
		for entity: Dictionary in view._entities.values():
			if entity.group in view.ACTORS:
				view._move_actor(entity, STEP)
		view.motion._process(STEP)
		for child in view.motion.get_children():
			if child != view.motion.ground_fx and not child.is_queued_for_deletion():
				child._process(STEP)

func _children(type: Script) -> Array[Node]:
	return view.motion.get_children().filter(func(child: Node) -> bool:
		return child.get_script() == type and not child.is_queued_for_deletion())

func _check(condition: bool, label: String) -> void:
	if not condition:
		_failed = true
		printerr("WORLD_PHYSICS_FAILED ", label)
