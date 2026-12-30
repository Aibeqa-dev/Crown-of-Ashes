extends SceneTree

const Main = preload("res://Game3D.tscn")
const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Models = preload("res://scripts/world_models_3d.gd")
const Navigation = preload("res://scripts/gate_navigation_3d.gd")
const Gate = preload("res://GateSegment.tscn")
const Gatehouse = preload("res://scripts/gatehouse_3d.gd")
const View = preload("res://scripts/world_view_3d.gd")
const NONE := Vector2i.MAX

class Corridor:
	var samples := 0
	func is_walkable(tile: Vector2i) -> bool:
		samples += 1
		return absi(tile.x) <= 1 and absi(tile.y) <= 2

var client: Node
var sim: RefCounted
var owner: String
var player: Dictionary
var center: Vector2i
var gate_id: String
var feedback: String

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var main := Main.instantiate()
	root.add_child(main)
	client = main.get_node("Client")
	client.session.lobby_updated.connect(func(_state: Dictionary) -> void: client._enter_lobby_world(), CONNECT_ONE_SHOT)
	if not await wait_for(func() -> bool: return not client.frame.is_empty(), "start the local 3D client"):
		return
	sim = client.session.simulation
	owner = client.own_id
	player = sim.data.players[owner]
	client.session.feedback.connect(func(code: String) -> void: feedback = code)
	var spawn := Vector2i(player.spawn_x, player.spawn_y)
	center = clear_row(spawn)
	if not check(center != NONE, "find clear land for a fence and both approaches"):
		return
	sim.data.settlements[sim.settlement_owner(owner)] = {"x": center.x, "y": center.y}
	gate_id = build(center, "wood_fence")
	var left := build(center + Vector2i.LEFT, "wood_fence")
	var right := build(center + Vector2i.RIGHT, "wood_fence")
	stand(center + Vector2i.DOWN)
	if not check(sim.convert_gate(sim.settlement_owner(owner), player, left) == "gate_straight_required"
			and sim.convert_gate("another_owner", player, gate_id) == "denied"
			and sim.convert_gate(sim.settlement_owner(owner), player, gate_id) == "cost", "reject an end, another owner's fence, and missing materials"):
		return
	var corner := build(center + Vector2i.DOWN, "wood_fence")
	if not check(Placement.gate_axis(sim.data.buildings[gate_id], sim.data.buildings, sim.footprint).is_empty(),
			"reject a T-junction"):
		return
	sim.data.buildings.erase(corner)
	sim.footprint.erase(center + Vector2i.DOWN)
	sim.by_owner[sim.settlement_owner(owner)].erase(corner)
	var fork := build(center + Vector2i.RIGHT + Vector2i.DOWN, "wood_fence")
	if not check(sim.convert_gate(sim.settlement_owner(owner), player, gate_id) == "gate_straight_required", "preserve a corner at the edge of the gate"):
		return
	sim.data.buildings.erase(fork)
	sim.footprint.erase(center + Vector2i.RIGHT + Vector2i.DOWN)
	sim.by_owner[sim.settlement_owner(owner)].erase(fork)
	sim.data.buildings[right].progress = 50.0
	if not check(sim.convert_gate(sim.settlement_owner(owner), player, gate_id) == "gate_straight_required", "require finished neighbors"):
		return
	sim.data.buildings[right].progress = 100.0

	var key := "buildings:" + gate_id
	if not await wait_for(func() -> bool: return client.view._entities.has(key), "render the finished fence"):
		return
	var fence: Node3D = client.view._entities[key].node
	client.view.snap_focus(Vector2(center))
	# The new fence has just requested a terrain rebuild on a worker. Compare
	# both transforms on the same ground, including its vertical coordinate.
	var terrain = client.view._terrain
	var chunk: Vector2i = terrain._chunk_at(Vector2(center))
	if not await wait_for(func() -> bool:
		return terrain.has_ground(Vector2(center)) and chunk not in terrain._stale \
			and (terrain._job_id < 0 or terrain._job.at != chunk),
		"finish grading the ground under the three original fence bays"):
		return
	var before := fence.transform
	client.pointer_position = client.view.camera.unproject_position(fence.position + Vector3.UP * 1.1)
	client.primary()
	if not check(client.active_building == gate_id and client.view._building_selection.visible,
			"click the fence and highlight its cell"):
		return
	if not check(action_button("convert_gate") != null and action_button("convert_gate").disabled, "show a disabled conversion button without materials"):
		return
	for item: String in Placement.GATE_COSTS.wood_fence:
		Pack.add(player.bag, item, Placement.GATE_COSTS.wood_fence[item])
	if not await wait_for(func() -> bool: return not action_button("convert_gate").disabled, "enable the conversion after gathering materials"):
		return
	action_button("convert_gate").pressed.emit()
	if not await wait_for(func() -> bool: return client.view._entities[key].spec == "gate", "send the conversion through the interface"):
		return
	var gate: Node3D = client.view._entities[key].visual
	if not check(feedback == "gate_converted" and before.is_equal_approx(client.view._entities[key].node.transform)
			and sim.footprint[center] == gate_id and sim.footprint[center + Vector2i.LEFT] == gate_id
			and sim.footprint[center + Vector2i.RIGHT] == gate_id and not sim.data.buildings.has(left)
			and not sim.data.buildings.has(right) and is_equal_approx(gate.barrier.shape.size.x, 3.0)
			and is_equal_approx(gate.barrier.shape.size.y, View.WIDE_GATE_HEIGHT)
			and Pack.summary(player.bag).wood == 0 and Pack.summary(player.bag).rope == 0,
			"keep the center and heading, take over three cells and charge materials once"):
		return
	var gate_bounds := AABB()
	for mesh: MeshInstance3D in client.view._meshes(gate):
		# The gate leans with the slope, so measure it in its own axes.
		var box: AABB = gate.get_node("Visual").global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		gate_bounds = gate_bounds.merge(box) if gate_bounds.has_volume() else box
	if not check(absf(gate_bounds.size.x - 3.0) < 0.02 and is_equal_approx(gate_bounds.size.z, Gatehouse.DEPTH)
			and is_equal_approx(gate_bounds.end.y, View.FENCE_HEIGHT + Gatehouse.EXTRA_HEIGHT),
			"the gate spans three sections under a pitched roof (%s)" % gate_bounds):
		return
	var wing := center + Vector2i.RIGHT
	if not check(sim.convert_gate(sim.settlement_owner(owner), player, gate_id) == "denied" and not sim.can_move(Vector2(center))
			and not sim.can_move(Vector2(wing)) and not sim.can_move(Vector2(center + Vector2i.LEFT))
			and not gate.barrier.disabled and not gate.passage.enabled, "start closed across all lanes and reject repeat conversion"):
		return
	var resident := {"owner": sim.settlement_owner(owner), "x": wing.x, "y": wing.y - 1}
	sim.data.npcs["gate-test"] = resident
	if not check(sim.worker_system.order(sim.settlement_owner(owner), "gate-test", wing) == "territory", "a resident cannot route onto a closed wing"):
		return
	sim.data.npcs.erase("gate-test")

	action_button("gate_toggle").pressed.emit()
	if not await wait_for(func() -> bool: return gate.barrier.disabled and gate.passage.enabled,
			"open the collider and navigation link through the interface"):
		printerr("feedback=%s gate_open=%s approaches=%s shape_disabled=%s link_enabled=%s" % [
			feedback, sim.data.buildings[gate_id].gate_open, gate._approaches, gate.barrier.disabled, gate.passage.enabled])
		return
	sim.data.npcs["gate-test"] = resident
	if not check(sim.can_move(Vector2(center)) and not sim.navigation_blockers().has(center)
			and sim.can_move(Vector2(wing)) and sim.can_move(Vector2(center + Vector2i.LEFT))
			and sim.worker_system.order(sim.settlement_owner(owner), "gate-test", wing) == "ordered",
			"an open gate admits the player and the resident route through an outer lane"):
		return
	sim.worker_system.tick_worker(sim, "gate-test", resident, 0.4)
	if not check(Vector2i(Sim.position(resident)) == wing
			and sim.set_gate(sim.settlement_owner(owner), player, gate_id, false) == "gate_occupied", "a resident crosses onto the tile and protects the busy passage"):
		return
	sim.data.npcs.erase("gate-test")
	sim.worker_system.routes.erase("gate-test")
	await create_timer(0.32).timeout
	action_button("gate_toggle").pressed.emit()
	if not await wait_for(func() -> bool: return gate.barrier.disabled == false and gate.passage.enabled == false, "close the gate when clear"):
		return
	if not check(not sim.can_move(Vector2(center)) and sim.navigation_blockers().has(center), "restore the blocked waypoint"):
		return
	if not check(sim.set_gate(sim.settlement_owner(owner), player, gate_id, true) == "gate_opened" and sim.save() == OK, "save an open gate"):
		return
	var loaded := Sim.new()
	if not check(loaded.open(0, sim.save_path).is_empty() and loaded.footprint[center] == gate_id
			and loaded.data.buildings[gate_id].gate_axis == "x" and loaded.can_move(Vector2(wing))
			and loaded.footprint[wing] == gate_id, "restore the three-cell gate and its open state from disk"):
		return
	if not await verify_native_navigation():
		return
	if not verify_saved_single_gate():
		return
	if not verify_drag_preview():
		return
	print("GATE_SMOKE_OK clicking, price, transform, ownership, resident path, occupancy, reload, collision, link and animation")
	client._quit_client()

