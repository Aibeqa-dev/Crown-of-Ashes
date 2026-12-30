extends SceneTree
## A fence, its corners and gates run down a slope as one line, without steps between the sections and light under them.
## godot --headless --path . -s tests/fence_slope_smoke.gd
## Draw the steepest places into PNG files: godot --path . --resolution 1280x720 -s tests/fence_slope_smoke.gd -- --out=/some/folder

const WorldScene = preload("res://World3D.tscn")
const World = preload("res://scripts/world_system.gd")
const Hills = preload("res://GraphicsOverhaul/Terrain/hills.gd")
const Placement = preload("res://scripts/building_placement.gd")
const FenceLine = preload("res://scripts/fence_line.gd")
const Forts = preload("res://scripts/fortifications.gd")
const HALF := FenceLine.HALF_WIDTH
const LENGTH := 14
const SIDE := 5
const GATE := 4
const PLACES := 4
## Rounding allowed at a joint.
const TOUCH := 0.002

var view: Node3D
var world: RefCounted
var out := ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	world = World.new(1848)
	view = WorldScene.instantiate()
	root.add_child(view)
	view.setup(world)
	view.set_display_preferences("high", false, "E")
	view.set_process(false)
	# The same hills as in the game, which adds them only with a video card.
	var hills := Hills.new()
	hills.setup(1848)
	view._terrain.set_hills(hills)
	view._surface_revision += 1
	if not check(is_equal_approx(2.0 * HALF, 0.92) and is_equal_approx(Forts.WallLadder.HALF_WIDTH * 2.0, 1.24), "a broad deck on a single-tile footing"):
		return
	var places := steep_places()
	if not check(places.size() == PLACES, "find steep ground"):
		return
	if not check(places[0][0] > 2.0, "the ground is steep enough to tell"):
		return
	for index in places.size():
		var start: Vector2i = places[index][1]
		var along: Vector2i = places[index][2]
		var frame := {"game_time": 0.0, "calendar_time": 100.0, "buildings": line(start, along, "stone_fence" if index == 3 else "wood_fence")}
		view.snap_focus(Vector2(start) + Vector2(along) * LENGTH * 0.5)
		view.set_snapshot(frame, "")
		if not check_line(frame.buildings, "place %d" % index):
			return
		if not out.is_empty():
			await draw("fence_%d.png" % index)
		# The same section once more, after its neighbour became a corner and turned back.
		frame.buildings["extra"] = fence(start + along * 8 + side_of(along), "wood_fence")
		view.set_snapshot(frame, "")
		if not check_line(frame.buildings, "place %d with a branch" % index):
			return
		frame.buildings.erase("extra")
		view.set_snapshot(frame, "")
		if not check_line(frame.buildings, "place %d without the branch" % index):
			return
		frame.buildings = {}
		view.set_snapshot(frame, "")
		if not check_preview(start, along):
			return
	print("FENCE_SLOPE_SMOKE_OK wide walls, clear decks, joints, corners, gates and preview over %.2f of climb and fall in one row" % places[0][0])
	quit(0)

func line(start: Vector2i, along: Vector2i, kind: String) -> Dictionary:
	var buildings := {}
	for index in LENGTH:
		if absi(index - GATE) != 1:
			buildings["row%d" % index] = fence(start + along * index, kind)
	buildings["row%d" % GATE].merge({"gate_axis": "x" if along.x != 0 else "z", "gate_span": 3, "gate_open": false})
	for index in range(1, SIDE):
		buildings["side%d" % index] = fence(start + side_of(along) * index, kind)
	return buildings

func side_of(along: Vector2i) -> Vector2i:
	return Vector2i(along.y, along.x)

func fence(cell: Vector2i, kind: String) -> Dictionary:
	return {"x": cell.x, "y": cell.y, "type": kind, "progress": 100.0, "owner": ""}

## Free rows that climb and fall the most, far from one another.
func steep_places() -> Array:
	var found := []
	for y in range(-3, 4):
		for x in range(-3, 4):
			var middle := Vector2i(x, y) * 16
			view._terrain.recenter(Vector2(middle) - Vector2.ONE * 24, Vector2(middle) + Vector2.ONE * 24)
			var best := []
			for along: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
				for offset in Placement.cells(Vector2i(-8, -8), Vector2i(16, 16)):
					var start: Vector2i = middle + offset
					var steepest := 0.0
					for index in LENGTH:
						if not world.is_buildable(start + along * index) or index < SIDE and not world.is_buildable(start + side_of(along) * index):
							steepest = -1.0
							break
						steepest += absf(view._terrain.height_at(Vector2(start + along * (index + 1)))
							- view._terrain.height_at(Vector2(start + along * index)))
					if steepest > 0.0 and (best.is_empty() or steepest > best[0]):
						best = [steepest, start, along]
			if not best.is_empty():
				found.append(best)
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	return found.slice(0, PLACES)

func check_line(buildings: Dictionary, label: String) -> bool:
	var joints := {}
	for id: String in buildings:
		var entity: Dictionary = view._entities.get("buildings:" + id, {})
		if not check(not entity.is_empty(), "%s: %s is drawn" % [label, id]):
			return false
		if not check_section(entity.visual, joints, entity.gate_span, "%s: %s" % [label, id]):
			return false
	return check(joints.size() > buildings.size(), label + ": the sections share joints")

