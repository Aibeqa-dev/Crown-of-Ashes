extends SceneTree

const Main = preload("res://Game3D.tscn")
const WorldScene = preload("res://World3D.tscn")
const World = preload("res://scripts/world_system.gd")
const Models = preload("res://scripts/world_models_3d.gd")
const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Placement = preload("res://scripts/building_placement.gd")
const NONE := Vector2i.MAX

var client: Node
var sim: RefCounted
var owner: String

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var main := Main.instantiate()
	root.add_child(main)
	client = main.get_node("Client")
	client.session.lobby_updated.connect(func(_state: Dictionary) -> void: client._enter_lobby_world(), CONNECT_ONE_SHOT)
	if not await wait_for(func() -> bool: return not client.frame.is_empty(), "start the world"):
		return
	sim = client.session.simulation
	owner = client.own_id
	if not await check_build_rotation():
		return
	if not check_fence_and_camera():
		return
	print("BUILD_ROTATION_OK rotated preview, paid placement, entrances, saved footprints, fence joints, gates and close camera follow")
	client._quit_client()

func check_build_rotation() -> bool:
	for design: Resource in Sim.BUILDINGS.values():
		for turns in range(4):
			var size := Placement.rotated_size(design.footprint, turns)
			var occupied := Placement.cells(Vector2i.ZERO, size)
			var mapped: Array[Vector2i] = []
			for tile in Placement.cells(Vector2i.ZERO, design.footprint):
				mapped.append(Placement.rotated_offset(tile, design.footprint, turns))
			if not check(mapped.size() == occupied.size() and occupied.all(
					func(tile: Vector2i) -> bool: return tile in mapped),
					"rotate the full footprint of %s through %d turns" % [design.kind, turns]):
				return false
			if not check(Placement.rotated_offset(design.entrance, design.footprint, turns) not in occupied,
					"every rotated entrance remains outside its footprint"):
				return false

	var player: Dictionary = sim.data.players[owner]
	var spawn := Vector2i(player.spawn_x, player.spawn_y)
	var altar: String = sim.place_building(sim.settlement_owner(owner), "settlement_center", spawn, {})
	var center: Dictionary = sim.data.buildings[altar]
	center.progress = 100.0
	sim.building_finished(center)
	var kind := "washhouse"
	var cell := find_rectangular_site(spawn)
	if not check(cell != NONE, "find a rectangular site with both entrances clear"):
		return false
	var entry := cell + Vector2i.LEFT
	player.x = entry.x
	player.y = entry.y
	var well: Vector2i = sim.entrance_of(center) + Vector2i.RIGHT
	if well in [cell, entry, cell + Vector2i.RIGHT, cell + Vector2i.DOWN]:
		well += Vector2i.DOWN * 3
	var well_id: String = sim.place_building(sim.settlement_owner(owner), "well", well, {})
	sim.data.buildings[well_id].progress = 100.0
	# Simulate the prerequisite and payment without waiting for unrelated work orders.
	for item: String in Sim.BUILDINGS[kind].cost():
		Pack.add(player.bag, item, Sim.BUILDINGS[kind].cost()[item])
	var ready_to_build := func() -> bool:
		return bool(client.frame.completed.get("well", false)) and client.player_position().is_equal_approx(Vector2(entry))
	if not await wait_for(ready_to_build, "replicate the prerequisite and the player position"):
		return false
	client._ui_action("select_build", kind)
	client.view.snap_focus(Vector2(entry))
	client.pointer_position = client.view.camera.unproject_position(client.view._ground(Vector2(cell)))
	if not check(client.placement_code(cell).is_empty(), "the unrotated preview accepts this site"):
		return false
	var key := InputEventKey.new()
	key.keycode = KEY_Q
	key.physical_keycode = KEY_Q
	key.pressed = true
	root.push_input(key, true)
	if not await wait_for(func() -> bool: return client.view._preview_turns == 1, "Q rotates the visible preview"):
		return false
	var preview: Node3D = client.view._preview
	var holder: Node3D = preview.get_child(2)
	var entrance_marker: Node3D = preview.get_child(3)
	if not check(preview.get_child(1).position.is_equal_approx(client.view._ground(Vector2(cell + Vector2i.RIGHT)))
			and entrance_marker.position.is_equal_approx(client.view._ground(Vector2(entry)))
			and is_equal_approx(holder.rotation.y, -PI * 0.5), "preview rotates footprint, entrance marker and model together"):
		return false
	client.primary()
	if not await wait_for(func() -> bool: return sim.footprint.has(cell), "place the rotated building through the client"):
		return false
	var id: String = sim.footprint[cell]
	var record: Dictionary = sim.data.buildings[id]
	if not check(record.turns == 1 and Placement.size_of(record) == Vector2i(2, 1)
			and sim.entrance_of(record) == entry and sim.footprint.get(cell + Vector2i.RIGHT) == id
			and sim.footprint.get(cell + Vector2i.DOWN) != id, "the server indexes the same cells and entrance"):
		return false
	record.progress = 100.0
	if not await wait_for(func() -> bool: return client.view._entities.get("buildings:" + id, {}).get("spec") == Models.BUILDINGS[kind],
			"show the finished rotated building"):
		return false
	var actual: Node3D = client.view._entities["buildings:" + id].node
	if not check(is_equal_approx(actual.rotation.y, Placement.building_yaw(1)) and sim.near_entrance(player, record),
			"the finished model keeps its rotation and the new entrance works"):
		return false
	if not check(sim.save() == OK, "save the rotated construction"):
		return false
	var loaded := Sim.new()
	return check(loaded.open(0, sim.save_path).is_empty() and loaded.footprint.get(cell + Vector2i.RIGHT) == id
			and loaded.entrance_of(loaded.data.buildings[id]) == entry and loaded.data.buildings[id].turns == 1,
			"restore orientation, occupancy and entrance from the save")