func verify_drag_preview() -> bool:
	client._ui_action("select_build", "wood_fence")
	var origin: Vector2i = center + Vector2i(-2, 2)
	var end: Vector2i = origin + Vector2i(2, 2)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	client.pointer_position = client.view.camera.unproject_position(Vector3(origin.x, 0.0, origin.y))
	client._unhandled_input(press)
	client.pointer_position = client.view.camera.unproject_position(Vector3(end.x, 0.0, end.y))
	client._physics_process(0.0)
	if not check(client.fence_drag_start == origin and client.view._preview_line == Placement.fence_path(origin, end, true),
			"hold LMB to draw a fence corner"):
		return false
	var alt := InputEventKey.new()
	alt.physical_keycode = KEY_ALT
	alt.pressed = true
	client._unhandled_input(alt)
	client._physics_process(0.0)
	if not check(client.view._preview_line == Placement.fence_path(origin, end, false),
			"Alt reroutes the fence from the same start to the same end"):
		return false
	client.clear_build()
	return check(client.fence_drag_start == Vector2i.MAX and client.view._preview_line.is_empty(), "cancel clears the line preview")

func verify_native_navigation() -> bool:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	root.add_child(viewport)
	var region := Navigation.new()
	viewport.add_child(region)
	var corridor := Corridor.new()
	var cells := {Vector2i.LEFT: "gate", Vector2i.ZERO: "gate", Vector2i.RIGHT: "gate"}
	region.update_tiles(corridor, Vector2i.ZERO, 4, cells)
	var full := corridor.samples
	corridor.samples = 0
	region.update_tiles(corridor, Vector2i.RIGHT, 4, cells)
	if not check(corridor.samples > 0 and corridor.samples < full and region.navigation_mesh.get_polygon_count() == 12,
			"the shifted disk reuses terrain and keeps both sides of the gate"):
		return false
	corridor.samples = 0
	region.invalidate_ground()
	region.update_tiles(corridor, Vector2i.RIGHT, 4, cells)
	if not check(corridor.samples == full, "a changed river or bridge invalidates the walkable cells"):
		return false
	var gate := Gate.instantiate()
	viewport.add_child(gate)
	gate.setup(Models.new(), View.WIDE_GATE_HEIGHT, 3)
	var gallery: MeshInstance3D = gate._model.get_node("Gallery")
	var triangles := gallery.mesh.generate_triangle_mesh()
	for plank in 18:
		var foot := Vector3((plank + 0.5) / 6.0 - 1.5, View.FENCE_HEIGHT, 0.0)
		var hit := triangles.intersect_segment(foot + Vector3.UP * 0.92, foot + Vector3.DOWN * 0.2)
		if not check(not hit.is_empty() and foot.distance_to(hit.position) < 0.002,
				"the clear gallery meets the wall walk at plank %s" % plank):
			return false
	var lanes: Array[int] = [1]
	gate.set_approaches(lanes)
	gate.set_open(false)
	var map := viewport.find_world_3d().navigation_map
	var from := Vector3(1.0, 0.0, -1.8)
	var target := Vector3(1.0, 0.0, 1.8)
	var same_side := Vector3(1.0, 0.0, -0.8)
	if not await wait_for(func() -> bool:
		var path := NavigationServer3D.map_get_path(map, from, same_side, true)
		return not path.is_empty() and path[-1].distance_to(same_side) < 0.1,
		"synchronize a route on one side of the native navigation region"):
		return false
	var start_path := NavigationServer3D.map_get_path(map, from, target, true)
	if not check(start_path.is_empty() or start_path[-1].distance_to(target) > 1.0,
			"the native region has two disconnected islands"):
		return false
	gate.set_open(true)
	var animation: AnimationPlayer = gate._animation
	if not check(animation != null and animation.current_animation == &"Open", "play the gate leaf clip"):
		return false
	animation.advance(1.0)
	for side: String in ["Left", "Right"]:
		var door: MeshInstance3D = gate._model.get_node(side + "/Door")
		var bounds := door.global_transform * door.get_aabb()
		if not check(bounds.end.z > 1.2 and (bounds.end.x < -1.17 or bounds.position.x > 1.17),
				side + " leaf swings clear of the outer lane"):
			return false
	if not await wait_for(func() -> bool:
		var path := NavigationServer3D.map_get_path(map, from, target, true)
		return not path.is_empty() and path[-1].distance_to(target) < 0.1,
		"the enabled NavigationLink3D reconnects the native path"):
		return false
	gate.set_open(false)
	if not await wait_for(func() -> bool:
		var path := NavigationServer3D.map_get_path(map, from, target, true)
		return path.is_empty() or path[-1].distance_to(target) > 1.0,
		"disabling the link breaks the native path again"):
		return false
	animation.advance(1.0)
	var plan: Array[Dictionary] = [{"side": 1, "length": 4, "near": 0.0, "far": 0.0}]
	if not check(gate.set_bridges(plan) and gate._material("timber") != null and gate._material("metal") != null,
			"the drawbridge takes its wood and iron from the gallery"):
		return false
	var deck: Node3D = gate._bridges[0]._deck
	var edge := deck.transform * Vector3(0.0, 0.07, 1.5)
	if not check(edge.y > 1.4 and edge.z > Gatehouse.DEPTH * 0.5, "raised bridge clears the projecting gallery"):
		return false
	gate.set_open(true, false)
	if not check(is_zero_approx(deck.rotation.x), "the open gate lowers the bridge to the opposite bank"):
		return false
	viewport.queue_free()
	return true

