extends Node3D

const WorldModels = preload("res://scripts/world_models_3d.gd")
const Motion = preload("res://scripts/asset_motion_3d.gd")
const Line = preload("res://scripts/fence_line.gd")
const Bridge = preload("res://scripts/drawbridge_3d.gd")
const DeckFade = preload("res://scripts/deck_fade_3d.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Gatehouse = preload("res://scripts/gatehouse_3d.gd")
const OPEN_CLIP := &"Open"

var _model: Node3D
var _animation: AnimationPlayer
var _initialized := false
var _open := false
var _approaches: Array[int] = []
var _links: Dictionary[int, NavigationLink3D] = {}
var _bridges: Array[Bridge] = []
var _deck_fades: Array[DeckFade] = []
var _bridge_plan: Array[Dictionary] = []

@onready var barrier: CollisionShape3D = $Barrier/CollisionShape3D
@onready var passage: NavigationLink3D = $Passage

func setup(models: WorldModels, height: float, span: int = 1) -> void:
	var model := Gatehouse.create(height) if span > 1 else models.instantiate_model("gate", true)
	if span == 1:
		models.fit_model(model, Vector2.ONE, height)
	$Visual.add_child(model)
	_model = model
	_animation = Motion.player_for(model)
	var box := barrier.shape.duplicate() as BoxShape3D
	box.size = Vector3(span, height, 0.26)
	barrier.shape = box
	barrier.position.y = height * 0.5
	_links[0] = passage
	if span > 1:
		# The door collider is disabled on opening, but the masonry remains.
		var pier := BoxShape3D.new()
		pier.size = Vector3(Placement.PIER_WIDTH, height, Placement.PIER_DEPTH)
		for lane: int in [-1, 1]:
			var post := CollisionShape3D.new()
			post.shape = pier
			post.position = Vector3(lane * Placement.PIER_X, height * 0.5, 0.0)
			$Barrier.add_child(post)
			var link := NavigationLink3D.new()
			link.enabled = false
			link.start_position = passage.start_position + Vector3.RIGHT * lane
			link.end_position = passage.end_position + Vector3.RIGHT * lane
			add_child(link)
			_links[lane] = link

## Takes the heights of both ends over the node: the left and the right one along the X axis.
func follow_ground(left: float, right: float) -> void:
	$Visual.transform = Line.lean((barrier.shape as BoxShape3D).size.x, left, right)

## Each bridge is {"side", "length", "near", "far"} with the heights of both banks over the node. Returns whether they changed.
func set_bridges(plan: Array[Dictionary], inside := 1) -> bool:
	# Open into the courtyard unless a drawbridge decides the swing.
	var reverse: bool = plan[0].side > 0 if plan.size() == 1 else inside < 0
	var turn := PI if reverse else 0.0
	if plan == _bridge_plan and is_equal_approx(absf(_model.rotation.y), turn):
		return false
	_bridge_plan = plan
	for bridge in _bridges:
		bridge.queue_free()
		remove_child(bridge)
	_bridges.clear()
	_deck_fades.clear()
	# The wings open away from the bridge, which stands right in front of them.
	_model.rotation.y = turn
	var box := barrier.shape as BoxShape3D
	for deck in plan:
		var bridge := Bridge.new()
		bridge.setup(deck.length, box.size.x - 0.06, box.size.y, deck.near, deck.far,
			_material("timber"), _material("metal"), box.size.x > 1.0)
		bridge.rotation.y = 0.0 if deck.side > 0 else PI
		add_child(bridge)
		bridge.set_lowered(_open, false)
		_bridges.append(bridge)
		_deck_fades.append(DeckFade.new(bridge, box.size.x, deck.length + 1.0))
	return true

## A bridge that stands upright hides people like the gate does. One that lies over the water hides nobody.
func fading_parts(parts: Array[MeshInstance3D]) -> Array[MeshInstance3D]:
	if not _open:
		return parts
	return parts.filter(func(part: MeshInstance3D) -> bool:
		return not _bridges.any(func(bridge: Bridge) -> bool: return bridge.is_ancestor_of(part)))

## Makes the lowered bridges over these swimmers see-through.
func reveal(swimmers: Array[Vector3], toward_camera: Vector3, delta: float, immediate: bool) -> void:
	if _open:
		for fade in _deck_fades:
			fade.advance(swimmers, toward_camera, delta, immediate)

## The gate and its bridge are made of the same wood and iron.
func _material(kind: String) -> Material:
	for part: MeshInstance3D in $Visual.find_children("*", "MeshInstance3D", true, false):
		for surface in part.mesh.get_surface_count():
			var material := part.mesh.surface_get_material(surface)
			if material != null and material.resource_name == kind:
				return material
	return null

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
	# A raised bridge fades together with the gate.
	for fade in _deck_fades:
		fade.restore()
	barrier.set_deferred("disabled", open)
	_update_links()
	for bridge in _bridges:
		bridge.set_lowered(open, blend)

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
