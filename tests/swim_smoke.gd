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
	var bounds: Rect2i = sim.world.map_bounds()
	var crossing := find_crossing(bounds.grow(-2))
	if not check(not crossing.is_empty(), "find a natural crossing from one bank to another"):
		return
	var start := Vector2(crossing[0])
	var direction := Vector2(crossing[1])
	var player: Dictionary = sim.data.players[owner]
	player.x = start.x
	player.y = start.y
	var water := start + direction
	if not check(not sim.can_move(water) and sim.can_move(water, true)
			and not sim.can_move(Vector2(bounds.end), true),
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
	if not check_crawl(actor, rig):
		return

	sim.input_for(1, Vector2.ZERO, false, false)
	player.hygiene = 0.0
	var bathing_health := float(player.health)
	sim.advance(0.32)
	view.set_snapshot(snapshot(), owner)
	view._move_actor(actor, 0.40)
	animation.advance(0.23)
	if not check(animation.current_animation == SwimMotion.TREAD and sim.world.is_swimmable(Vector2i(Sim.position(player).round())),
			"stopping in water changes to treading water"):
		return
	if not check_head_above_water(actor, rig):
		return
	sim.advance(0.50)
	var bathing: Dictionary = snapshot().players[owner]
	if not check(bathing.swimming and float(bathing.hygiene) > 0.0 and is_equal_approx(float(bathing.health), bathing_health),
			"treading water restores hygiene from zero without taking hygiene damage"):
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
	# Let the displayed player complete the buffered travel to the bank.
	view._move_actor(actor, float(actor.travel_length))
	if not check(animation.current_animation in [&"Walk", &"Run"], "restore walking after reaching the rendered bank"):
		return
	view._move_actor(actor, 0.90)
	if not check(animation.current_animation == &"Idle" and absf(actor.visual.position.y) < 0.01
			and absf(actor.visual.rotation.x) < 0.01, "restore the standing pose on land"):
		return
	if not check_survival_on_land(player):
		return
	print("SWIM_OK crossing, swimming animation, bathing, needs damage and respawn")
	quit(0)

func check_survival_on_land(player: Dictionary) -> bool:
	sim.input_for(1, Vector2.ZERO, false, false)
	sim.advance(1.0)
	var healthy: Dictionary = snapshot().players[owner]
	if not check(not healthy.swimming and float(healthy.satiety) > 0.0 and float(healthy.satiety) < 100.0,
			"satiety decays and replicates to the client"):
		return false

	player.hygiene = 0.0
	var health := float(player.health)
	sim.advance(1.0)
	if not check(is_equal_approx(float(player.health), health - 1.0), "zero hygiene damages a fed player on land"):
		return false

	player.hygiene = 100.0
	player.satiety = 0.0
	health = float(player.health)
	sim.advance(1.0)
	if not check(is_equal_approx(float(player.health), health - 1.0), "zero satiety damages a clean player on land"):
		return false

	player.hygiene = 0.0
	health = float(player.health)
	sim.advance(1.0)
	if not check(is_equal_approx(float(player.health), health - 2.0), "hygiene and satiety damage add together"):
		return false

	player.health = 0.5
	var respawns := int(player.respawns)
	sim.advance(1.0)
	return check(int(player.respawns) == respawns + 1 and float(player.health) == 100.0
		and float(player.hygiene) > 0.0 and float(player.satiety) > 0.0, "needs damage uses normal respawn and restores both needs")

func find_crossing(bounds: Rect2i) -> Array[Vector2i]:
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

# Through one cycle each hand must reach ahead of the head, pull under water and come back over it.
func check_crawl(actor: Dictionary, rig: Skeleton3D) -> bool:
	var animation: AnimationPlayer = actor.animation
	var kept := animation.current_animation_position
	# Skip the dive-in and measure the settled pose.
	view._update_swimming_pose(actor, true, true, 1.0, true)
	for side: String in ["R", "L"]:
		var ahead := -INF
		var low := INF
		var high := -INF
		for step in 28:
			animation.seek(SwimMotion.SWIM_SECONDS * step / 28.0, true)
			var hand := rig.to_global(rig.get_bone_global_pose(rig.find_bone("Palm" + side)).origin)
			var head := rig.to_global(rig.get_bone_global_pose(rig.find_bone("Head")).origin)
			ahead = maxf(ahead, (hand - head).dot(actor.node.global_basis.z))
			low = minf(low, hand.y)
			high = maxf(high, hand.y)
		if not check(ahead > 0.1 and low < World.WATER_SURFACE_Y - 0.1 and high > World.WATER_SURFACE_Y + 0.03,
				"arm %s swims a full crawl stroke: ahead %.2f, low %.2f, high %.2f" % [side, ahead, low, high]):
			return false
	animation.seek(kept, true)
	return check(view.motion.wake.rings.size() == view.motion.WaterWake.CAPACITY, "the wake fits the water shader")

func check_head_above_water(actor: Dictionary, rig: Skeleton3D) -> bool:
	var head := rig.to_global(rig.get_bone_global_pose(rig.find_bone("Head")).origin)
	return check(head.y > World.WATER_SURFACE_Y and actor.visual.global_position.y < World.WATER_SURFACE_Y,
		"the head stays above the surface while the character is partly submerged")

func check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("SWIM_FAILED ", label)
		quit(1)
	return condition
