extends RefCounted
## The people and buildings chosen from above, and the rings that mark them.

const Placement = preload("res://scripts/building_placement.gd")

const STRATEGY_GROUPS := ["npcs", "buildings"]

var _strategy_markers: Dictionary[String, MeshInstance3D] = {}
var _view: Node3D

func _init(view: Node3D) -> void:
	_view = view

func select_strategy_targets(screen_point: Vector2, area: Rect2, dragged: bool) -> String:
	clear_strategy_selection()
	var owner: String = _view._frame.get("settlement_owner", _view._own_id)
	var ray_origin: Vector3 = _view.camera.project_ray_origin(screen_point)
	var ray_direction: Vector3 = _view.camera.project_ray_normal(screen_point)
	var closest := INF
	var hit := ""
	for key: String in _view._entities:
		var entity: Dictionary = _view._entities[key]
		if entity.group not in STRATEGY_GROUPS or entity.owner != owner:
			continue
		var node: Node3D = entity.node
		if _view.camera.is_position_behind(node.global_position):
			continue
		var bounds: AABB = _view._entity_bounds(entity)
		if dragged:
			if area.intersects(_projected_bounds(bounds)):
				_add_strategy_marker(key, entity)
		else:
			var intersection: Variant = bounds.intersects_ray(ray_origin, ray_direction)
			if intersection is Vector3:
				var distance: float = ray_origin.distance_squared_to(intersection)
				if distance < closest:
					closest = distance
					hit = key
	var ray: Array[Vector3] = [ray_origin, ray_direction]
	if not hit.is_empty() and closest < _view._ground_hit_distance(ray):
		var entity: Dictionary = _view._entities[hit]
		_add_strategy_marker(hit, entity)
		if entity.group == "buildings":
			return entity.id
	return ""

func selected_strategy_resident() -> String:
	const RESIDENT_PREFIX := "npcs:"
	var resident := ""
	for key: String in _strategy_markers:
		if key.begins_with(RESIDENT_PREFIX):
			if not resident.is_empty():
				return ""
			resident = key.substr(RESIDENT_PREFIX.length())
	return resident

func clear_strategy_selection() -> void:
	for marker: MeshInstance3D in _strategy_markers.values():
		marker.hide()
		marker.queue_free()
	_strategy_markers.clear()

func _add_strategy_marker(key: String, entity: Dictionary) -> void:
	var building: bool = entity.group == "buildings"
	var marker: MeshInstance3D = _view._tile(Vector2.ONE, Color("eac879bb"), 0.055) if building else _view._flat_marker(ImmediateMesh.new(), Color("eac879ac"))
	if building:
		_fit_building_marker(marker, _view._frame.buildings[entity.id])
		marker.position = entity.node.position
	else:
		_view._place_ring(marker, entity.node.position)
	_view.add_child(marker)
	_strategy_markers[key] = marker

func _prune_strategy_selection() -> void:
	var owner: String = _view._frame.get("settlement_owner", _view._own_id)
	for key: String in _strategy_markers.keys():
		var group := key.get_slice(":", 0)
		var record: Dictionary = _view._frame.get(group, {}).get(key.substr(group.length() + 1), {})
		var marker: MeshInstance3D = _strategy_markers[key]
		if record.get("owner") != owner or float(record.get("health", record.get("hp", 100.0))) <= 0.0:
			marker.hide()
			marker.queue_free()
			_strategy_markers.erase(key)
		elif group == "buildings":
			_fit_building_marker(marker, record)

func _fit_building_marker(marker: MeshInstance3D, record: Dictionary) -> void:
	var size := Placement.size_of(record)
	marker.scale = Vector3(size.x + 0.28, 1.0, size.y + 0.28)

func _update_strategy_markers() -> void:
	for key: String in _strategy_markers:
		var marker: MeshInstance3D = _strategy_markers[key]
		var entity: Dictionary = _view._entities.get(key, {})
		marker.visible = not entity.is_empty()
		if marker.visible:
			if entity.group == "buildings":
				marker.position = entity.node.position
			else:
				_view._place_ring(marker, entity.node.position)

func _projected_bounds(bounds: AABB) -> Rect2:
	var rect := Rect2(_view.camera.unproject_position(bounds.position), Vector2.ZERO)
	for index in range(1, 8):
		rect = rect.expand(_view.camera.unproject_position(bounds.get_endpoint(index)))
	return rect
