extends SceneTree

const World = preload("res://scripts/world_system.gd")
const Scene = preload("res://World3D.tscn")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const SwimMotion = preload("res://scripts/swim_motion_3d.gd")
const DRY := Vector2(0.08, 3.0)
const SHALLOW := Vector2(1.05, 3.0)
const DEEP := Vector2(45.0, 3.0)
const FRAME := 1.0 / 60.0

class Coast extends World:
	func _generate_chunk(chunk: Vector2i) -> Dictionary:
		var tiles := PackedByteArray()
		var resources := PackedByteArray()
		tiles.resize(CHUNK_SIZE * CHUNK_SIZE)
		resources.resize(tiles.size())
		var origin := chunk * CHUNK_SIZE
		for z in CHUNK_SIZE:
			for x in CHUNK_SIZE:
				tiles[z * CHUNK_SIZE + x] = Tile.WATER if origin.x + x >= 1 else Tile.HILL
		return {"terrain": tiles, "resources": resources}

var _view: Node3D
var _world := Coast.new(1848)
var _owner := "hero"
var _ok := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await _verify_transition(false)
	await _verify_transition(true)
	await _verify_shore_swing()
	if _ok:
		print("SHORE_TRANSITION_OK grounded crossings, camera, held item, combat bar, reduced motion, deep-water snaps and shore swing")
	quit(0 if _ok else 1)

func _start_view(at: Vector2, reduced := false) -> bool:
	_view = Scene.instantiate()
	if not _view.has_method("setup"):
		_view.free()
		_check(false, "The World3D controller must load")
		return false
	root.add_child(_view)
	_view.setup(_world)
	_view.set_process(false)
	_view.set_display_preferences("high", reduced, "E")
	_view.snap_focus(at)
	return true

