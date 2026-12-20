extends Node3D

const WorldModels = preload("res://scripts/world_models_3d.gd")
const Motion = preload("res://scripts/asset_motion_3d.gd")
const OPEN_CLIP := &"Open"

var _animation: AnimationPlayer
var _initialized := false
var _open := false
var _has_approaches := false

@onready var barrier: CollisionShape3D = $Barrier/CollisionShape3D
@onready var passage: NavigationLink3D = $Passage

func setup(models: WorldModels, height: float) -> void:
	var model := models.instantiate_model("gate", true)
	models.fit_model(model, Vector2.ONE, height)
	$Visual.add_child(model)
	_animation = Motion.player_for(model)

func set_approaches(available: bool) -> void:
	if _has_approaches != available:
		_has_approaches = available
		passage.enabled = _open and available

func set_open(open: bool, animate: bool = true) -> void:
	if _initialized and _open == open:
		return
	var was_open := _open
	var blend := _initialized and animate
	_initialized = true
	_open = open
	barrier.set_deferred("disabled", open)
	passage.enabled = open and _has_approaches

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
