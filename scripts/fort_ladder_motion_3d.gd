extends RefCounted
## Follow the same path on the way down, facing the actual direction of travel.
## Looking a little ahead and behind also eases the heading through the turn.

const Stairs = preload("res://scripts/fort_ladder_path.gd")
const Motion = preload("res://scripts/asset_motion_3d.gd")

static func walk(actor: Dictionary, climb: Dictionary, progress: float, rise: float) -> void:
	var from := maxf(0.0, progress - 0.045)
	var to := minf(1.0, progress + 0.045)
	var movement := Stairs.sample(climb, to) - Stairs.sample(climb, from)
	movement.y *= rise
	var heading := atan2(movement.x, movement.z)
	actor.heading = lerp_angle(float(actor.fort_climb_heading), heading, smoothstep(0.0, 0.085, progress))
	actor.node.rotation.y = actor.heading
	actor.last_yaw = actor.heading
	var animation: AnimationPlayer = actor.animation
	if is_instance_valid(animation):
		# Use the normal walking cycle, including the arms, with shorter steps on the turn.
		var pace := movement.length() / ((to - from) * Stairs.DURATION)
		animation.speed_scale = clampf(pace / 0.86, 0.86, 1.55)
		Motion.play(animation, &"Walk", true, 0.085)
