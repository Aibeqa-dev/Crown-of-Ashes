extends SceneTree

const World = preload("res://scripts/world_system.gd")
const Scene = preload("res://World3D.tscn")

var view: Node3D
var frame := {
	"game_time": 0.0,
	"players": {"founder": {"x": 0.0, "y": 0.0, "appearance": {}}},
	"npcs": {"builder": {"x": 1.0, "y": 1.0, "role": "builder", "owner": "founder"}},
	"animals": {
		"chicken": {"x": 2.0, "y": 1.0, "species": "chicken", "hp": 22.0},
		"pig": {"x": 2.0, "y": 0.0, "species": "pig", "hp": 46.0},
	},
}
const ACTORS := ["players:founder", "npcs:builder", "animals:chicken", "animals:pig"]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	view = Scene.instantiate()
	root.add_child(view)
	view.setup(World.new(1848))
	view.set_process(false)
	view.set_snapshot(frame.duplicate(true), "founder")
	if not _expect_clip(&"Idle"):
		return
	frame.game_time = 0.16
	frame.players.founder.x += 0.48
	frame.npcs.builder.x += 0.48
	frame.animals.chicken.x += 0.22
	frame.animals.pig.x += 0.24
	_step(0.09)
	if not _expect_clip(&"Walk", true) or not _expect_joint_motion():
		return
	frame.game_time = 0.32
	_step(0.12)
	if not _expect_clip(&"Walk", true):
		return
	frame.game_time = 0.48
	frame.players.founder.x += 1.2
	frame.players.founder.running = true
	frame.npcs.builder.x += 1.12
	frame.npcs.builder.job_status = "seeking_shelter"
	frame.animals.chicken.x += 0.90
	frame.animals.chicken.state = "flee"
	frame.animals.pig.x += 0.85
	frame.animals.pig.state = "flee"
	_step(0.08)
	if not _expect_clip(&"Run") or not _expect_joint_motion():
		return
	frame.game_time = 1.0
	_step(0.55)
	if not _expect_clip(&"Idle"):
		return
	print("WORLD_MOTION_OK moving skeletons, stable sparse snapshots, sprint and flee, idle recovery")
	quit(0)

func _step(delta: float) -> void:
	view.set_snapshot(frame.duplicate(true), "founder")
	for key in ACTORS:
		view._move_actor(view._entities[key], delta)

# People jog at the ordinary pace of the game: a walk would skate over the ground.
func _expect_clip(clip: StringName, people_may_jog := false) -> bool:
	for key in ACTORS:
		var animation: AnimationPlayer = view._entities.get(key, {}).get("animation")
		var jogs: bool = people_may_jog and not String(key).begins_with("animals") and animation != null and animation.current_animation == &"Run"
		if animation == null or (animation.current_animation != clip and not jogs) or not animation.is_playing():
			return _fail("%s should play %s, got %s" % [key, clip, animation.current_animation if animation else "none"])
	return true

func _expect_joint_motion() -> bool:
	for key in ACTORS:
		var entity: Dictionary = view._entities[key]
		var animation: AnimationPlayer = entity.animation
		var before := _joint_pose(entity)
		for _index in range(3):
			animation.advance(0.079)
		if before.is_equal_approx(_joint_pose(entity)):
			return _fail("%s plays %s at %.2f but the leg stayed at %s" % [
				key, animation.current_animation, animation.current_animation_position, before])
	return true

func _joint_pose(entity: Dictionary) -> Quaternion:
	if entity.group == "animals":
		var leg: Node3D = entity.visual.get_node("Leg0")
		return leg.quaternion
	var skeleton: Skeleton3D = entity.visual.find_children("*", "Skeleton3D", true, false)[0]
	return skeleton.get_bone_pose_rotation(skeleton.find_bone("ThighL"))

func _fail(reason: String) -> bool:
	printerr("WORLD_MOTION_FAILED " + reason)
	quit(1)
	return false