func _verify_transition(reduced: bool) -> void:
	if not _start_view(DRY, reduced):
		return
	_snapshot(DRY, false, 0.0)
	_view.follow_player()
	_view._process(FRAME)
	var actor := _actor()
	var node: Node3D = actor.node
	var visual: Node3D = actor.visual
	var bar: Sprite3D = actor.combat_bar
	var animation: AnimationPlayer = actor.animation
	_check(not _world.is_swimmable(Vector2i(DRY.round())) and _world.is_swimmable(Vector2i(SHALLOW.round())),
		"The fixture crosses the original grid's shoreline")
	_check(_view._ground(DRY).y > World.WATER_SURFACE_Y + 0.2 and is_equal_approx(_view._ground(SHALLOW).y, World.WATER_SURFACE_Y),
		"The render fixture has a dry hill and a water surface")
	var start := node.global_position
	var start_bar := bar.global_position.y
	var start_camera: float = _view.camera.position.y

	_snapshot(SHALLOW, true, 0.16)
	_check(node.global_position.distance_to(start) < 0.005 and absf(bar.global_position.y - start_bar) < 0.03,
		"Entering snapshot keeps the actor and combat bar on the rendered dry bank")
	_check(_held(visual) == "axe", "The held axe stays visible while the rendered actor is still on land")
	_view._process(FRAME)
	_check(node.position.x < 0.5 and animation.current_animation != SwimMotion.SWIM
		and absf(visual.rotation.x) < 0.1, "An early entering frame moves on land with a walking pose")
	_check(absf(_view.camera.position.y - start_camera) < 0.08, "Camera follows the early entering frame without jumping to water")
	print("SHORE_ENTRY reduced=", reduced, " x=", node.position.x, " actor_dy=", node.global_position.y - start.y,
		" camera_dy=", _view.camera.position.y - start_camera, " bar_dy=", bar.global_position.y - start_bar)

	_verify_crossing_steps(actor, 12, reduced, "Entering")
	_check(absf(node.position.x - SHALLOW.x) < 0.005 and animation.current_animation == SwimMotion.SWIM,
		"The swimming stroke takes over when the rendered actor reaches water")
	_check(_held(visual).is_empty(), "A visible swimmer puts the axe away")
	_view._process(0.8)
	_check(animation.current_animation == SwimMotion.TREAD, "Stopping in water uses the treading pose")
	var afloat := node.global_position
	var afloat_bar := bar.global_position.y
	var afloat_camera: float = _view.camera.position.y

	_snapshot(DRY, false, 1.16)
	_check(node.global_position.distance_to(afloat) < 0.005 and absf(bar.global_position.y - afloat_bar) < 0.03,
		"Leaving snapshot keeps the actor and combat bar at the rendered water surface")
	_check(_held(visual).is_empty(), "The held axe does not reappear while the rendered actor is still in water")
	_view._process(FRAME)
	_check(node.position.x > 0.5 and animation.current_animation == SwimMotion.SWIM,
		"An early leaving frame stays in the swimming stroke")
	_check(absf(_view.camera.position.y - afloat_camera) < 0.08, "Camera does not jump to the bank before the actor leaves water")
	print("SHORE_EXIT reduced=", reduced, " x=", node.position.x, " actor_dy=", node.global_position.y - afloat.y,
		" camera_dy=", _view.camera.position.y - afloat_camera, " bar_dy=", bar.global_position.y - afloat_bar)
	_verify_crossing_steps(actor, 22, reduced, "Leaving")
	_view._process(0.9)
	_check(absf(node.position.x - DRY.x) < 0.005 and animation.current_animation == &"Idle"
		and absf(visual.rotation.x) < 0.01 and absf(visual.position.y) < 0.01 and _held(visual) == "axe",
		"Reaching dry land restores standing pose and held axe")

	_check(not is_equal_approx(_view._ground(DEEP).y, World.WATER_SURFACE_Y), "The deep relocation starts outside the loaded view")
	_snapshot(DEEP, true, 2.6)
	_check(absf(node.position.x - DEEP.x) < 0.005, "A distant relocation snaps without crossing intervening land")
	_check(absf(_view.camera.position.y - afloat_camera) < 0.05, "The deep-water relocation camera starts at the waterline")
	_verify_afloat(actor, "After relocation")
	_view._process(FRAME)
	if reduced:
		var pose_y := visual.global_position.y
		_snapshot(DEEP, true, 2.87)
		_view._process(FRAME)
		_check(is_equal_approx(visual.global_position.y, pose_y), "Reduced motion disables periodic swimming bob")
	_snapshot(DRY, false, 3.2)
	_view._process(FRAME)
	_check(absf(node.position.x - DRY.x) < 0.005 and absf(visual.rotation.x) < 0.01
		and absf(visual.position.y) < 0.01 and _held(visual) == "axe", "Dry relocation restores the standing pose immediately")

	_snapshot(SHALLOW, true, 3.3, 1)
	_check(absf(node.position.x - SHALLOW.x) < 0.005, "A nearby respawn also skips interpolation")
	_verify_afloat(actor, "After a nearby respawn")
	_view.set_snapshot({"game_time": 3.4, "players": {}}, _owner)
	_snapshot(DEEP, true, 3.6, 1)
	_verify_afloat(_actor(), "On first appearance")
	_view.queue_free()
	await process_frame