func verify_saved_single_gate() -> bool:
	var legacy := Sim.new()
	var path := "user://single-gate-upgrade-%d.json" % Time.get_ticks_usec()
	if not check(legacy.open(1848, path).is_empty(), "create an isolated legacy gate fixture"):
		return false
	var key := legacy.login(1, "single-gate-owner", "Строитель")
	var at := Vector2i(11, 10)
	var middle := put_legacy_fence(legacy, key, at)
	put_legacy_fence(legacy, key, at + Vector2i.UP)
	put_legacy_fence(legacy, key, at + Vector2i.DOWN)
	legacy.data.buildings[middle].gate_axis = "z"
	legacy.data.buildings[middle].gate_open = true
	var isolated_cell := at + Vector2i(5, 0)
	var isolated := put_legacy_fence(legacy, key, isolated_cell)
	legacy.data.buildings[isolated].gate_axis = "x"
	legacy.data.buildings[isolated].gate_open = false
	if not check(legacy.save() == OK, "save fixtures with original single-cell records"):
		return false
	var reopened := Sim.new()
	if not check(reopened.open(0, path).is_empty()
			and Placement.gate_span(reopened.data.buildings[middle]) == 3
			and reopened.footprint.get(at + Vector2i.UP) == middle
			and reopened.footprint.get(at + Vector2i.DOWN) == middle
			and reopened.open_gate_cells.has(at + Vector2i.DOWN)
			and Placement.gate_span(reopened.data.buildings[isolated]) == 1,
			"expand the old Z-axis gate safely and preserve the isolated one"):
		return false
	var player_id := reopened.login(1, "single-gate-owner", "Строитель")
	var mover: Dictionary = reopened.data.players[player_id]
	for direction: Vector2 in [Vector2.UP, Vector2.DOWN]:
		var start := Vector2(isolated_cell) - direction * 0.51
		mover.x = start.x
		mover.y = start.y
		mover.stamina = 100.0
		reopened.input_for(1, direction, true, false)
		reopened.advance(0.25)
		if not check(Sim.position(mover).is_equal_approx(start), "a long sprint step cannot skip a closed gate"):
			return false
	return true

