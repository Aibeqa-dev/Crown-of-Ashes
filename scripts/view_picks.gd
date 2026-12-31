extends RefCounted
## What lies under the pointer and what the hero stands beside.

const Placement = preload("res://scripts/building_placement.gd")
const Sim = preload("res://scripts/simulation.gd")
const Places = preload("res://scripts/rare_places.gd")

# Things lie low, so a pointer on what stands behind them does not catch them.
const DROP_EXTENT := Vector3(0.6, 0.22, 0.6)

var _target_mark: Node3D
var _target_stamp := []
var _view: Node3D

func _init(view: Node3D) -> void:
	_view = view

func resource_at_point(cursor: Vector2) -> Dictionary:
	var direct := Vector2i(cursor.round())
	var record: Dictionary = _view._resources.get(direct, {})
	if not record.is_empty() and record.available:
		return {"cell": direct, "source": record.source}
	var ray: Array[Vector3] = _view._cursor_ray(cursor)
	var best := INF
	var result := {}
	for cell: Vector2i in _view._resources:
		if Vector2(cell).distance_squared_to(cursor) > 49.0:
			continue
		record = _view._resources[cell]
		if not record.available:
			continue
		var distance: float = _view._resource_hit_distance(ray, cell, record.source)
		if distance < best:
			best = distance
			result = {"cell": cell, "source": record.source}
	return result if not result.is_empty() and best < _view._ground_hit_distance(ray) else {}

func resident_under_cursor(screen_point: Vector2, eligible: Dictionary) -> String:
	if eligible.is_empty():
		return ""
	var ray: Array[Vector3] = [_view.camera.project_ray_origin(screen_point), _view.camera.project_ray_normal(screen_point)]
	var owner: String = _view._frame.get("settlement_owner", _view._own_id)
	var closest := INF
	var resident := ""
	for entity: Dictionary in _view._entities.values():
		var group: String = entity.group
		if group not in _view.ACTORS and group not in ["buildings", "captives"]:
			continue
		var node: Node3D = entity.node
		if not node.is_visible_in_tree():
			continue
		var distance: float = _view._bounds_distance(ray, _view._entity_bounds(entity))
		if distance < closest:
			closest = distance
			resident = entity.id if group == "npcs" and entity.owner == owner else ""
	if resident.is_empty() or not eligible.has(resident):
		return ""
	var terrain_hit: Variant = _view._terrain.intersect_ray(ray[0], ray[1])
	if terrain_hit is Vector3 and ray[0].distance_squared_to(terrain_hit) < closest:
		return ""
	var cursor: Vector2 = Vector2(terrain_hit.x, terrain_hit.z) if terrain_hit is Vector3 else _view._focus
	return "" if _view._resource_blocks_ray(ray, cursor, closest) else resident

func bandit_at_point(cursor: Vector2, before_distance := INF) -> String:
	return _view._pick_entity(cursor, "bandits", "", "", before_distance)

func animal_at_point(cursor: Vector2, before_distance := INF) -> String:
	return _view._pick_entity(cursor, "animals", "", "", before_distance)

func building_at_point(cursor: Vector2) -> String:
	var direct: String = _view._occupied.get(Vector2i(cursor.round()), "")
	return direct if not direct.is_empty() else _view._pick_entity(cursor, "buildings")

func building_attack_target(screen_point: Vector2) -> Dictionary:
	var ray: Array[Vector3] = [_view.camera.project_ray_origin(screen_point), _view.camera.project_ray_normal(screen_point)]
	var closest := INF
	var closest_opaque := INF
	var building_id := ""
	var surface := Vector3.ZERO
	for entity: Dictionary in _view._entities.values():
		# A trap on the ground hides nobody.
		if entity.group != "buildings" or entity.has("trap"):
			continue
		var node: Node3D = entity.node
		if not node.is_visible_in_tree():
			continue
		var intersection: Variant = _view._entity_bounds(entity).intersects_ray(ray[0], ray[1])
		if not intersection is Vector3:
			continue
		var distance := ray[0].distance_squared_to(intersection)
		if not entity.get("showing_occluded_actor", false):
			closest_opaque = minf(closest_opaque, distance)
		if distance < closest:
			closest = distance
			surface = intersection
			building_id = entity.id
	if building_id.is_empty():
		return {}
	var ground_hit: Variant = _view._terrain.intersect_ray(ray[0], ray[1])
	if ground_hit is Vector3:
		if ray[0].distance_squared_to(ground_hit) < closest:
			return {}
		if _view._resource_blocks_ray(ray, Vector2(ground_hit.x, ground_hit.z), closest):
			return {}
	var cells := Placement.building_cells(_view._frame.buildings[building_id])
	# Use the surface point's column so tall roofs and wide gates aim at the clicked part of the footprint.
	var cell := Vector2i(Vector2(surface.x, surface.z).round()).clamp(cells.front(), cells.back())
	return {"id": building_id, "point": Vector2(cell), "distance": closest_opaque}

## Marks what the interaction key would use, so that the player sees it before pressing.
func set_interaction_target(group: String, id: String, caption := "") -> void:
	_view._target_known = true
	if _view._target != ([group, id] as Array[String]) or _view._target_caption != caption:
		_view._target = [group, id] as Array[String]
		_view._target_caption = caption
		_view._update_hint()
	_update_target_mark()

