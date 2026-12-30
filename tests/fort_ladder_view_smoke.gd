extends SceneTree
## Run the actual local client using --script res://tests/fort_ladder_view_smoke.gd -- --local --port=PORT.

const Main = preload("res://Game3D.tscn")
const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const Ladder = preload("res://scripts/fort_ladder_path.gd")

var _client: Node
var _sim: Sim
var _hero: Dictionary
var _wall_id: String
var _site: Vector2i
var _feedback := ""
var _output := ""

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			_output = arg.trim_prefix("--capture=")
	_run.call_deferred()

func _run() -> void:
	var main := Main.instantiate()
	root.add_child(main)
	var intro := main.get_node_or_null("StartupIntro")
	if intro != null:
		intro._on_finished()
		await process_frame
	_client = main.get_node("Client")
	if _client.session.lobby_state.is_empty():
		_client.session.lobby_updated.connect(func(_lobby: Dictionary) -> void: _client._enter_lobby_world(), CONNECT_ONE_SHOT)
	else:
		_client._enter_lobby_world()
	if not await _wait_for(func() -> bool: return not _client.frame.is_empty(), "start the local game"):
		return
	_sim = _client.session.simulation
	var owner := _sim.settlement_owner(_client.own_id)
	_hero = _sim.data.players[_client.own_id]
	_hero.erase("asleep")
	_sim.prologue.forget(_client.own_id)
	_client.session.feedback.connect(func(code: String) -> void: _feedback = code)
	_site = _test_site(Vector2i(_hero.spawn_x, _hero.spawn_y))
	if not _check(_site != Vector2i.MAX, "find room for the test wall"):
		return
	_sim.data.settlements[owner] = {"x": _site.x, "y": _site.y}
	for x in range(-1, 2):
		var id := _sim.place_building(owner, "stone_fence", _site + Vector2i(x, 0), {})
		_sim.data.buildings[id].merge({"progress": 100.0, "fort_level": 4}, true)
		if x == 0:
			_wall_id = id
	var foot := _site + Vector2i.DOWN
	_hero.x = float(foot.x)
	_hero.y = float(foot.y)
	_hero.bag = Pack.new_bag()
	Pack.add(_hero.bag, "wood", 3)
	Pack.add(_hero.bag, "rope", 1)
	var wall_ready := func() -> bool:
		return _client.view._entities.has("buildings:" + _wall_id) and _client.player_position().is_equal_approx(Vector2(foot))
	if not await _wait_for(wall_ready, "render the fortified wall"):
		return
	var wall: Node3D = _client.view._entities["buildings:" + _wall_id].node
	_client.view.snap_focus(Vector2(_site))
	_client.view.zoom_by(3.0)
	_client.pointer_position = _client.view.camera.unproject_position(wall.position + Vector3.UP * 1.1)
	_client.primary()
	if not _check(_client.active_building == _wall_id and _press("install_fort_ladder"), "click the wall and install through its menu"):
		return
	var ladder_ready := func() -> bool:
		return wall.find_child("PlayerWallLadder", true, false) != null and _button("ascend_fort") != null
	if not await _wait_for(ladder_ready, "show the installed ladder and ascent button"):
		return
	await create_timer(0.32).timeout
	var ladder: Node3D = _client.view._entities["buildings:" + _wall_id].fort_ladder_mesh
	var actor: Dictionary = _client.view._entities["players:" + _client.own_id]
	var rig: Skeleton3D = actor.visual.get_meta(Avatar.RIG_META, null)
	var node: Node3D = actor.node
	var ground: float = _client.view._ground(Vector2(foot)).y
	var deck: float = _client.view._ground(Vector2(_site)).y + Sim.Fortifications.WALK_HEIGHT
	var face := Vector2(_site) + Vector2.DOWN * Ladder.FACE_OFFSET
	var ladder_base: float = _client.view._ground(face).y
	if not _check(_feedback == "fort_ladder_installed" and rig != null and ladder.get_child_count() >= 13
			and ladder.global_position.is_equal_approx(Vector3(face.x, ladder_base, face.y))
			and _press("ascend_fort"), "render rails and rungs on the selected face, then ascend through the menu"):
		return
	if not await _watch_climb(actor, rig, ground, deck, false):
		return
	if not _check(_hero.get("fort_stand") == _wall_id and is_equal_approx(node.position.y, deck)
			and _client.panel.is_empty() and _feedback == "fort_ladder_ascending", "finish the animation and stand on the wall"):
		return
	_client._open_building_use(_wall_id)
	if not _check(_press("descend_fort"), "descend through the wall menu"):
		return
	if not await _watch_climb(actor, rig, ground, deck, true):
		return
	if not _check(not _hero.has("fort_stand") and is_equal_approx(node.position.y, ground)
			and Sim.position(_hero).is_equal_approx(Vector2(foot)) and actor.animation.is_playing()
			and _feedback == "fort_ladder_descending", "finish the descent and restore locomotion (position %s, ground %.3f, pose %s, server %s, expected %s)" % [
				node.position, ground, actor.animation.current_animation, Sim.position(_hero), foot]):
		return
	var walk := InputEventKey.new()
	walk.physical_keycode = KEY_S
	walk.keycode = KEY_S
	walk.pressed = true
	Input.parse_input_event(walk)
	var moved := await _wait_for(func() -> bool: return Sim.position(_hero).distance_to(Vector2(foot)) > 0.3, "move again using regular game input")
	walk.pressed = false
	Input.parse_input_event(walk)
	if not moved:
		return
	print("FORT_LADDER_VIEW_OK attachment, UI actions, animated hands and feet, landing and restored locomotion")
	quit()