func put_legacy_fence(legacy: RefCounted, key: String, cell: Vector2i) -> String:
	var id: String = legacy.place_building(legacy.settlement_owner(key), "stone_fence", cell, {})
	legacy.data.buildings[id].progress = 100.0
	return id

func clear_row(spawn: Vector2i) -> Vector2i:
	for y in range(-6, 7):
		for x in range(-6, 7):
			var cell := spawn + Vector2i(x, y)
			if [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN, Vector2i(1, 1), Vector2i(1, -1)].all(
					func(offset: Vector2i) -> bool: return sim.can_build_at(cell + offset)):
				return cell
	return NONE

func build(cell: Vector2i, kind: String) -> String:
	var id: String = sim.place_building(sim.settlement_owner(owner), kind, cell, {})
	sim.data.buildings[id].progress = 100.0
	return id

func stand(cell: Vector2i) -> void:
	player.x = cell.x
	player.y = cell.y

func action_button(verb: String) -> Button:
	var keys: Array = client.hud.interaction_keys
	for index in keys.size():
		if keys[index][1] == verb:
			return client.hud.interaction_actions.get_child(index)
	return null

func wait_for(predicate: Callable, label: String) -> bool:
	for attempt in 75:
		if predicate.call():
			return true
		await create_timer(0.04).timeout
	return check(false, label)

func check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("GATE_SMOKE_FAILED ", label)
		quit(1)
	return condition
