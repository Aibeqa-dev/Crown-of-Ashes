extends Node3D

const WorldModels = preload("res://scripts/world_models_3d.gd")
const Motion = preload("res://scripts/asset_motion_3d.gd")
const Line = preload("res://scripts/fence_line.gd")
const OPEN_CLIP := &"Open"

var _animation: AnimationPlayer
var _initialized := false
var _open := false
var _approaches: Array[int] = []
var _links: Dictionary[int, NavigationLink3D] = {}

@onready var barrier: CollisionShape3D = $Barrier/CollisionShape3D
@onready var passage: NavigationLink3D = $Passage

func setup(models: WorldModels, height: float, span: int = 1) -> void:
	var model := models.instantiate_model("gate_wide" if span > 1 else "gate", true)
	models.fit_model(model, Vector2(span, 1.26 if span > 1 else 1.0), height)
	$Visual.add_child(model)
	_animation = Motion.player_for(model)
	var box := barrier.shape.duplicate() as BoxShape3D
	box.size = Vector3(span, height, 0.26)
	barrier.shape = box
	barrier.position.y = height * 0.5
	_links[0] = passage
	if span > 1:
		for lane: int in [-1, 1]:
			var link := NavigationLink3D.new()
			link.enabled = false
			link.start_position = passage.start_position + Vector3.RIGHT * lane
			link.end_position = passage.end_position + Vector3.RIGHT * lane
			add_child(link)
			_links[lane] = link

## Takes the heights of both ends over the node: the left and the right one along the X axis.
func follow_ground(left: float, right: float) -> void:
	$Visual.transform = Line.lean((barrier.shape as BoxShape3D).size.x, left, right)

func set_approaches(lanes: Array[int]) -> void:
	if _approaches != lanes:
		_approaches = lanes
		_update_links()

func set_open(open: bool, animate: bool = true) -> void:
	if _initialized and _open == open:
		return
	var was_open := _open
	var blend := _initialized and animate
	_initialized = true
	_open = open
	barrier.set_deferred("disabled", open)
	_update_links()

	if not is_instance_valid(_animation) or not _animation.has_animation(OPEN_CLIP):
		return
	var length := _animation.get_animation(OPEN_CLIP).length
	var from := length if was_open else 0.0
	if _animation.is_playing() and _animation.current_animation == OPEN_CLIP:
		from = _animation.current_animation_position
	if blend:
		var speed := 1.0 if open else -1.0
		_animation.play(OPEN_CLIP, 0.0, speed, not open)
		_animation.seek(from, true)
	else:
		_animation.play(OPEN_CLIP, 0.0)
		_animation.seek(length if open else 0.0, true)
		_animation.pause()

func _update_links() -> void:
	for lane: int in _links:
		_links[lane].enabled = _open and lane in _approaches
