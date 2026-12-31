extends RefCounted
## Shows how friends throw, carry and push: the arms of the one who does it, the flight onto a wall and off it,
## and the wounded on the shoulders of whoever carries them.

const Motion = preload("res://scripts/asset_motion_3d.gd")
const Stairs = preload("res://scripts/fort_ladder_path.gd")
const Pose = preload("res://scripts/teamwork_pose_3d.gd")

## From the ground under the carrier to the belly of the body on the shoulders.
const SHOULDERS := 0.64
const BEHIND := 0.13
const TURN_RATE := 14.0
const NAME_GAP := 0.24

## Takes the news of a snapshot about one person.
static func observe(entity: Dictionary, data: Dictionary, spawned: bool) -> void:
	entity.carrying = str(data.get("carrying", ""))
	entity.carried_by = str(data.get("carried_by", ""))
	var arms: Dictionary = data.get("arms", {})
	var at := float(arms.get("at", -1.0))
	if at > float(entity.get("arms_at", -1.0)) and not spawned:
		var pose := _pose_of(entity)
		if pose != null:
			pose.play(str(arms.act))
	entity.arms_at = maxf(at, float(entity.get("arms_at", -1.0)))

static func animate(entity: Dictionary) -> void:
	var act := ""
	if entity.has("fort_climb") and entity.fort_climb.has("toss"):
		act = Pose.LEAP
	elif not str(entity.get("carrying", "")).is_empty():
		act = Pose.CARRY
	if act.is_empty() and not entity.has("teamwork_pose"):
		return
	var pose := _pose_of(entity)
	if pose != null:
		pose.hold(act)

## The hero flies over `ground` and `deck`, the heights at both ends.
static func fly(entity: Dictionary, climb: Dictionary, share: float, ground: float, deck: float) -> void:
	var sample := Stairs.sample(climb, share)
	var node: Node3D = entity.node
	node.position = Vector3(sample.x, lerpf(ground, deck, sample.y), sample.z)
	var from := Stairs.point(climb, "start_x", "start_y")
	var way := Stairs.point(climb, "foot_x", "foot_y") - from if climb.down else Stairs.point(climb, "center_x", "center_y") - from
	if way.length_squared() > 0.0001:
		entity.heading = lerp_angle(float(entity.fort_climb_heading), atan2(way.x, way.y), smoothstep(0.0, 0.4, share))
	node.rotation.y = entity.heading
	entity.last_yaw = entity.heading
	var animation: AnimationPlayer = entity.animation
	if is_instance_valid(animation):
		animation.speed_scale = 1.0
		Motion.play(animation, &"Idle", true, 0.12)
	animate(entity)

## Runs when everybody has already moved. The body lies across the shoulders and follows the one who carries it.
static func place_loads(entities: Dictionary, delta: float, at_once: bool) -> void:
	for entity: Dictionary in entities.values():
		if str(entity.get("carrying", "")).is_empty():
			continue
		var load: Dictionary = entities.get("players:" + entity.carrying, entities.get("npcs:" + entity.carrying, {}))
		if load.is_empty():
			continue
		var carrier: Node3D = entity.node
		var body: Node3D = load.node
		var heading := carrier.rotation.y + PI * 0.5
		body.rotation.y = heading if at_once else lerp_angle(body.rotation.y, heading, 1.0 - exp(-TURN_RATE * delta))
		body.position = carrier.position + carrier.basis.z * -BEHIND + Vector3.UP * SHOULDERS
		load.heading = body.rotation.y
		load.last_point = body.position
		load.last_yaw = body.rotation.y
		load.visual.rotation.x = 0.0
		load.visual.position.y = 0.0
		if is_instance_valid(load.nameplate) and is_instance_valid(entity.nameplate):
			# Both names stay readable, one above the other.
			load.nameplate.position.y = entity.nameplate.position.y - SHOULDERS + NAME_GAP
		load.erase("snow_lift")
		load.erase("snow_pitch")

static func _pose_of(entity: Dictionary) -> Pose:
	if not is_instance_valid(entity.get("teamwork_pose")):
		var rigs: Array[Node] = entity.visual.find_children("*", "Skeleton3D", true, false)
		if rigs.is_empty():
			return null
		entity.teamwork_pose = Pose.new()
		entity.teamwork_pose.setup(rigs[0])
	return entity.teamwork_pose
