extends RefCounted
## The ghost of a building before it is placed, and the paint over one that is to be pulled down.

const World = preload("res://scripts/world_system.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const FENCE_SCENE = preload("res://FenceSegment.tscn")

var _demolition_stamp := []
var _preview_cell := Vector2i.MAX
var _preview_type := ""
var _preview_valid := false
var _preview_surface_revision := -1
var _preview_connections: Array[Vector2i] = []
var _view: Node3D

func _init(view: Node3D) -> void:
	_view = view

func set_preview(cell: Vector2i, kind: String, valid: bool, turns: int = 0) -> void:
	var fence := Placement.is_fence(kind)
	var connections: Array[Vector2i] = []
	if fence:
		connections = _view._fence_connections(cell)
	if _preview_cell == cell and _preview_type == kind and _preview_valid == valid \
			and _view._preview_turns == turns and _preview_connections == connections \
			and _preview_surface_revision == _view._surface_revision:
		return
	clear_preview()
	var definition: Resource = Economy.BUILDINGS.get(kind)
	if definition == null or not _view._world.contains_cell(cell):
		return
	_preview_cell = cell
	_preview_type = kind
	_preview_valid = valid
	_view._preview_turns = turns
	_preview_connections = connections
	_preview_surface_revision = _view._surface_revision
	_view._preview = Node3D.new()
	_view._preview.name = "BuildingPreview"
	_view.add_child(_view._preview)
	var tint := Color("82cf9490") if valid else Color("e7796790")
	var original_size: Vector2i = definition.footprint
	var footprint := Placement.rotated_size(original_size, turns)
	for square in Placement.cells(cell, footprint):
		_view._preview.add_child(_view._surface_tile(Vector2(square), 0.96, tint, 0.025))
	var holder := Node3D.new()
	holder.position = _view._ground(_view._foundation(Vector2(cell), footprint))
	_view._preview.add_child(holder)
	var model_id: String = _view._models.building_model(kind, true)
	var ghost: Node3D
	if fence:
		ghost = FENCE_SCENE.instantiate()
		holder.add_child(ghost)
		ghost.setup(_view._models, model_id, _view.FENCE_HEIGHT, false, false)
		holder.rotation.y = _view._fence_yaw(connections, turns)
		ghost.set_connections(connections, _view._outer_edge(holder, cell))
		_view._lay_fence(ghost, holder, cell, connections)
	else:
		var entrance := Vector2(cell + Placement.rotated_offset(definition.entrance, original_size, turns))
		_view._preview.add_child(_view._surface_tile(entrance, 0.72, Color("e7c879b0") if valid else tint, 0.032))
		ghost = _view._models.instantiate_model(model_id)
		if ghost == null:
			return
		_view._models.fit_model(ghost, Vector2(original_size) * 0.97, _view._building_height(kind, footprint), false, _view._largest_model(kind, model_id))
		holder.rotation.y = Placement.building_yaw(turns)
		holder.add_child(ghost)
	var material: StandardMaterial3D = _view._flat_material(tint.lightened(0.16))
	for mesh in _view._meshes(ghost):
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Paints the building that a click would take down: red when it can go, grey when it cannot.
func set_demolition(id: String, allowed: bool) -> void:
	var entity: Dictionary = _view._entities.get("buildings:" + id, {})
	var record: Dictionary = _view._frame.get("buildings", {}).get(id, {})
	if entity.is_empty() or record.is_empty():
		clear_preview()
		return
	# The model changes while people build, and the mark follows it.
	var stamp := [id, allowed, entity.visual.get_instance_id(), Placement.building_cells(record), _view._surface_revision]
	if _demolition_stamp == stamp:
		return
	clear_preview()
	_demolition_stamp = stamp
	_view._preview = Node3D.new()
	_view._preview.name = "DemolitionMark"
	_view.add_child(_view._preview)
	var tint := Color("e0452ea0") if allowed else Color("8c8c8c90")
	for cell in Placement.building_cells(record):
		_view._preview.add_child(_view._surface_tile(Vector2(cell), 0.96, tint, 0.03))
	var paint: StandardMaterial3D = _view._flat_material(tint)
	paint.albedo_color.a = 0.45
	paint.grow = true
	paint.grow_amount = 0.015
	_view._wrap(_view._meshes(entity.visual), paint, _view._preview)

## The building that is drawn under the pointer, or the one that covers the cell on the ground.
func building_under_cursor(screen_point: Vector2) -> String:
	var hit: String = _view.picks.building_attack_target(screen_point).get("id", "")
	return hit if not hit.is_empty() else _view.picks.building_at_point(_view.pick_map(screen_point))

func clear_preview() -> void:
	_demolition_stamp = []
	_preview_cell = Vector2i.MAX
	_preview_type = ""
	_view._preview_line = [] as Array[Vector2i]
	if is_instance_valid(_view._preview):
		_view._preview.hide()
		_view._preview.queue_free()
		_view._preview = null

func set_fence_preview(path: Array[Vector2i], kind: String, valid: bool) -> void:
	if _view._preview_line == path and _preview_type == kind and _preview_valid == valid \
			and _preview_surface_revision == _view._surface_revision:
		return
	clear_preview()
	_view._preview_line = path
	_preview_type = kind
	_preview_valid = valid
	_preview_surface_revision = _view._surface_revision
	_view._preview = Node3D.new()
	_view._preview.name = "FenceLinePreview"
	_view.add_child(_view._preview)
	var tint := Color("82cf9490") if valid else Color("e7796790")
	var material: StandardMaterial3D = _view._flat_material(tint.lightened(0.16))
	var model_id: String = _view._models.building_model(kind, true)
	for cell in path:
		_view._preview.add_child(_view._surface_tile(Vector2(cell), 0.96, tint, 0.025))
		var connections: Array[Vector2i] = _view._fence_connections(cell)
		for direction in World.DIRECTIONS:
			if cell + direction in path and direction not in connections:
				connections.append(direction)
		var ghost: Node3D = FENCE_SCENE.instantiate()
		ghost.position = _view._ground(Vector2(cell))
		ghost.rotation.y = _view._fence_yaw(connections, 0)
		_view._preview.add_child(ghost)
		ghost.setup(_view._models, model_id, _view.FENCE_HEIGHT, false, false)
		ghost.set_connections(connections, _view._outer_edge(ghost, cell))
		_view._lay_fence(ghost, ghost, cell, connections)
		for mesh in _view._meshes(ghost):
			mesh.material_override = material
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
