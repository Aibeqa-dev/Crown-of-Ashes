extends SceneTree
## Turns the camera with the held wheel button and checks that walking, aiming and selection follow the new view.

const Main = preload("res://Game3D.tscn")

var client: Node
var view: Node3D

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var main := Main.instantiate()
	root.add_child(main)
	client = main.get_node("Client")
	client.session.lobby_updated.connect(func(_state: Dictionary) -> void: client._enter_lobby_world(), CONNECT_ONE_SHOT)
	if not await _wait_for(func() -> bool: return not client.frame.is_empty(), "start the world"):
		return
	if client.panel != "":
		client.toggle_panel("")
	view = client.view
	await _settle()
	if not await _check_drag() or not await _check_view() or not await _check_interruptions() or not await _check_reset():
		return
	print("CAMERA_TURN_OK drag, steady distance and focus, walking and picking after a turn, terrain cover, interruptions and reset")
	client._quit_client()

func _check_drag() -> bool:
	var width := root.get_visible_rect().size.x
	var before: Vector3 = view.camera.global_position - _focus()
	var motion_only := _drag(width * 0.25, 0)
	root.push_input(motion_only, true)
	await _settle()
	if not _check(is_zero_approx(view._yaw), "moving the mouse without the wheel button leaves the camera alone"):
		return false
	var zoom: float = view._zoom
	_press(true)
	# A quarter of the window is a quarter of a turn.
	root.push_input(_drag(width * 0.25), true)
	_wheel()
	_press(false)
	root.push_input(_drag(width * 0.25, 0), true)
	await _settle()
	var after: Vector3 = view.camera.global_position - _focus()
	return (_check(is_equal_approx(view._yaw, -PI * 0.5), "dragging a quarter of the window turns the camera by a quarter")
		and _check(after.distance_to(before.rotated(Vector3.UP, -PI * 0.5)) < 0.05, "the camera keeps its height and distance")
		and _check(is_equal_approx(view._zoom, zoom), "the held wheel does not zoom"))

func _check_view() -> bool:
	var middle := root.get_visible_rect().get_center()
	for step in 8:
		view.turn_by(TAU / 8.0)
		await _settle()
		var hero: Vector3 = view._entities["players:" + client.own_id].node.position
		var at: Vector2 = view.camera.unproject_position(hero + Vector3.UP * 0.45)
		if not _check(at.distance_to(middle) < 1.0, "the hero stays in the middle of the screen"):
			return false
		for direction: Vector2 in [Vector2.UP, Vector2.RIGHT, Vector2(1, 1).normalized()]:
			var way: Vector2 = view.screen_direction_to_map(direction)
			var moved: Vector2 = view.camera.unproject_position(hero + Vector3(way.x, 0.45, way.y)) - at
			var flat := Vector2(moved.x, moved.y / view.camera.global_basis.z.y).normalized()
			if not _check(is_equal_approx(way.length(), 1.0) and flat.dot(direction) > 0.999, "keys walk along the screen after a turn"):
				return false
		if not _check(client.hud.mini_map.heading.is_equal_approx(view.heading()), "the corner map shows where the camera looks"):
			return false
		var spot := Vector2(hero.x + 3.0, hero.z - 2.0)
		var picked: Vector2 = view.pick_map(view.camera.unproject_position(view._ground(spot)))
		if not _check(picked.distance_to(spot) < 0.6, "the pointer hits the ground under it after a turn"):
			return false
		if not _check_cover():
			return false
	return true

# No corner of the screen may show the void past the last piece of land.
func _check_cover() -> bool:
	var screen := root.get_visible_rect().size
	for corner: Vector2 in [Vector2.ZERO, Vector2(screen.x, 0), Vector2(0, screen.y), screen]:
		var at := view.camera.project_position(corner, 0.0) as Vector3
		var ray := view.camera.project_ray_normal(corner) as Vector3
		var ground := at + ray * ((at.y - _focus().y) / -ray.y)
		if view._world.contains_cell(Vector2i(Vector2(ground.x, ground.z).round())):
			var chunk: Vector2i = view._terrain._chunk_at(Vector2(ground.x, ground.z))
			if not _check(view._terrain._chunks.has(chunk) and view._terrain._chunks[chunk].visible, "land fills the screen after a turn"):
				return false
	return true

func _check_interruptions() -> bool:
	# The release was lost: the next motion says that no button is held.
	_press(true)
	root.push_input(_drag(40.0, 0), true)
	if not _check(not client.turning, "a lost release ends the turn"):
		return false
	_press(true)
	client._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	if not _check(not client.turning, "leaving the window ends the turn"):
		return false
	_press(true)
	client.pause_view.show()
	var turn: float = view._turn
	root.push_input(_drag(40.0), true)
	client.pause_view.hide()
	if not _check(not client.turning and is_equal_approx(view._turn, turn), "a menu ends the turn"):
		return false
	client.toggle_mode()
	_press(true)
	root.push_input(_drag(40.0), true)
	_press(false)
	client.toggle_mode()
	return _check(view._turn < turn, "the camera turns in strategy mode too")

func _check_reset() -> bool:
	view.turn_by(TAU * 3.0 + 1.0)
	await _settle()
	client._play_key(client.settings.key("reset_camera"))
	if not _check(absf(view._yaw) <= PI and is_zero_approx(view._turn), "R comes back the short way"):
		return false
	await _settle()
	return _check((view.camera.global_position - _focus()).distance_to(view.CAMERA_OFFSET) < 0.05, "R restores the usual view")

func _focus() -> Vector3:
	return view._entities["players:" + client.own_id].node.position + Vector3.UP * 0.45

func _press(pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_MIDDLE
	event.pressed = pressed
	event.button_mask = MOUSE_BUTTON_MASK_MIDDLE if pressed else 0
	event.position = root.get_visible_rect().get_center()
	root.push_input(event, true)

func _wheel() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_WHEEL_UP
	event.pressed = true
	event.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	event.position = root.get_visible_rect().get_center()
	root.push_input(event, true)

func _drag(distance: float, mask := MOUSE_BUTTON_MASK_MIDDLE) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.relative = Vector2(distance, 0.0)
	event.button_mask = mask
	event.position = root.get_visible_rect().get_center()
	return event

func _settle() -> void:
	for _index in 90:
		view._process(0.03)
	await physics_frame
	await physics_frame

func _wait_for(predicate: Callable, label: String) -> bool:
	for _attempt in 150:
		if predicate.call():
			return true
		await create_timer(0.04).timeout
	return _check(false, label)

func _check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("CAMERA_TURN_FAILED ", label)
		quit(1)
	return condition
