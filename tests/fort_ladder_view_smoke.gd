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
		_client.session.lobby_updated.connect(func(_lobby: Dictionary) -> void: _client.links._enter_lobby_world(), CONNECT_ONE_SHOT)
	else:
		_client.links._enter_lobby_world()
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
		var id := _sim.place_building(owner, "wood_fence", _site + Vector2i(x, 0), {})
		_sim.data.buildings[id].progress = 100.0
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
	if not await _wait_for(wall_ready, "render the first-level fence"):
		return
	var wall: Node3D = _client.view._entities["buildings:" + _wall_id].node
	_client.view.snap_focus(Vector2(_site))
	_client.view.zoom_by(3.0)
	_client.pointer_position = _client.view.camera.unproject_position(wall.position + Vector3.UP * 1.1)
	_client.primary()
	var verbs: Array = _client.hud.interaction_keys.map(func(action: Array) -> String: return action[1])
	if not _check(verbs.slice(0, 2) == ["convert_gate", "install_fort_ladder"] and "post_wall_guard" not in verbs,
			"offer the stairs right below the gate, without archers: %s" % [verbs]):
		return
	if not _check(_client.active_building == _wall_id and _press("install_fort_ladder"), "click the wall and install through its menu"):
		return
	var ladder_ready := func() -> bool:
		return wall.find_child("PlayerWallStairs", true, false) != null and _button("ascend_fort") != null
	if not await _wait_for(ladder_ready, "show the installed ladder and ascent button"):
		return
	await create_timer(0.32).timeout
	var ladder: MeshInstance3D = _client.view._entities["buildings:" + _wall_id].fort_ladder_mesh
	var actor: Dictionary = _client.view._entities["players:" + _client.own_id]
	var rig: Skeleton3D = actor.visual.get_meta(Avatar.RIG_META, null)
	var node: Node3D = actor.node
	var ground := _ground_height()
	var exit := Ladder.exit_point(Vector2(_site), Vector2(foot))
	if not _check(_feedback == "fort_ladder_installed" and rig != null and ladder.mesh.get_surface_count() == 1
			and ladder.mesh.get_aabb().position.z <= Ladder.HALF_WIDTH
			and ladder.mesh.get_aabb().end.z >= Ladder.LOWER + Ladder.WIDTH * 0.49
			and ladder.global_position.is_equal_approx(Vector3(_site.x, ground, _site.y))
			and _press("ascend_fort"), "render both stair flights as one mesh and ascend through the menu"):
		return
	if not await _watch_climb(actor, rig, false):
		return
	if not _check(_hero.get("fort_stand") == _wall_id and is_equal_approx(node.position.y, _deck_height())
			and _client.panel.is_empty() and _feedback == "fort_ladder_ascending", "finish the animation and stand on the wall"):
		return
	_client._open_building_use(_wall_id)
	if not _check(_press("descend_fort"), "descend through the wall menu"):
		return
	if not await _watch_climb(actor, rig, true):
		return
	if not _check(not _hero.has("fort_stand") and is_equal_approx(node.position.y, _client.view._ground(exit).y)
			and Sim.position(_hero).is_equal_approx(exit) and actor.animation.is_playing()
			and _feedback == "fort_ladder_descending", "finish the descent and restore locomotion (position %s, ground %.3f, pose %s, server %s, expected %s)" % [
				node.position, _ground_height(), actor.animation.current_animation, Sim.position(_hero), foot]):
		return
	var walk := InputEventKey.new()
	walk.physical_keycode = KEY_S
	walk.keycode = KEY_S
	walk.pressed = true
	Input.parse_input_event(walk)
	var moved := await _wait_for(func() -> bool: return Sim.position(_hero).distance_to(exit) > 0.3, "move again using regular game input")
	walk.pressed = false
	Input.parse_input_event(walk)
	if not moved:
		return
	print("FORT_LADDER_VIEW_OK attachment, UI actions, two flights, turn and walking gait, landing and restored locomotion")
	quit()

func _watch_climb(actor: Dictionary, rig: Skeleton3D, down: bool) -> bool:
	if not await _wait_for(func() -> bool: return actor.has("fort_climb"), "start the climb animation"):
		return false
	var node: Node3D = actor.node
	var previous := node.position.y
	var reached_middle := false
	var headings := {}
	var turn := false
	var opposite_steps := {}
	var captured := false
	var images := 0
	# Three seconds of climbing must fit on fast headless clients as well.
	var timeout := create_timer(6.0)
	while actor.has("fort_climb") and timeout.time_left > 0.0:
		await process_frame
		# The land under a new wall settles in the background, sometimes right during the climb.
		var ground := _ground_height()
		var deck := _deck_height()
		var height := node.position.y
		if height < ground + 0.24 or height > deck - 0.22:
			previous = height
			continue
		if not _check(height <= previous + 0.035 if down else height >= previous - 0.035, "move smoothly in the requested vertical direction"):
			return false
		previous = height
		reached_middle = true
		if absf(sin(actor.heading)) > 0.8 and actor.animation.current_animation == &"Walk":
			headings[sin(actor.heading) > 0.0] = true
		if absf(height - (ground + deck) * 0.5) < 0.035 and node.position.x - _site.x > Ladder.END_X:
			turn = true
		opposite_steps[_bone_height(rig, "FootL") > _bone_height(rig, "FootR")] = true
		if not captured and absf(height - lerpf(ground, deck, 0.76 if down else 0.25)) < 0.10:
			captured = true
			if not _output.is_empty() and DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				var image := root.get_texture().get_image()
				var path := _output.path_join("descend.png" if down else "ascend.png")
				if image != null and image.save_png(path) == OK:
					images += 1
	return _check(not actor.has("fort_climb") and reached_middle and turn and headings.size() == 2 and opposite_steps.size() == 2
		and (_output.is_empty() or DisplayServer.get_name() == "headless" or images == 1), "walk along both flights, turn on landing, then finish")

func _ground_height() -> float:
	return _client.view._ground(Vector2(_site + Vector2i.DOWN)).y

func _deck_height() -> float:
	return _client.view._entities["buildings:" + _wall_id].visual.get_node("Visual").global_position.y + Sim.Fortifications.WALK_HEIGHT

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
