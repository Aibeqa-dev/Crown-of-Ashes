extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const World = preload("res://scripts/world_system.gd")
const Scene = preload("res://World3D.tscn")
const SwimMotion = preload("res://scripts/swim_motion_3d.gd")
const STEP := 0.05

var sim: RefCounted
var owner: String
var view: Node3D

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	sim = Sim.new()
	if not check(sim.open(1848, "user://swim-smoke-%d.json" % Time.get_ticks_usec()).is_empty(), "start a fresh world"):
		return
	owner = sim.login(1, "swim-check", "Пловец")
	var crossing := find_crossing()
	if not check(not crossing.is_empty(), "find a natural crossing from one bank to another"):
		return
	var start := Vector2(crossing[0])
	var direction := Vector2(crossing[1])
	var player: Dictionary = sim.data.players[owner]
	player.x = start.x
	player.y = start.y
	var water := start + direction
	if not check(not sim.can_move(water) and sim.can_move(water, true)
			and not sim.can_move(Vector2(World.COMPACT_BOUNDS.end), true),
			"players can swim while land units and the world boundary remain blocked"):
		return

	view = Scene.instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_process(false)
	view.snap_focus(start)
	var dry := snapshot()
	view.set_snapshot(dry, owner)
	for tick in range(8):
		move(direction)
		if sim.world.is_swimmable(Vector2i(Sim.position(player).round())):
			break
	var swimming := snapshot()
	if not check(swimming.players[owner].swimming and not swimming.players[owner].running
			and not swimming.players[owner].block, "the server sends swimming instead of running or blocking"):
		return
	var before := Sim.position(player)
	move(direction)
	if not check(is_equal_approx(Sim.position(player).distance_to(before), World.SWIM_SPEED * STEP),
			"sprint input cannot increase swimming speed"):
		return

	view.set_snapshot(snapshot(), owner)
	var actor: Dictionary = view._entities["players:" + owner]
	view._move_actor(actor, 0.20)
	var animation: AnimationPlayer = actor.animation
	var rig: Skeleton3D = actor.visual.find_children("*", "Skeleton3D", true, false)[0]
	if not check(animation.current_animation == SwimMotion.SWIM
			and animation.get_animation(SwimMotion.SWIM).loop_mode == Animation.LOOP_LINEAR,
			"the replicated swimmer plays a looping swimming stroke"):
		return
	animation.advance(0.12)
	var arm := rig.find_bone("ArmR")
	var thigh := rig.find_bone("ThighL")
	var arm_before := rig.get_bone_pose_rotation(arm)
	var leg_before := rig.get_bone_pose_rotation(thigh)
	animation.advance(0.26)
	if not check(not arm_before.is_equal_approx(rig.get_bone_pose_rotation(arm))
			and not leg_before.is_equal_approx(rig.get_bone_pose_rotation(thigh)),
			"swimming actually moves the arm and leg bones"):
		return
	if not check_head_above_water(actor, rig):
		return

	sim.input_for(1, Vector2.ZERO, false, false)
	sim.advance(0.32)
	view.set_snapshot(snapshot(), owner)
	view._move_actor(actor, 0.40)
	animation.advance(0.23)
	if not check(animation.current_animation == SwimMotion.TREAD and sim.world.is_swimmable(Vector2i(Sim.position(player).round())),
			"stopping in water changes to treading water"):
		return
	if not check_head_above_water(actor, rig):
		return

	for tick in range(100):
		move(direction)
		if not sim.world.is_swimmable(Vector2i(Sim.position(player).round())):
			break
	if not check(not snapshot().players[owner].swimming and Sim.position(player).distance_to(start) > 2.0,
			"reach the opposite bank through the river or pond"):
		return
	var land := snapshot()
	land.players[owner].running = false
	view.set_snapshot(land, owner)
	view._move_actor(actor, 0.12)
	if not check(animation.current_animation == &"Walk", "restore walking after leaving the water"):
		return
	view._move_actor(actor, 0.90)
	if not check(animation.current_animation == &"Idle" and absf(actor.visual.position.y) < 0.01
			and absf(actor.visual.rotation.x) < 0.01, "restore the standing pose on land"):
		return
	print("SWIM_OK water entry, crossing, server state, stroke and treading bones, floating height, shore recovery")
	quit(0)

func find_crossing() -> Array[Vector2i]:
	var bounds := World.COMPACT_BOUNDS.grow(-2)
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			if not sim.world.is_walkable(cell):
				continue
			for direction: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
				for distance in range(1, 8):
					var tile := cell + direction * distance
					if sim.world.is_swimmable(tile):
						continue
					if distance >= 3 and sim.world.is_walkable(tile):
						return [cell, direction]
					break
	return []

func move(direction: Vector2) -> void:
	sim.input_for(1, direction, true, false)
	sim.advance(STEP)

func snapshot() -> Dictionary:
	sim.refresh_spatial()
	return sim.snapshot(owner).duplicate(true)

func check_head_above_water(actor: Dictionary, rig: Skeleton3D) -> bool:
	var head := rig.to_global(rig.get_bone_global_pose(rig.find_bone("Head")).origin)
	return check(head.y > World.WATER_SURFACE_Y and actor.visual.position.y < World.WATER_SURFACE_Y,
		"the head stays above the surface while the character is partly submerged")

func check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("SWIM_FAILED ", label)
		quit(1)
	return condition