func check_fence_and_camera() -> bool:
	var view := WorldScene.instantiate()
	root.add_child(view)
	view.setup(World.new(1848))
	view.set_process(false)
	view.snap_focus(Vector2.ZERO)
	var frame := {"game_time": 0.0, "players": {"focus": {"x": 0.0, "y": 0.0}}, "buildings": {
		"center": fence(Vector2i.ZERO, "wood_fence"),
		"east": fence(Vector2i.RIGHT, "wood_fence"),
		"south": fence(Vector2i.DOWN, "stone_fence"),
	}}
	view.set_snapshot(frame, "focus")
	var corner: Node3D = view._entities["buildings:center"].visual
	if not check(corner.has_junction() and corner._arms.size() == 2 and corner._shapes.size() == 2,
			"wood and stone sections form a physical and visual elbow"):
		return false
	for arm: Node3D in corner._arms:
		var outer_edge: Vector3 = arm.transform * Vector3(0.5, 0, 0)
		if not check(is_equal_approx(Vector2(outer_edge.x, outer_edge.z).length(), 0.5),
				"the corner arm meets the neighboring tile boundary"):
			return false
	frame.buildings.west = fence(Vector2i.LEFT, "wood_fence")
	view.set_snapshot(frame, "focus")
	if not check(corner._arms.size() == 3, "adding a section makes a T junction"):
		return false
	frame.buildings.north = fence(Vector2i.UP, "wood_fence")
	view.set_snapshot(frame, "focus")
	if not check(corner._arms.size() == 4, "adding the opposite section makes a crossroads"):
		return false
	frame.buildings.south.gate_axis = "x"
	frame.buildings.south.gate_open = true
	view.set_snapshot(frame, "focus")
	if not check(corner._arms.size() == 3, "a perpendicular fence does not protrude into an open gate"):
		return false
	frame.buildings.erase("north")
	view.set_snapshot(frame, "focus")
	if not check(not corner.has_junction(), "removing branches restores a full straight connection"):
		return false
	frame.buildings = {}
	view.set_snapshot(frame, "focus")
	view.follow_player()
	for sample in range(1, 13):
		frame.game_time = sample * 0.16
		frame.players.focus.x = sample * 0.48
		view.set_snapshot(frame, "focus")
		view.zoom_by(1.15)
		for render_frame in range(10):
			var actor: Node3D = view._entities["players:focus"].node
			var before := actor.position.x
			view._process(0.016)
			var screen: Vector2 = view.camera.unproject_position(actor.position + Vector3.UP * 0.45)
			if not check(absf(actor.position.x - before - 0.048) < 0.001
					and screen.distance_to(root.get_visible_rect().get_center()) < 0.05,
					"close camera stays on the continuously interpolated player between snapshots"):
				return false
	if not check(view.camera.size < 7.0 and view._region.x >= 1, "test close zoom and follow across a streaming boundary"):
		return false
	view.set_focus(Vector2(12, 6))
	view._process(0.05)
	var detached_center: Vector2 = view._camera_center
	view.queue_free()
	return check(detached_center.y > 0.1, "strategy camera can pan away from the player")

func find_rectangular_site(spawn: Vector2i) -> Vector2i:
	for y in range(-5, 6):
		for x in range(-5, 6):
			var candidate := spawn + Vector2i(x, y)
			var offsets := [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN * 2, Vector2i.DOWN]
			if offsets.all(func(offset: Vector2i) -> bool: return sim.can_build_at(candidate + offset)):
				return candidate
	return NONE

func fence(cell: Vector2i, kind: String) -> Dictionary:
	return {"x": cell.x, "y": cell.y, "type": kind, "progress": 100.0, "owner": "focus"}

func wait_for(predicate: Callable, label: String) -> bool:
	for attempt in 75:
		if predicate.call():
			return true
		await create_timer(0.04).timeout
	return check(false, label)

func check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("BUILD_ROTATION_FAILED ", label)
		quit(1)
	return condition
