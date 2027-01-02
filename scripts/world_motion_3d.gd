extends Node3D
## Reads changes between snapshots and shows them as motion: inertia, blows, arrows, falls and thrown items.
## The server still decides positions, hits and loot. Nothing here is sent back or saved.

const CharacterMotion = preload("res://scripts/character_motion_3d.gd")
const CrouchPose = preload("res://scripts/crouch_pose_3d.gd")
const FallenBody = preload("res://scripts/fallen_body_3d.gd")
const FallPose = preload("res://scripts/fall_pose_3d.gd")
const Arrow = preload("res://scripts/arrow_flight_3d.gd")
const GroundFx = preload("res://scripts/ground_fx_3d.gd")
const ItemToss = preload("res://scripts/item_toss_3d.gd")
const Motion = preload("res://scripts/asset_motion_3d.gd")
const WaterWake = preload("res://scripts/water_wake_3d.gd")
const SnowTracks = preload("res://scripts/snow_tracks_3d.gd")
const SnowDrifts = preload("res://scripts/snow_drifts_3d.gd")
const RiverIce = preload("res://scripts/river_ice.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const World = preload("res://scripts/world_system.gd")

const HUMANOIDS := ["players", "npcs", "bandits"]
const FIGHTERS := ["players", "npcs", "bandits", "animals"]
const MELEE_RANGE := 2.6
const BOW_RANGE := Items.BOW_REACH + 1.0
const BOW_AIM_DOT := 0.80
const CHEST_HEIGHT := 0.55
const MAX_BODIES := 20
const MAX_BODIES_LOW := 12
# Of an army only the nearest raiders sway, breathe and have clothes that swing. In a crowd nobody can tell.
const DETAILED_RAIDERS := 24
const CROWD_SECONDS := 0.5
const TURN_RATE := {"players": 17.0, "npcs": 9.0, "bandits": 11.0, "animals": 7.0}
const ENGINE_TURN := 3.0
const STAGGER_STIFFNESS := 120.0
const STAGGER_DAMPING := 15.0
const GAZE_RANGE := 5.0
# Ground covered per second by the feet of each clip at normal speed, in world units.
const CLIP_PACE := {&"Walk": 0.62, &"guard/Walk": 0.62, &"Carry": 0.59, &"Run": 1.75}
# Above this pace a walk would have to skate, so the legs switch to a jog.
const JOG_PACE := 1.7
const ANIMAL_PACE := {&"Walk": 0.62, &"Run": 1.45}
const LONG_LEGGED_PACE := {"wolf": {&"Walk": 0.68, &"Run": 2.6}, "deer": {&"Walk": 0.66, &"Run": 3.0}, "bear": {&"Walk": 0.67, &"Run": 2.9}}
const MAX_STRIDE := 1.35
const MAX_CADENCE := 2.3
const GREETING_RANGE := 3.0
const GREETING_PAUSE := 45.0
const DUST_COLORS := {
	"plain": Color("8c7c58a0"), "forest": Color("6f6142a0"), "swamp": Color("5a563ca0"),
	"hill": Color("877b61a0"), "mountain": Color("858179a0"),
}

## Rain and snow on the ground, from 0 to 1.
var climate := Vector2.ZERO
## Where the wind blows, as long as it is strong. Map axes.
var wind := Vector2.ZERO
var ground_fx := GroundFx.new()
var wake := WaterWake.new()
var tracks := SnowTracks.new()
var drifts := SnowDrifts.new()
var ice := RiverIce.new()

var _world: RefCounted
## Where feet stand. In a puddle this is the bottom, not the surface that _ground gives.
var footing: Callable
var _ground: Callable
var _occupied: Dictionary = {}
## Places of the tar that an arrow has lit, with the time when it catches fire.
var lit_tar: Dictionary[Vector2, float] = {}
var flat: Dictionary[Vector2i, bool] = {}
var _now := 0.0
var _reduced := false
var _low := false
var _crowd_in := 0.0
var _bodies: Array[Node3D] = []
var _tosses: Array[ItemToss] = []
var _rng := RandomNumberGenerator.new()

func setup(world: RefCounted, ground: Callable) -> void:
	name = "WorldMotion"
	_world = world
	_ground = ground
	footing = ground
	ice.setup(world)
	add_child(ground_fx)

func preferences(low: bool, reduced: bool, entities: Dictionary) -> void:
	_low = low
	_reduced = reduced
	if low or reduced:
		ground_fx.clear()
		wake.clear()
	if reduced:
		for toss in _tosses:
			toss.finish()
		_tosses.clear()
		for child in get_children():
			if child != ground_fx:
				child.hide()
				child.queue_free()
		_bodies.clear()
	for entity: Dictionary in entities.values():
		var body: CharacterMotion = entity.get("body_motion")
		if body != null:
			entity.plain = false
			body.enable(_detailed())
			body.settle()
		if reduced and entity.has("stagger"):
			entity.stagger = Vector2.ZERO
			entity.stagger_speed = Vector2.ZERO
			_place_stagger(entity)

func _detailed() -> bool:
	return not _low and not _reduced

## Gives the detailed movement to the raiders nearest to the middle of the picture. The rest are the crowd of a battle.
func share_detail(center: Vector2, delta: float, entities: Dictionary) -> void:
	_crowd_in -= delta
	if _crowd_in > 0.0:
		return
	_crowd_in = CROWD_SECONDS
	var raiders: Array[Array] = []
	for entity: Dictionary in entities.values():
		if entity.group == "bandits" and entity.has("body_motion"):
			var at: Vector3 = entity.node.position
			raiders.append([Vector2(at.x, at.z).distance_squared_to(center), entity])
	raiders.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for index in raiders.size():
		var entity: Dictionary = raiders[index][1]
		var plain := index >= DETAILED_RAIDERS
		entity.crowd = plain
		if not plain:
			keep_pace(entity)
		if _detailed() and entity.get("plain", false) != plain:
			entity.plain = plain
			entity.body_motion.enable(not plain)

## Moves the clips of a raider in the crowd only now and then, by all the time that has passed since.
func slow_pace(entity: Dictionary, waited: float) -> void:
	var animation: AnimationPlayer = entity.animation
	if not is_instance_valid(animation):
		return
	var held := Avatar.held_node(entity.visual)
	if not entity.get("slowed", false):
		entity.slowed = true
		animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		if held != null:
			held.set_process(false)
	animation.advance(waited)
	if held != null:
		held.follow(waited)

## Lets the clips run by themselves again.
func keep_pace(entity: Dictionary) -> void:
	if not entity.get("slowed", false):
		return
	entity.slowed = false
	entity.waited = 0.0
	var animation: AnimationPlayer = entity.animation
	if is_instance_valid(animation):
		animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	var held := Avatar.held_node(entity.visual)
	if held != null:
		held.set_process(true)

## Prepares a new actor. Different phases keep a group from breathing in step.
func install(entity: Dictionary) -> void:
	var seed_value: int = str(entity.id).hash()
	entity.heading = entity.node.rotation.y
	entity.last_yaw = entity.heading
	entity.last_point = entity.node.position
	entity.velocity = Vector2.ZERO
	entity.acceleration = Vector2.ZERO
	entity.stagger = Vector2.ZERO
	entity.stagger_speed = Vector2.ZERO
	entity.tempo = 0.9 + float(posmod(seed_value >> 4, 100)) * 0.002
	entity.step_phase = 0
	entity.turn = posmod(seed_value, 64)
	entity.gaze_in = _rng.randf_range(0.1, 0.8)
	entity.gesture_in = _rng.randf_range(4.0, 20.0)
	entity.greet_in = 0.0
	var animation: AnimationPlayer = entity.animation
	if is_instance_valid(animation) and not animation.current_animation.is_empty():
		animation.seek(float(posmod(seed_value, 1000)) * 0.001 * animation.current_animation_length, true)
	if entity.group in HUMANOIDS and not entity.has("engine"):
		var rigs: Array[Node] = entity.visual.find_children("*", "Skeleton3D", true, false)
		if not rigs.is_empty():
			var body := CharacterMotion.new()
			body.setup(rigs[0], seed_value)
			body.enable(_detailed())
			body.ground = footing
			entity.body_motion = body
			if entity.get("guard", false) and is_instance_valid(animation) and animation.has_animation(&"Block"):
				body.learn_guard(animation.get_animation(&"Block"))
				body.guarding = true
			if entity.group == "players":
				entity.crouch_pose = CrouchPose.new()
				entity.crouch_pose.setup(rigs[0])

func step_clip(entity: Dictionary) -> StringName:
	if entity.crouch:
		entity.jog = false
		return &"Walk"
	if entity.carry and not entity.running:
		return &"Carry"
	var limit := JOG_PACE - (0.25 if entity.get("jog", false) else 0.0)
	entity.jog = entity.running or float(entity.motion_speed) > limit
	return &"Run" if entity.jog else &"Walk"

## Returns the clip speed that matches the feet to the ground. Longer strides share the work with faster steps.
func gait(entity: Dictionary, clip: StringName, speed: float) -> float:
	var animal: bool = entity.group == "animals"
	var ratio := speed / float((LONG_LEGGED_PACE.get(entity.spec, ANIMAL_PACE) if animal else CLIP_PACE).get(clip, 1.0))
	var body: CharacterMotion = entity.get("body_motion")
	var stride := 1.0
	if body != null and body.active:
		stride = clampf(sqrt(maxf(ratio, 0.0)), 1.0, MAX_STRIDE)
		body.stride_target = stride
	return clampf(ratio / stride, 0.6, MAX_CADENCE)

func aim(entity: Dictionary, direction: Vector2, snap := false) -> void:
	if direction.length_squared() > 0.002:
		entity.heading = atan2(direction.x, direction.y)
	if snap or _reduced:
		entity.node.rotation.y = entity.heading
		entity.last_yaw = entity.heading

## Compares the new snapshot with the visible actors before they are updated.
func observe(previous: Dictionary, frame: Dictionary, entities: Dictionary, occupied: Dictionary, own_id: String) -> void:
	_occupied = occupied
	_now = float(frame.get("game_time", 0.0))
	if _reduced or previous.is_empty():
		return
	var now := float(frame.get("game_time", 0.0))
	var fresh_loot := {}
	var old_drops: Dictionary = previous.get("drops", {})
	for id: String in frame.get("drops", {}):
		if not old_drops.has(id):
			fresh_loot[str(frame.drops[id].get("group", ""))] = true
	var slain: Array = frame.get("slain", [])
	var swingers: Array[Dictionary] = []
	var hurt: Array[Dictionary] = []
	for entity: Dictionary in entities.values():
		if entity.group not in FIGHTERS:
			continue
		var data: Dictionary = frame.get(entity.group, {}).get(entity.id, {})
		if data.is_empty():
			if entity.group in ["bandits", "animals"] and (entity.id in slain or fresh_loot.has(entity.id)):
				entity.dying = true
				hurt.append(entity)
			continue
		var health := float(data.get("health", data.get("hp", entity.health)))
		if (health <= 0.0 and not data.has("fallen") and data.get("state", "") != "sit") or int(data.get("respawns", 0)) > int(entity.get("respawns", 0)):
			entity.dying = true
			hurt.append(entity)
		elif health < float(entity.health):
			hurt.append(entity)
		if not bool(entity.swing) and bool(data.get("swing", float(data.get("swing_until", 0.0)) > now)):
			var facing := Vector2(float(data.get("facing_x", 0.0)), float(data.get("facing_y", 0.0)))
			if facing.length_squared() < 0.01:
				facing = Vector2(sin(entity.heading), cos(entity.heading))
			var held := Items.base_item(str(data.get("held_item", data.get("tool", ""))))
			swingers.append({"entity": entity, "at": _spot(data), "facing": facing.normalized(), "bow": held == "bow" and entity.group != "bandits",
				"fixed": data.has("facing_x") or entity.id == own_id, "victim": {}})
	for victim in hurt:
		_find_blow(victim, swingers)
	for swinger in swingers:
		var victim: Dictionary = swinger.victim
		if not victim.is_empty() and not swinger.fixed:
			# Snapshots do not include a resident's aim, so the wound shows where they turned.
			aim(swinger.entity, victim.target - swinger.at)
		if swinger.bow:
			_shoot(swinger)

func _find_blow(victim: Dictionary, swingers: Array[Dictionary]) -> void:
	var best := -INF
	var source: Dictionary = {}
	for swinger in swingers:
		if swinger.entity == victim or swinger.entity.has("engine"):
			continue
		var offset: Vector2 = victim.target - swinger.at
		var distance := offset.length()
		if distance > (BOW_RANGE if swinger.bow else MELEE_RANGE):
			continue
		var facing := 1.0 if distance < 0.1 else offset.normalized().dot(swinger.facing)
		if swinger.fixed and facing < (BOW_AIM_DOT if swinger.bow else 0.2):
			continue
		var score := facing * 2.0 - distance * 0.1
		if score > best:
			best = score
			source = swinger
	if source.is_empty():
		return
	var push: Vector2 = (victim.target - source.at).normalized()
	var delay := Arrow.flight_time(source.at.distance_to(victim.target)) if source.bow else 0.0
	victim.blow = {"push": push, "delay": delay, "strength": 0.7 if source.bow else 1.0}
	if source.victim.is_empty():
		source.victim = victim

func _shoot(swinger: Dictionary) -> void:
	var from: Vector2 = swinger.at
	var victim: Dictionary = swinger.victim
	var finish: Vector2 = from + swinger.facing * Items.BOW_REACH
	var target: Node3D
	if not victim.is_empty():
		finish = victim.target
		target = victim.visual
	else:
		# A shot that wounded nobody flies past the actors and stops at the first wall.
		for step in range(2, int(Items.BOW_REACH) * 2 + 1):
			var point: Vector2 = from + swinger.facing * float(step) * 0.5
			if _occupied.has(Vector2i(point.round())) and not flat.has(Vector2i(point.round())):
				finish = point
				target = self
				break
	var fiery := _aimed_at_tar(from, finish, swinger, victim.is_empty())
	if fiery != Vector2.INF and victim.is_empty():
		finish = fiery
		target = null
		if not swinger.fixed:
			aim(swinger.entity, fiery - from)
			swinger.facing = from.direction_to(fiery)
	var lift := Vector3.UP * CHEST_HEIGHT
	var end: Vector3 = _ground.call(finish)
	if target != null:
		end += lift - Vector3(swinger.facing.x, 0.0, swinger.facing.y) * 0.08
	# The victim may be gone before the arrow lands, so the arrow only remembers whether there was one.
	var misses := target == null
	var arrow := Arrow.new()
	add_child(arrow)
	arrow.setup(_ground.call(from + swinger.facing * 0.3) + lift, end, target if target != self else null,
		func(at: Vector3) -> void:
			if misses:
				_dust(at, 3))
	if fiery != Vector2.INF:
		arrow.kindle(ground_fx)

## The tar that this arrow is on its way to light, or Vector2.INF.
func _aimed_at_tar(from: Vector2, finish: Vector2, swinger: Dictionary, open: bool) -> Vector2:
	for place: Vector2 in lit_tar:
		if lit_tar[place] < _now - 0.3:
			continue
		if place.distance_to(finish) < 0.8 or (open and place.distance_to(from) <= Items.BOW_REACH + 1.0 \
				and (not swinger.fixed or swinger.facing.dot(from.direction_to(place)) > 0.97)):
			return place
	return Vector2.INF

## A trap goes off: earth and twigs fly up from a pit, sparks from the jaws.
func spring(at: Vector3, pit: bool) -> void:
	if pit:
		ground_fx.puff(GroundFx.DUST, at + Vector3.UP * 0.1, 16, Color("7d6246d0"), 0.4)
		ground_fx.puff(GroundFx.LEAF, at + Vector3.UP * 0.15, 9, Color("6f7a33"), 0.4, Vector3.UP * 0.9)
	else:
		ground_fx.puff(GroundFx.SPARK, at + Vector3.UP * 0.2, 9, Color("ffd9a0"), 0.12)
		ground_fx.puff(GroundFx.DUST, at + Vector3.UP * 0.06, 6, Color("8f8266a0"), 0.25)

func has_pending_hit(entity: Dictionary) -> bool:
	return float(entity.get("blow", {}).get("delay", 0.0)) > 0.0

## Starts the fall of an actor marked by observe(). Players keep their own model, so they pass a copy.
func fall(entity: Dictionary, double: Node3D = null) -> void:
	keep_pace(entity)
	entity.erase("dying")
	var blow: Dictionary = entity.get("blow", {})
	entity.erase("blow")
	if _reduced:
		if double != null:
			double.free()
		return
	var visual: Node3D = double
	if visual == null:
		visual = entity.visual
		visual.get_parent().remove_child(visual)
	visual.position = Vector3.ZERO
	visual.rotation = Vector3.ZERO
	var motion: CharacterMotion = entity.get("body_motion")
	var cloth: RefCounted = null
	if motion != null and double == null:
		cloth = motion.let_go()
	var animal: bool = entity.group == "animals"
	var body := FallenBody.new()
	add_child(body)
	body.setup(visual, Transform3D(Basis(Vector3.UP, entity.node.rotation.y), entity.node.position),
		blow.get("push", Vector2.ZERO) * (2.6 if animal else 2.1), float(blow.get("delay", 0.0)),
		_ground, _is_blocked, func(at: Vector3) -> void: _dust(at, 5 if animal else 9, 0.35),
		Vector2(entity.velocity), cloth)
	_bodies = _bodies.filter(func(node: Variant) -> bool: return is_instance_valid(node))
	_bodies.append(body)
	if _bodies.size() > (MAX_BODIES_LOW if _low else MAX_BODIES):
		_bodies.pop_front().leave()

## A wounded hero who can still be helped drops where they stand. The clip of the lying hero takes over afterwards.
func knock_down(entity: Dictionary) -> void:
	if _reduced:
		return
	var rigs: Array[Node] = entity.visual.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty():
		return
	var pose := FallPose.new()
	pose.setup(Vector2(entity.get("blow", {}).get("push", Vector2.ZERO)) * 1.3, _ground, _is_blocked)
	rigs[0].add_child(pose)
	entity.fall_pose = pose

## The hero is somewhere else or up again, so the fall no longer matters.
func forget_fall(entity: Dictionary) -> void:
	if is_instance_valid(entity.get("fall_pose")):
		entity.fall_pose.active = false
		entity.fall_pose.queue_free()
	entity.erase("fall_pose")

func toss(visual: Node3D, holder: Node3D, source: Vector3, wait := 0.0) -> void:
	if _reduced:
		return
	var throw := ItemToss.new()
	throw.setup(visual, holder.global_basis.inverse() * (source - holder.position), _rng.randf_range(7.0, 12.0) * (-1.0 if _rng.randf() < 0.5 else 1.0), wait)
	_tosses.append(throw)

func tree_landed(base: Vector3, along: Vector3) -> void:
	if not _detailed():
		return
	for step in range(1, 6):
		var point := base + along * float(step) * 0.42
		var at: Vector3 = _ground.call(Vector2(point.x, point.z))
		_dust(at, 4, 0.3)
		if step > 1:
			ground_fx.puff(GroundFx.LEAF, at + Vector3.UP * 0.2, 4, Color("74813f"), 0.35)

## Bark, splinters and leaves fly where a trunk meets a building.
func tree_struck(at: Vector3, broken: bool) -> void:
	if not _detailed():
		return
	_dust(at, 12 if broken else 5, 0.35)
	ground_fx.puff(GroundFx.LEAF, at, 14 if broken else 5, Color("74813f"), 0.5)
	if broken:
		ground_fx.puff(GroundFx.LEAF, at, 12, Color("b98d58"), 0.2, Vector3.UP * 0.8)

func wood_landed(at: Vector3, speed: float) -> void:
	if _detailed():
		_dust(at, 3 + mini(5, int(speed)), 0.25)

func _process(delta: float) -> void:
	for index in range(_tosses.size() - 1, -1, -1):
		if not _tosses[index].advance(delta):
			_tosses.remove_at(index)

## Runs after an actor's rendered position has been updated.
func animate(entity: Dictionary, delta: float, own_player: Dictionary, entities: Dictionary) -> void:
	var node: Node3D = entity.node
	if delta <= 0.0:
		entity.last_point = node.position
		entity.last_yaw = node.rotation.y
		return
	if entity.has("engine"):
		_drive_engine(entity, delta)
		return
	if not _reduced:
		node.rotation.y = lerp_angle(node.rotation.y, entity.heading, 1.0 - exp(-float(TURN_RATE[entity.group]) * delta))
	var moved: Vector3 = node.position - entity.last_point
	entity.last_point = node.position
	# Prints are part of the ground, so they stay in every quality and with reduced motion.
	entity.snow_depth = drifts.depth_at(Vector2(node.position.x, node.position.z)) if entity.group in HUMANOIDS else 0.0
	var prone: bool = entity.get("prone", false)
	if entity.snow_depth > 0.0:
		drifts.tread(entity, prone)
	# Deep snow keeps a furrow instead of prints.
	tracks.follow(entity, moved, delta, climate.y if entity.snow_depth < 0.04 else 0.0)
	var turn_rate := clampf(wrapf(node.rotation.y - float(entity.last_yaw), -PI, PI) / delta, -9.0, 9.0)
	entity.last_yaw = node.rotation.y
	_receive_blow(entity, delta)
	if entity.has("crouch_pose"):
		entity.crouch_pose.drive(entity.crouch and not prone and not entity.get("swim_pose", false),
			moved.length() / delta > 0.15, _reduced)
	if _reduced:
		return
	_advance_stagger(entity, delta)
	if _low:
		return
	var travel := Vector2(moved.x, moved.z) / delta
	if travel.length_squared() > 100.0:
		travel = Vector2.ZERO
	var before: Vector2 = entity.velocity
	var velocity := before.lerp(travel, 1.0 - exp(-14.0 * delta))
	entity.velocity = velocity
	entity.acceleration = Vector2(entity.acceleration).lerp((velocity - before) / delta, 1.0 - exp(-12.0 * delta))
	_leave_steps(entity, velocity)
	_leave_wake(entity, velocity, delta)
	var motion: CharacterMotion = entity.get("body_motion")
	if motion == null or entity.get("plain", false):
		return
	var upright: bool = not entity.get("swim_pose", false) and not prone
	motion.held = Avatar.held_node(entity.visual)
	motion.brace(wind, _to_local(entity, wind), bool(entity.carry) or entity.get("guard", false))
	motion.drive(_to_local(entity, velocity), _to_local(entity, entity.acceleration), turn_rate,
		bool(entity.running) and velocity.length() > 2.0, upright)
	if velocity.length_squared() < 0.04:
		motion.stride_target = 1.0
	_live(entity, motion, velocity, delta, own_player, entities)

## A siege engine turns slowly, rolls on its wheels and does not stagger.
func _drive_engine(entity: Dictionary, delta: float) -> void:
	var node: Node3D = entity.node
	entity.erase("blow")
	node.rotation.y = lerp_angle(node.rotation.y, entity.heading, 1.0 - exp(-ENGINE_TURN * delta))
	var moved: Vector3 = node.position - entity.last_point
	var turned := wrapf(node.rotation.y - float(entity.last_yaw), -PI, PI)
	entity.last_point = node.position
	entity.last_yaw = node.rotation.y
	entity.engine.roll(Vector2(moved.x, moved.z).length(), turned)
	entity.engine.advance(delta)
	entity.rut = float(entity.get("rut", 0.0)) + Vector2(moved.x, moved.z).length()
	if entity.rut > 0.35:
		entity.rut = 0.0
		for side: float in [-0.4, 0.4]:
			_dust(node.position + node.basis.x * side - node.basis.z * 0.4, 2, 0.06)

func _receive_blow(entity: Dictionary, delta: float) -> void:
	if not entity.has("blow"):
		return
	var blow: Dictionary = entity.blow
	var waited := float(blow.delay) > 0.0
	blow.delay = float(blow.delay) - delta
	if float(blow.delay) > 0.0:
		return
	entity.erase("blow")
	if waited:
		play_hit(entity)
	if _reduced:
		return
	var strength := float(blow.strength) * (0.45 if entity.block or entity.get("shielded", false) else 1.0)
	var push := _to_local(entity, blow.push)
	entity.stagger_speed += push * 2.6 * strength
	var motion: CharacterMotion = entity.get("body_motion")
	if motion != null:
		motion.strike(push, strength)

func play_hit(entity: Dictionary) -> void:
	# A raid leader does not flinch while winding up, and the snow holds a lying body.
	if entity.get("casting", false) or entity.get("prone", false) or entity.get("shielded", false):
		return
	var animation: AnimationPlayer = entity.animation
	if is_instance_valid(animation) and animation.has_animation(&"Hit"):
		animation.speed_scale = 1.0
		Motion.play(animation, &"Hit", false, 0.04, 1.55, true)

func _advance_stagger(entity: Dictionary, delta: float) -> void:
	var offset: Vector2 = entity.stagger
	var speed: Vector2 = entity.stagger_speed
	if offset.is_zero_approx() and speed.is_zero_approx():
		return
	var step := minf(delta, 0.05)
	speed += (-offset * STAGGER_STIFFNESS - speed * STAGGER_DAMPING) * step
	offset = (offset + speed * step).limit_length(0.24)
	if offset.length_squared() < 0.000001 and speed.length_squared() < 0.0001:
		offset = Vector2.ZERO
		speed = Vector2.ZERO
	entity.stagger = offset
	entity.stagger_speed = speed
	_place_stagger(entity)

func _place_stagger(entity: Dictionary) -> void:
	var visual: Node3D = entity.visual
	visual.position.x = entity.stagger.x
	visual.position.z = entity.stagger.y
	if entity.group == "animals":
		visual.rotation.z = -entity.stagger.x * 2.2

func _leave_steps(entity: Dictionary, velocity: Vector2) -> void:
	var animation: AnimationPlayer = entity.animation
	if not is_instance_valid(animation) or not animation.is_playing() or velocity.length_squared() < 0.4:
		return
	var length := animation.current_animation_length
	var phase := int(animation.current_animation_position / maxf(length, 0.01) * 2.0) % 2
	if phase == int(entity.step_phase):
		return
	entity.step_phase = phase
	if entity.get("swim_pose", false):
		_splash_stroke(entity, phase, velocity)
		return
	var node: Node3D = entity.node
	var side := node.basis.x * (-0.07 if phase == 0 else 0.07)
	var at := node.position + side - Vector3(velocity.x, 0.0, velocity.y).normalized() * 0.08
	var cell := Vector2i(Vector2(at.x, at.z).round())
	var back := -Vector3(velocity.x, 0.0, velocity.y) * 0.10
	if ice.is_wet(cell) or ice.is_open_puddle(cell):
		at.y = World.WATER_SURFACE_Y
		ground_fx.puff(GroundFx.WATER, at, 6 if entity.get("wading", false) else 4, Color("cfe4e8c8"), 0.12, back)
		if entity.get("wading", false):
			wake.ring(Vector2(at.x, at.z), 0.8)
	elif float(entity.snow_depth) > 0.1:
		ground_fx.puff(GroundFx.SNOW, at + Vector3.UP * float(entity.snow_depth), 5, Color("eef3f7d8"), 0.12, back * 0.5)
	elif climate.y > 0.3:
		ground_fx.puff(GroundFx.SNOW, at, 4 if entity.running else 2, Color("eef3f7d8"), 0.04, back)
	elif climate.x > 0.4:
		ground_fx.puff(GroundFx.WATER, at, 3 if entity.running else 1, Color("93a3a3b4"), 0.04, back)
	elif entity.running:
		_dust(at, 3, 0.05, back)

# A hand enters the water ahead of the head while the feet beat behind.
func _splash_stroke(entity: Dictionary, phase: int, velocity: Vector2) -> void:
	var node: Node3D = entity.node
	var ahead := Vector3(velocity.x, 0.0, velocity.y).normalized()
	var side := Vector3(ahead.z, 0.0, -ahead.x) * (-0.13 if phase == 0 else 0.13)
	var hand := node.position + ahead * 0.62 + side
	ground_fx.puff(GroundFx.WATER, hand, 3, Color("cfe4e8b0"), 0.05, ahead * 0.3)
	ground_fx.puff(GroundFx.WATER, node.position - ahead * 0.44, 3, Color("cfe4e8b0"), 0.08, -ahead * 0.15)
	wake.ring(Vector2(hand.x, hand.z), 0.7)

func _leave_wake(entity: Dictionary, velocity: Vector2, delta: float) -> void:
	if _reduced or not entity.get("swim_pose", false):
		entity.erase("wake_wait")
		return
	var node: Node3D = entity.node
	if not entity.has("wake_wait"):
		# Diving in raises one large ring and a splash.
		entity.wake_wait = 0.1
		wake.ring(Vector2(node.position.x, node.position.z), 1.3)
		ground_fx.puff(GroundFx.WATER, node.position, 12, Color("cfe4e8c8"), 0.22, Vector3.UP * 0.5)
		return
	entity.wake_wait = float(entity.wake_wait) - delta
	if float(entity.wake_wait) > 0.0:
		return
	var moving := velocity.length_squared() > 0.4
	entity.wake_wait = 0.20 if moving else 0.85
	var back := velocity.normalized() * 0.42 if moving else Vector2.ZERO
	wake.ring(Vector2(node.position.x, node.position.z) - back, 1.0 if moving else 0.6)

## Water and splinters fly up where the ice has broken.
func shatter(cells: Array[Vector2i]) -> void:
	for cell in cells:
		var at: Vector3 = _ground.call(Vector2(cell))
		if not _reduced:
			wake.ring(Vector2(cell), 0.9)
		if _detailed():
			ground_fx.puff(GroundFx.WATER, at, 7, Color("cfe4e8c8"), 0.45, Vector3.UP * 0.9)
			ground_fx.puff(GroundFx.SNOW, at, 5, Color("e6f1f6e8"), 0.45, Vector3.UP * 1.3)

## Snow flies up around a person who drops into a drift.
func plop(at: Vector3, ahead: Vector3) -> void:
	for step in [-0.25, 0.1, 0.45]:
		_dust(at + ahead * step, 9, 0.24)

func _dust(at: Vector3, count: int, spread := 0.08, push := Vector3.ZERO) -> void:
	if not _detailed():
		return
	var cell := Vector2i(Vector2(at.x, at.z).round())
	if ice.is_wet(cell) or ice.is_open_puddle(cell):
		ground_fx.puff(GroundFx.WATER, at, count, Color("cfe4e8c8"), spread, push)
	elif climate.y > 0.3:
		ground_fx.puff(GroundFx.SNOW, at, count, Color("eef3f7d8"), spread, push)
	else:
		ground_fx.puff(GroundFx.DUST, at + Vector3.UP * 0.03, count, DUST_COLORS.get(_world.terrain(cell), DUST_COLORS.plain), spread, push)

func _live(entity: Dictionary, motion: CharacterMotion, velocity: Vector2, delta: float, own_player: Dictionary, entities: Dictionary) -> void:
	var animation: AnimationPlayer = entity.animation
	var clip: StringName = animation.current_animation if is_instance_valid(animation) else &""
	var idle := clip == &"Idle"
	motion.set_busy(not idle and clip not in [&"Walk", &"Run", &"Carry"])
	entity.greet_in = maxf(0.0, float(entity.greet_in) - delta)
	entity.gaze_in = float(entity.gaze_in) - delta
	if float(entity.gaze_in) <= 0.0:
		entity.gaze_in = _rng.randf_range(0.5, 0.9)
		_choose_gaze(entity, motion, idle, entities)
	if not idle or velocity.length_squared() > 0.05:
		entity.gesture_in = maxf(float(entity.gesture_in), 3.0)
		return
	if entity.group == "npcs" and float(entity.greet_in) <= 0.0 and not own_player.is_empty() \
			and entity.node.position.distance_squared_to(own_player.node.position) < GREETING_RANGE * GREETING_RANGE \
			and absf(_bearing(entity, own_player.node.position)) < 1.2:
		entity.greet_in = GREETING_PAUSE
		motion.play_gesture(&"wave")
	entity.gesture_in = float(entity.gesture_in) - delta
	if float(entity.gesture_in) <= 0.0:
		entity.gesture_in = _rng.randf_range(9.0, 24.0)
		var free_hands := str(entity.get("held_item", "")).is_empty()
		motion.play_gesture(&"stretch" if free_hands and _rng.randf() < 0.4 else &"look_around")

func _choose_gaze(entity: Dictionary, motion: CharacterMotion, idle: bool, entities: Dictionary) -> void:
	var best := GAZE_RANGE
	var focus: Dictionary = {}
	var hostile: bool = entity.group == "bandits"
	var at: Vector3 = entity.node.position
	for other: Dictionary in entities.values():
		if other.group not in FIGHTERS or other.id == entity.id:
			continue
		var distance := at.distance_to(other.node.position)
		if distance > GAZE_RANGE or absf(_bearing(entity, other.node.position)) > 1.5:
			continue
		# Enemies draw the eye first, then players, then everyone else.
		if (other.group == "bandits") != hostile and other.group != "animals":
			distance *= 0.25
		elif other.group == "players":
			distance *= 0.6
		elif other.group == "animals":
			distance *= 1.6
		if distance < best:
			best = distance
			focus = other
	if not focus.is_empty() and (idle or best < 2.0):
		var target: Vector3 = focus.node.position
		var drop := at.y + 0.75 - (target.y + (0.2 if focus.group == "animals" else 0.75))
		motion.look(_bearing(entity, target), atan2(drop, maxf(0.4, at.distance_to(target))))
	elif idle and _rng.randf() < 0.4:
		motion.look(_rng.randf_range(-0.8, 0.8), _rng.randf_range(-0.12, 0.18))
	elif not idle:
		motion.look(0.0, 0.0)

func _bearing(entity: Dictionary, target: Vector3) -> float:
	var offset: Vector3 = target - entity.node.position
	return wrapf(atan2(offset.x, offset.z) - entity.node.rotation.y, -PI, PI)

func _to_local(entity: Dictionary, direction: Vector2) -> Vector2:
	return direction.rotated(entity.node.rotation.y)

func _is_blocked(point: Vector2) -> bool:
	var cell := Vector2i(point.round())
	return _occupied.has(cell) or not (_world.is_walkable(cell) or _world.is_swimmable(cell))

static func _spot(data: Dictionary) -> Vector2:
	return Vector2(float(data.get("x", 0.0)), float(data.get("y", 0.0)))