## Every piece of a section ends at the height at which the other piece at the same edge does, and stands in the ground.
func check_section(section: Node3D, joints: Dictionary, span: int, label: String) -> bool:
	var wall := section.has_method("has_junction")
	var corner: bool = wall and section.has_junction()
	if wall and not check_wall(section, corner, label):
		return false
	var pieces := []
	if corner:
		var center := Transform3D(section.global_basis, section._full.global_position)
		if not check_ground(center, -HALF, HALF, true, label):
			return false
		for arm: Node3D in section._arms:
			pieces.append([arm.global_transform, -0.5, 0.5])
	else:
		pieces.append([section.get_node("Visual").global_transform, -0.5 * span, 0.5 * span])
	for piece: Array in pieces:
		var transform: Transform3D = piece[0]
		if not check(transform.basis.y.normalized().is_equal_approx(Vector3.UP), label + " keeps its posts upright"):
			return false
		if not check_ground(transform, piece[1], piece[2], wall, label):
			return false
		# Only the outer end of a corner arm touches a neighbouring tile.
		var ends := [piece[2]] if corner else [piece[1], piece[2]]
		for end in ends:
			var at := transform * Vector3(end, 0.0, 0.0)
			var key := Vector2i((Vector2(at.x, at.z) * 2.0).round())
			if not check(absf(float(joints.get(key, at.y)) - at.y) < TOUCH, label + " makes a step of %.3f" % (at.y - float(joints.get(key, at.y)))):
				return false
			joints[key] = at.y
	return true

func check_ground(transform: Transform3D, left: float, right: float, wall: bool, label: String) -> bool:
	var sides := [-HALF, 0.0, HALF] if wall else [0.0]
	for side: float in sides:
		for step in 17:
			var at := transform * Vector3(lerpf(left, right, step / 16.0), 0.0, side)
			var under := at.y - float(view._terrain.height_at(Vector2(at.x, at.z)))
			if not check(under < TOUCH + 0.01, label + " hangs %.3f over the ground at %s" % [under, at]):
				return false
	return true

func check_wall(section: Node3D, corner: bool, label: String) -> bool:
	var full: MeshInstance3D = section._full
	var bounds := full.transform * full.get_aabb()
	if not check(bounds.size.x >= 2.0 * HALF - TOUCH and bounds.size.z >= 2.0 * HALF - TOUCH,
			label + " spans the footing: " + str(bounds.size)):
		return false
	if not corner:
		if not check(absf(bounds.size.z - Forts.WallLadder.HALF_WIDTH * 2.0) < TOUCH and absf(bounds.size.x - 1.0) < TOUCH,
				label + " broad deck: " + str(bounds.size)):
			return false
		for side: float in [-0.4, 0.4]:
			if not check_deck(full, Vector3(-0.5, 0, side), Vector3(0.5, 0, side), label):
				return false
		if not check(absf(bounds.end.y - Forts.WALK_HEIGHT - 0.26) < TOUCH, label + " has raised battlements"):
			return false
		return check_deck(full, Vector3.LEFT * 0.5, Vector3.RIGHT * 0.5, label)
	for arm: Node3D in section._arms:
		var outer := arm.global_transform * (Vector3.RIGHT * 0.5) - section.global_position
		outer.y = 0.0
		if not check(absf(outer.length() - 0.5) < TOUCH, label + " reaches the neighbouring tile"):
			return false
		var joint := full.global_position + outer.normalized() * HALF
		var inner := arm.global_transform * (Vector3.LEFT * 0.5)
		if not check(inner.distance_to(joint) < TOUCH, label + " joins the corner deck at " + str(joint)):
			return false
		if not check_deck(full, Vector3.ZERO, full.to_local(joint), label):
			return false
		var strip: MeshInstance3D = view._meshes(arm)[0]
		if not check_deck(strip, strip.to_local(inner), strip.to_local(arm.global_transform * (Vector3.RIGHT * 0.5)), label):
			return false
	return true

## Probe the actual mesh from above. A gap or a battlement across the path breaks the walk.
func check_deck(part: MeshInstance3D, start: Vector3, finish: Vector3, label: String) -> bool:
	var triangles := part.mesh.generate_triangle_mesh()
	for step in range(1, 20):
		var foot := start.lerp(finish, step / 20.0) + Vector3.UP * Forts.WALK_HEIGHT
		var hit := triangles.intersect_segment(foot + Vector3.UP, foot + Vector3.DOWN)
		if not check(not hit.is_empty() and foot.distance_to(hit.position) < TOUCH,
				label + " has a clear deck at " + str(part.global_transform * foot)):
			return false
	return true

func check_preview(start: Vector2i, along: Vector2i) -> bool:
	var path: Array[Vector2i] = []
	for index in LENGTH:
		path.append(start + along * index)
	view.set_fence_preview(path, "wood_fence", true)
	var joints := {}
	for part in view._preview.get_children():
		if part.has_method("has_junction") and not check_section(part, joints, 1, "preview"):
			return false
	view.clear_preview()
	return check(joints.size() == LENGTH + 1, "the preview draws the same line")

func draw(title: String) -> void:
	view.set_process(true)
	view.reset_zoom()
	view.zoom_by(view._zoom / 9.0)
	view.camera.size = view._zoom
	for _index in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(title))
	view.set_process(false)
	print("drawn ", title)

func check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("FENCE_SLOPE_SMOKE_FAILED ", label)
		quit(1)
	return condition