func _verify_shore_swing() -> void:
	if not _start_view(SHALLOW):
		return
	_snapshot(SHALLOW, true, 0.0)
	var actor := _actor()
	var node: Node3D = actor.node
	var animation: AnimationPlayer = actor.animation
	var visual: Node3D = actor.visual

	_snapshot(DRY, false, 0.16, 0, true, "stone_sword")
	_check(animation.current_animation != &"Attack" and _held(visual).is_empty(),
		"The accepted sword swing does not play on the last rendered water frame")
	_view._process(FRAME)
	_check(animation.current_animation == SwimMotion.SWIM and _held(visual).is_empty(),
		"The avatar keeps swimming and the sword stays hidden while crossing the water")
	for _index in range(2, 14):
		_view._process(FRAME)
		if not is_equal_approx(node.position.y, World.WATER_SURFACE_Y) \
				or not _world.is_swimmable(Vector2i(roundi(node.position.x), roundi(node.position.z))):
			break
		_check(animation.current_animation == SwimMotion.SWIM and _held(visual).is_empty(),
			"The pending strike never replaces the swim animation before the dry frame")
	_check(animation.current_animation == &"Attack" and _held(visual) == "stone_sword",
		"The first rendered frame on the dry bank starts the accepted sword swing with the sword visible")

	if animation.current_animation == &"Attack":
		animation.advance(0.04)
		var animation_position := animation.current_animation_position
		_snapshot(DRY, false, 0.32, 0, true, "stone_sword")
		_view._process(FRAME)
		_check(animation.current_animation == &"Attack" and animation_position > 0.0
			and animation.current_animation_position >= animation_position,
			"A repeated snapshot does not restart the attack")
		animation.advance(1.0)
		_view._process(FRAME)
		_snapshot(DRY, false, 0.48, 0, true, "stone_sword")
		_view._process(FRAME)
		_check(animation.current_animation != &"Attack", "The completed attack is not replayed by the same swing flag")

	_snapshot(SHALLOW, true, 0.64, 1)
	_snapshot(DRY, false, 0.80, 1, true, "stone_sword")
	_view._process(FRAME)
	_snapshot(DRY, false, 1.19, 1, false, "stone_sword")
	_view._process(0.18)
	_check(animation.current_animation == &"Attack" and _held(visual) == "stone_sword",
		"The accepted sword swing still plays if a later dry snapshot clears the flag before the render reaches land")

	_snapshot(SHALLOW, true, 1.32, 2)
	_snapshot(DRY, false, 1.48, 2, true, "stone_sword")
	_view._process(FRAME)
	_snapshot(SHALLOW, true, 1.53, 2)
	_view._process(0.16)
	_snapshot(DRY, false, 1.67, 2)
	_view._process(0.20)
	_check(animation.current_animation != &"Attack", "Re-entering water cancels an unplayed sword swing")

	_snapshot(SHALLOW, true, 2.00, 3)
	_snapshot(DRY, false, 2.16, 3, true, "stone_sword")
	_view._process(FRAME)
	_snapshot(DRY, false, 2.19, 4, true, "stone_sword")
	_view._process(FRAME)
	_snapshot(DRY, false, 2.25, 4, true, "stone_sword")
	_view._process(FRAME)
	_check(animation.current_animation != &"Attack", "A nearby respawn clears the pending swing and ignores its stale flag")
	_view.queue_free()
	await process_frame

func _verify_crossing_steps(actor: Dictionary, steps: int, reduced: bool, label: String) -> void:
	var node: Node3D = actor.node
	var visual: Node3D = actor.visual
	var bar: Sprite3D = actor.combat_bar
	var max_camera_step := 0.0
	var max_root_step := 0.0
	var max_pose_step := 0.0
	var max_bar_step := 0.0
	for _index in steps:
		var previous_camera: float = _view.camera.position.y
		var previous_root := node.global_position.y
		var previous_pose := visual.global_position.y
		var previous_bar := bar.global_position.y
		_view._process(FRAME)
		max_camera_step = maxf(max_camera_step, absf(_view.camera.position.y - previous_camera))
		max_root_step = maxf(max_root_step, absf(node.global_position.y - previous_root))
		max_pose_step = maxf(max_pose_step, absf(visual.global_position.y - previous_pose))
		max_bar_step = maxf(max_bar_step, absf(bar.global_position.y - previous_bar))
	_check(max_camera_step < 0.11 and max_root_step < 0.11, label + " camera and actor root follow the slope each frame")
	if not reduced:
		_check(max_pose_step < 0.16 and max_bar_step < 0.19, label + " rig and combat bar transition in small vertical steps")

func _snapshot(at: Vector2, swimming: bool, game_time: float, respawns := 0, swing := false, held_item := "axe") -> void:
	_view.set_snapshot({"game_time": game_time, "players": {_owner: {
		"x": at.x, "y": at.y, "swimming": swimming, "held_item": held_item, "respawns": respawns, "swing": swing,
		"health": 75.0, "combat_until": game_time + 1.0, "name": "Shore",
		"facing_x": 1.0,
	}}}, _owner)

func _actor() -> Dictionary:
	return _view._entities["players:" + _owner]

func _held(visual: Node3D) -> String:
	return str(visual.get_meta(Avatar.HELD_META, ""))

func _verify_afloat(actor: Dictionary, label: String) -> void:
	var visual: Node3D = actor.visual
	var animation: AnimationPlayer = actor.animation
	_check(animation.current_animation == SwimMotion.TREAD and _held(visual).is_empty(),
		label + " starts directly in treading water without a held item")
	var rig := visual.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	animation.advance(0.23)
	var head := rig.to_global(rig.get_bone_global_pose(rig.find_bone("Head")).origin)
	_check(visual.global_position.y < World.WATER_SURFACE_Y and head.y > World.WATER_SURFACE_Y,
		label + " keeps the rig submerged and the head above water")

func _check(condition: bool, label: String) -> void:
	if not condition:
		_ok = false
		printerr("SHORE_TRANSITION_FAILED ", label)