func _update_target_mark() -> void:
	var entity: Dictionary = _view._entities.get("%s:%s" % _view._target, {})
	_view._target_ring.visible = _view._target[0] == "drops" and not entity.is_empty() and not _view.quiet
	if _view._target_ring.visible:
		_view._place_ring(_view._target_ring, entity.node.position)
	if _view._target[0] != "buildings" or entity.is_empty() or _view.quiet:
		_clear_target_mark()
		return
	# The model changes while people build, and the mark follows it.
	var stamp := [_view._target[1], entity.visual.get_instance_id(), _view._surface_revision, entity.get("bridge_down", false)]
	if stamp == _target_stamp:
		return
	_clear_target_mark()
	_target_stamp = stamp
	_target_mark = Node3D.new()
	_target_mark.name = "InteractionMark"
	_view.add_child(_target_mark)
	var parts: Array[MeshInstance3D] = _view._meshes(entity.visual)
	if entity.spec == "gate":
		# The paint on a lowered bridge would hide whoever swims below it.
		parts = entity.visual.fading_parts(parts)
	_view._wrap(parts, _view._target_paint, _target_mark)

func _clear_target_mark() -> void:
	_target_stamp = []
	if is_instance_valid(_target_mark):
		_target_mark.queue_free()
		_target_mark = null

## Everything on the ground that the hero can pick up from where they stand.
func drops_in_reach() -> Array[String]:
	var found: Array[String] = []
	var player: Dictionary = _view._frame.get("players", {}).get(_view._own_id, {})
	if player.is_empty():
		return found
	var drops: Dictionary = _view._frame.get("drops", {})
	for id: String in drops:
		if not _view._is_foreign_pack(drops[id]) and _view._point(player).distance_squared_to(_view._point(drops[id])) <= _view.PICKUP_REACH * _view.PICKUP_REACH + 0.0001:
			found.append(id)
	return found

## A thing within reach that is drawn under the pointer and is not behind a building.
func drop_under_cursor(screen_point: Vector2) -> String:
	var reach := drops_in_reach()
	if reach.is_empty():
		return ""
	var ray: Array[Vector3] = [_view.camera.project_ray_origin(screen_point), _view.camera.project_ray_normal(screen_point)]
	var closest := float(building_attack_target(screen_point).get("distance", INF))
	var result := ""
	for id in reach:
		var entity: Dictionary = _view._entities.get("drops:" + id, {})
		if entity.is_empty():
			continue
		var distance: float = _view._hit_distance(ray, entity.node.position, DROP_EXTENT)
		if distance < closest:
			closest = distance
			result = id
	return result

func book_position() -> Vector2:
	return Vector2(_view._book.global_position.x, _view._book.global_position.z)

func get_nearby_drop_id() -> String:
	return _view._nearby_id("drops")

## A point above a fallen hero, whether or not the hero is close enough to be drawn.
func above_fallen(id: String, record: Dictionary) -> Vector3:
	var node: Node3D = _view._entities.get("players:" + id, {}).get("node")
	return (node.position if node != null else _view._ground(_view._point(record))) + Vector3.UP * 1.35

func get_nearby_captive_id() -> String:
	return _view._nearby_id("captives")

func get_nearby_chest_id() -> String:
	return _view._nearby_id("chests")

## Chests of the camps. They come with the camps in a snapshot.
func _chests() -> Dictionary:
	var chests := {}
	var camps: Dictionary = _view._frame.get("camps", {})
	for id: String in camps:
		if camps[id].has("chest"):
			chests[id] = {"x": camps[id].chest.x, "y": camps[id].chest.y, "opened": camps[id].opened, "remaining": camps[id].remaining, "place": camps[id].get("place", "")}
			if camps[id].has("carts"):
				chests[id].carts = camps[id].carts
	return chests

## The houses of the rare places. They come with the camps too.
func _places() -> Dictionary:
	var places := {}
	var camps: Dictionary = _view._frame.get("camps", {})
	for id: String in camps:
		if camps[id].has("place"):
			var where := Places.house(camps[id])
			places[id] = {"x": where.x, "y": where.y, "kind": camps[id].place, "opened": camps[id].get("opened", false)}
	return places

## People who wait at the gate. They come among the residents of a snapshot.
func _refugees() -> Dictionary:
	var refugees := {}
	var people: Dictionary = _view._frame.get("npcs", {})
	for id: String in people:
		if people[id].get("refugee", false) and people[id].state != "leaving":
			refugees[id] = people[id]
	return refugees

func get_nearby_refugee_id() -> String:
	return _view._nearby_id("refugees")

func get_nearby_stranger_id() -> String:
	return _view._nearby_id("strangers")

## Wounded peddlers. They come with the events of the map in a snapshot.
func _strangers() -> Dictionary:
	var strangers := {}
	var events: Dictionary = _view._frame.get("events", {})
	for id: String in events:
		if events[id].kind == "trader" and events[id].result != "lost" and not events[id].has("joined"):
			strangers[id] = {"x": events[id].x, "y": events[id].y, "healed": events[id].result == "won",
				"opened": events[id].result == "won" and not events[id].has("invite")}
	return strangers

func _records(group: String) -> Dictionary:
	match group:
		"chests": return _chests()
		"places": return _places()
		"strangers": return _strangers()
		"refugees": return _refugees()
	return _view._frame.get(group, {})

## An unlit brazier of a haunted shrine within reach: its camp and number, or nothing.
func get_nearby_brazier() -> Array:
	var here: Vector2 = _view._point(_view._frame.get("players", {}).get(_view._own_id, {}))
	for id: String in _view._frame.get("shrines", {}):
		var camp: Dictionary = _view._frame.get("camps", {}).get(id, {})
		if camp.is_empty():
			continue
		var spots := Places.braziers(camp)
		for index in spots.size():
			if not _view._frame.shrines[id].lit[index] and here.distance_to(spots[index]) <= Sim.Rescues.Spirits.LIGHT_REACH:
				return [id, index]
	return []