func _watch_climb(actor: Dictionary, rig: Skeleton3D, ground: float, deck: float, down: bool) -> bool:
	if not await _wait_for(func() -> bool: return actor.has("ladder_motion"), "start the climb animation"):
		return false
	var node: Node3D = actor.node
	var previous := node.position.y
	var reached_middle := false
	var opposite_grips := {}
	var opposite_steps := {}
	var captured := false
	var images := 0
	# Three seconds of climbing must fit on fast headless clients as well.
	var timeout := create_timer(6.0)
	while actor.has("fort_climb") and timeout.time_left > 0.0:
		await process_frame
		var height := node.position.y
		if height < ground + 0.24 or height > deck - 0.22:
			previous = height
			continue
		if not _check(height <= previous + 0.035 if down else height >= previous - 0.035, "move smoothly in the requested vertical direction"):
			return false
		previous = height
		reached_middle = true
		opposite_grips[_bone_height(rig, "PalmL") > _bone_height(rig, "PalmR")] = true
		opposite_steps[_bone_height(rig, "FootL") > _bone_height(rig, "FootR")] = true
		if not captured and absf(height - lerpf(ground, deck, 0.52 if down else 0.39)) < 0.10:
			captured = true
			if not _output.is_empty() and DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				var image := root.get_texture().get_image()
				var path := _output.path_join("descend.png" if down else "ascend.png")
				if image != null and image.save_png(path) == OK:
					images += 1
	return _check(not actor.has("fort_climb") and reached_middle and opposite_grips.size() == 2 and opposite_steps.size() == 2
		and (_output.is_empty() or DisplayServer.get_name() == "headless" or images == 1), "alternate both hands and both feet, then finish the climb")

func _bone_height(rig: Skeleton3D, name: String) -> float:
	return rig.get_bone_global_pose(rig.find_bone(name)).origin.y

func _test_site(spawn: Vector2i) -> Vector2i:
	for z in range(-7, 8):
		for x in range(-7, 8):
			var site := spawn + Vector2i(x, z)
			if [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN, Vector2i(0, 2)].all(
					func(offset: Vector2i) -> bool: return _sim.can_build_at(site + offset)):
				return site
	return Vector2i.MAX

func _button(verb: String) -> Button:
	var actions: Array = _client.hud.interaction_keys
	for index in actions.size():
		if actions[index][1] == verb:
			return _client.hud.interaction_actions.get_child(index)
	return null

func _press(verb: String) -> bool:
	var button := _button(verb)
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true

func _wait_for(predicate: Callable, label: String) -> bool:
	for attempt in 125:
		if predicate.call():
			return true
		await create_timer(0.04).timeout
	return _check(false, label)

func _check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("FORT_LADDER_VIEW_FAILED ", label, " [", _feedback, "]")
		quit(1)
	return condition
