extends Node3D

const Terrain = preload("res://scripts/world_terrain_3d.gd")
const Models = preload("res://scripts/world_models_3d.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const Motion = preload("res://scripts/asset_motion_3d.gd")
const SwimMotion = preload("res://scripts/swim_motion_3d.gd")
const World = preload("res://scripts/world_system.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Inventory = preload("res://scripts/inventory_ui.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Character = preload("res://art/character_sprites.gd")
const FENCE_SCENE = preload("res://FenceSegment.tscn")
const GATE_SCENE = preload("res://GateSegment.tscn")
const GateNavigation = preload("res://scripts/gate_navigation_3d.gd")
const BuildingFade = preload("res://scripts/building_fade_3d.gd")
const Fog = preload("res://scripts/fog_of_war_manager.gd")
const TreeRemains = preload("res://scripts/tree_remains_3d.gd")
const CAMERA_OFFSET := Vector3(13.4, 15.6, 18.2)
const START_ZOOM := 19.2
const PICKUP_REACH := 2.25
const BUILDING_FADE_RANGE := 8.0
const BUILDING_FADE_RAY_LENGTH := 12.0
const ACTORS := ["players", "npcs", "bandits", "animals"]
const GROUPS := ["players", "npcs", "bandits", "animals", "buildings", "drops", "settlements", "camps", "captives"]
const SWING_CLIPS := {"axe": &"Chop", "pickaxe": &"Mine", "iron_pickaxe": &"Mine", "bow": &"Shoot"}
const ACTION_CLIPS := [&"Chop", &"Mine", &"Attack", &"Shoot", &"Hit"]
const TALL_SOURCES := ["wood", "stone", "iron_ore"]
const FENCE_HEIGHT := 2.34
const BUILDING_HEIGHTS := {
	"shelter": 1.15, "house": 1.64, "builder_hut": 1.47, "settlement_center": 2.75,
	"washhouse": 1.42, "player_house": 2.16, "watchtower": 2.64,
	"carpenter": 1.66, "smith": 1.63, "warehouse": 1.74, "kitchen": 1.67,
	"herbalist": 1.48, "tailor": 1.54, "crematorium": 1.70, "trader": 1.49,
	"tavern": 2.05, "church": 2.52, "wood_fence": FENCE_HEIGHT, "stone_fence": FENCE_HEIGHT,
}

var _world: RefCounted
var _terrain: Node3D
var _models := Models.new()
var fog := Fog.new()
var _frame: Dictionary = {}
var _own_id := ""
var _show_own_name := false
var _language := "ru"
var _interact_key := "E"
var _quality := "high"
var _reduced_motion := false
var _focus := Vector2.ZERO
var _camera_center := Vector2.ZERO
var _follow_player := false
var _follow_offset := Vector2.ZERO
var _region := Vector2i.MAX
var _radius := 0
var _zoom := START_ZOOM
var _entities: Dictionary = {}
var _sources: Dictionary = {}
var _resources: Dictionary = {}
var _occupied: Dictionary = {}
var _selected := ""
var _selection: MeshInstance3D
var _building_selection: MeshInstance3D
var _selected_building := ""
var _hint: Label3D
var _book: Node3D
var _preview: Node3D
var _preview_cell := Vector2i.MAX
var _preview_type := ""
var _preview_valid := false
var _preview_turns := -1
var _preview_connections: Array[Vector2i] = []
var _sound_serial := 0
var _calendar := 0.0

@onready var camera: Camera3D = $Camera3D
@onready var _light: DirectionalLight3D = $Sun
@onready var _fill: DirectionalLight3D = $Fill
@onready var _environment: Environment = $WorldEnvironment.environment
@onready var _effects: Node3D = $TransientEffects
@onready var _gate_navigation: GateNavigation = $GateNavigation

func setup(world: RefCounted, language: String = "ru", show_own_name := false) -> void:
	_world = world
	_language = language
	_show_own_name = show_own_name
	_terrain = Terrain.new()
	add_child(_terrain)
	_terrain.setup(world)
	camera.make_current()
	_update_camera()
	_selection = _tile(Vector2(0.88, 0.88), Color("eac87975"), 0.015)
	_selection.hide()
	add_child(_selection)
	_building_selection = _tile(Vector2.ONE * 1.15, Color("eac879bb"), 0.037)
	_building_selection.hide()
	add_child(_building_selection)
	_hint = _label("", Color("ffe6ac"), 30)
	_hint.no_depth_test = true
	_hint.hide()
	add_child(_hint)
	_book = _create_book()
	_book.hide()
	add_child(_book)

func set_language(language: String) -> void:
	_language = language
	_update_hint()

func set_display_preferences(quality: String, reduce_motion: bool, interact_key: String) -> void:
	_quality = quality
	_reduced_motion = reduce_motion
	_interact_key = interact_key
	_light.shadow_enabled = quality != "low"
	for entity: Dictionary in _entities.values():
		var fire: OmniLight3D = entity.get("fire")
		if is_instance_valid(fire):
			fire.visible = quality != "low"
	_update_hint()

func pick_map(screen_point: Vector2) -> Vector2:
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(
		camera.project_ray_origin(screen_point), camera.project_ray_normal(screen_point))
	return Vector2(hit.x, hit.z) if hit is Vector3 else _focus

func screen_direction_to_map(direction: Vector2) -> Vector2:
	var right := camera.global_basis.x
	var down := camera.global_basis.z
	return (Vector2(right.x, right.z).normalized() * direction.x +
		Vector2(down.x, down.z).normalized() * direction.y).normalized()

func zoom_by(factor: float) -> void:
	_zoom = clampf(_zoom / factor, 6.5, 26.0)

func reset_zoom() -> void:
	_zoom = START_ZOOM
	camera.size = _zoom

func snap_focus(point: Vector2) -> void:
	_focus = point
	_camera_center = point
	_follow_offset = Vector2.ZERO
	_update_camera()
	_recenter()

func set_focus(point: Vector2) -> void:
	_follow_player = false
	_focus = point

func follow_player() -> void:
	if _follow_player:
		return
	_follow_player = true
	var player: Dictionary = _entities.get("players:" + _own_id, {})
	if not player.is_empty():
		var position: Vector3 = player.node.position
		_follow_offset = _camera_center - Vector2(position.x, position.z)

func face_target(target: Vector2) -> void:
	var actor: Dictionary = _entities.get("players:" + _own_id, {})
	if not actor.is_empty():
		_face(actor.node, target - _point(_frame.get("players", {}).get(_own_id, {})))

func set_snapshot(snapshot: Dictionary, own_id: String) -> void:
	var initial := _frame.is_empty()
	_frame = snapshot
	_own_id = own_id
	_calendar = float(snapshot.get("calendar_time", 0.0))
	if fog.apply_snapshot(snapshot.get("fog", {})):
		_terrain.set_visibility(fog)
	_occupied.clear()
	var buildings: Dictionary = snapshot.get("buildings", {})
	for id: String in buildings:
		var building: Dictionary = buildings[id]
		for cell in Placement.cells(Vector2i(_point(building).round()), Placement.size_of(building)):
			_occupied[cell] = id
	_sync_resources()
	_sync_entities()
	_update_gate_navigation()
	_observe_world_sounds(snapshot.get("sound_events", []), initial)
	var altar: Variant = snapshot.get("resident_book", {}).get("altar")
	_book.visible = altar is Vector2i and fog.is_explored(altar)
	if _book.visible:
		_book.position = _ground(Vector2(altar)) + Vector3(0.23, 0.0, 0.23)
	_update_hint()

func set_selected(id: String) -> void:
	_selected = id

func set_building_selected(id: String) -> void:
	_selected_building = id
	_update_building_selection()

func fence_gate_axis(id: String) -> String:
	var buildings: Dictionary = _frame.get("buildings", {})
	return Placement.gate_axis(buildings.get(id, {}), buildings, _occupied)

func fence_at_point(cursor: Vector2, owner: String) -> String:
	var ray := _cursor_ray(cursor)
	var closest := INF
	var result := ""
	for entity: Dictionary in _entities.values():
		if entity.group != "buildings" or entity.owner != owner or entity.spec not in ["palisade", "stone_wall", "gate"]:
			continue
		var holder: Node3D = entity.node
		var extent := Vector3(1.0, FENCE_HEIGHT, 0.36)
		if entity.spec == "gate" or entity.visual.has_junction():
			extent.z = 1.0
		elif absf(holder.rotation.y) > 1.0:
			extent = Vector3(extent.z, extent.y, extent.x)
		var distance := _hit_distance(ray, holder.position, extent)
		if distance < closest:
			closest = distance
			result = entity.id
	return result

func _update_building_selection() -> void:
	var entity: Dictionary = _entities.get("buildings:" + _selected_building, {})
	_building_selection.visible = not entity.is_empty()
	if _building_selection.visible:
		_building_selection.position = entity.node.position

func _update_gate_navigation() -> void:
	for entity: Dictionary in _entities.values():
		if entity.group == "buildings" and entity.spec == "gate":
			_gate_navigation.update_tiles(_world, _region * 4 + Vector2i(2, 2), _radius + 4, _occupied)
			return
	_gate_navigation.clear_tiles()

func set_preview(cell: Vector2i, kind: String, valid: bool, turns: int = 0) -> void:
	var fence := Placement.is_fence(kind)
	var connections: Array[Vector2i] = []
	if fence:
		connections = _fence_connections(cell)
	if _preview_cell == cell and _preview_type == kind and _preview_valid == valid \
			and _preview_turns == turns and _preview_connections == connections:
		return
	clear_preview()
	var definition: Resource = Economy.BUILDINGS.get(kind)
	if definition == null or not _world.contains_cell(cell):
		return
	_preview_cell = cell
	_preview_type = kind
	_preview_valid = valid
	_preview_turns = turns
	_preview_connections = connections
	_preview = Node3D.new()
	_preview.name = "BuildingPreview"
	add_child(_preview)
	var tint := Color("82cf9490") if valid else Color("e7796790")
	var original_size: Vector2i = definition.footprint
	var footprint := Placement.rotated_size(original_size, turns)
	for square in Placement.cells(cell, footprint):
		var tile := _tile(Vector2.ONE * 0.96, tint, 0.025)
		tile.position = _ground(Vector2(square))
		_preview.add_child(tile)
	var holder := Node3D.new()
	holder.position = _ground(_foundation(Vector2(cell), footprint))
	_preview.add_child(holder)
	var model_id := _models.building_model(kind, true)
	var ghost: Node3D
	if fence:
		ghost = FENCE_SCENE.instantiate()
		holder.add_child(ghost)
		ghost.setup(_models, model_id, FENCE_HEIGHT, false, false)
		ghost.set_connections(connections)
		holder.rotation.y = _fence_yaw(connections, turns)
	else:
		var entrance := _tile(Vector2.ONE * 0.72, Color("e7c879b0") if valid else tint, 0.032)
		entrance.position = _ground(Vector2(cell + Placement.rotated_offset(definition.entrance, original_size, turns)))
		_preview.add_child(entrance)
		ghost = _models.instantiate_model(model_id)
		if ghost == null:
			return
		_models.fit_model(ghost, Vector2(original_size) * 0.97, float(BUILDING_HEIGHTS.get(kind, 0.0)))
		holder.rotation.y = Placement.building_yaw(turns)
		holder.add_child(ghost)
	var material := _flat_material(tint.lightened(0.16))
	for mesh in _meshes(ghost):
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func clear_preview() -> void:
	_preview_cell = Vector2i.MAX
	_preview_type = ""
	if is_instance_valid(_preview):
		_preview.hide()
		_preview.queue_free()
		_preview = null

func resource_at_point(cursor: Vector2) -> Dictionary:
	var direct := Vector2i(cursor.round())
	var record: Dictionary = _resources.get(direct, {})
	if not record.is_empty() and record.available:
		return {"cell": direct, "source": record.source}
	var ray := _cursor_ray(cursor)
	var best := INF
	var result := {}
	for cell: Vector2i in _resources:
		record = _resources[cell]
		if not record.available or Vector2(cell).distance_squared_to(cursor) > 49.0:
			continue
		var width := 0.84 if record.source == "wood" else 0.75
		var height := 2.8 if record.source == "wood" else 0.95
		var distance := _hit_distance(ray, _ground(Vector2(cell)), Vector3(width, height, width))
		if distance < best:
			best = distance
			result = {"cell": cell, "source": record.source}
	return result

func bandit_at_point(cursor: Vector2) -> String:
	return _pick_entity(cursor, "bandits")

func animal_at_point(cursor: Vector2) -> String:
	return _pick_entity(cursor, "animals")

func resident_at_point(cursor: Vector2, owner: String) -> String:
	return _pick_entity(cursor, "npcs", owner)

func building_at_point(cursor: Vector2) -> String:
	var direct: String = _occupied.get(Vector2i(cursor.round()), "")
	return direct if not direct.is_empty() else _pick_entity(cursor, "buildings")

func get_nearby_drop_id() -> String:
	return _nearby_id("drops")

func get_nearby_captive_id() -> String:
	return _nearby_id("captives")

func _process(delta: float) -> void:
	var weight := 1.0 if _reduced_motion else 1.0 - exp(-11.0 * delta)
	camera.size = lerpf(camera.size, _zoom, weight)
	for key: String in _entities:
		var entity: Dictionary = _entities[key]
		if entity.group in ACTORS:
			_move_actor(entity, delta)
	var player: Dictionary = _entities.get("players:" + _own_id, {})
	if _follow_player and not player.is_empty():
		# Share the rendered position, including interpolation between server snapshots.
		var position: Vector3 = player.node.position
		_focus = Vector2(position.x, position.z)
		_follow_offset = _follow_offset.lerp(Vector2.ZERO, weight)
		_camera_center = _focus + _follow_offset
	else:
		_camera_center = _camera_center.lerp(_focus, weight)
	_update_camera()
	_update_daylight()
	_recenter()
	_update_building_fades(player, delta)
	var id := "npcs:" + _selected if not _selected.is_empty() else "players:" + _own_id
	var selected: Dictionary = _entities.get(id, {})
	_selection.visible = not selected.is_empty()
	if _selection.visible:
		_selection.position = selected.node.position

func _update_building_fades(player: Dictionary, delta: float) -> void:
	var has_player := not player.is_empty()
	var position: Vector3 = player.node.position if has_player else Vector3.ZERO
	var toward_camera := camera.global_basis.z * BUILDING_FADE_RAY_LENGTH
	for entity: Dictionary in _entities.values():
		var fade: BuildingFade = entity.get("fade")
		if fade == null:
			continue
		var fade_out := false
		if has_player and position.distance_squared_to(entity.node.position) < BUILDING_FADE_RANGE * BUILDING_FADE_RANGE:
			fade_out = fade.obscures(position, toward_camera)
		fade.update(fade_out, delta, _reduced_motion)

func _update_camera() -> void:
	var center := _ground(_camera_center) + Vector3(0.0, 0.45, 0.0)
	camera.position = center + CAMERA_OFFSET
	camera.look_at(center)

func _update_daylight() -> void:
	var sun := clampf((Calendar.daylight(_calendar) + 0.35) / 1.1, 0.0, 1.0)
	_light.light_energy = lerpf(0.12, 0.87, sun)
	_light.light_color = Color("acbded").lerp(Color("fff0d1"), sun)
	_fill.light_energy = lerpf(0.03, 0.19, sun)
	_environment.background_color = Color("253044").lerp(Color("34494f"), sun)
	_environment.ambient_light_energy = lerpf(0.44, 0.70, sun)
	_environment.ambient_light_color = Color("9bb2df").lerp(Color("c2dbeb"), sun)

func _recenter() -> void:
	var size := get_viewport().get_visible_rect().size
	var aspect := size.x / maxf(size.y, 1.0)
	var radius := clampi(ceili(_zoom * (0.52 + 0.36 * aspect)) + 2, 14, 32)
	var region := Vector2i(floori(_camera_center.x / 4.0), floori(_camera_center.y / 4.0))
	if region == _region and radius == _radius:
		return
	_region = region
	_radius = radius
	_terrain.recenter(_camera_center, radius + 2)
	_sources.clear()
	var origin := region * 4 + Vector2i(2, 2)
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			if x * x + y * y > radius * radius:
				continue
			var cell := origin + Vector2i(x, y)
			if not _world.contains_cell(cell):
				continue
			var source: String = _world.resource_at(cell)
			if not source.is_empty():
				_sources[cell] = [source, _models.resource_model(source, _world.terrain(cell), cell)]
	_sync_resources()
	_sync_entities()
	_update_gate_navigation()

func _sync_resources() -> void:
	var deposits: Dictionary = _frame.get("deposits", {})
	var game_time := float(_frame.get("game_time", 0.0))
	for cell: Vector2i in _resources.keys():
		if not _sources.has(cell) or _occupied.has(cell) or not fog.is_explored(cell):
			_remove_resource(cell)
	for cell: Vector2i in _sources:
		if _occupied.has(cell) or not fog.is_explored(cell):
			continue
		var entry: Array = _sources[cell]
		var source: String = entry[0]
		var deposit: Variant = deposits.get("%d,%d" % [cell.x, cell.y], 1)
		var available := int(deposit.get("left", 1) if deposit is Dictionary else deposit) > 0
		var age := INF
		if source == "wood" and not available and deposit is Dictionary and deposit.has("felled_at"):
			age = maxf(0.0, game_time - float(deposit.felled_at))
		var felled := age < TreeRemains.TOTAL_SECONDS
		var asset: String = entry[1] if available else ("tree_remains" if felled else "")
		var record: Dictionary = _resources.get(cell, {})
		if record.get("asset", "") == asset:
			if felled:
				record.node.sync_age(age, _reduced_motion)
			continue
		if not record.is_empty():
			_remove_resource(cell)
		if asset.is_empty():
			continue
		if felled:
			var tree_asset: String = entry[1]
			var tree := _models.instantiate_model(tree_asset)
			_models.fit_model(tree, _resource_size("wood"))
			var stump := _models.instantiate_model("stump")
			_models.fit_model(stump, Vector2.ONE * 0.54)
			_remove_shadows(stump)
			var remains := TreeRemains.new()
			remains.position = _ground(Vector2(cell))
			remains.rotation.y = _heading_for(cell)
			remains.setup(stump, tree, age, _reduced_motion)
			add_child(remains)
			_resources[cell] = {"node": remains, "source": source, "asset": asset, "available": false}
			continue
		var visual := _models.instantiate_model(asset)
		if visual == null:
			continue
		var holder := Node3D.new()
		holder.position = _ground(Vector2(cell))
		holder.rotation.y = _heading_for(cell)
		holder.add_child(visual)
		_models.fit_model(visual, _resource_size(source))
		if source not in TALL_SOURCES:
			_remove_shadows(visual)
		add_child(holder)
		_resources[cell] = {"node": holder, "source": source, "asset": asset, "available": available}

func _remove_resource(cell: Vector2i) -> void:
	var node: Node3D = _resources[cell].node
	node.hide()
	node.queue_free()
	_resources.erase(cell)

func _sync_entities() -> void:
	var seen: Dictionary = {}
	var drop_slots: Dictionary = {}
	for group: String in GROUPS:
		var records: Dictionary = _frame.get(group, {})
		for raw_id: Variant in records:
			var id := str(raw_id)
			var data: Dictionary = records[raw_id]
			var target := _point(data)
			if not _entity_visible(group, id, data, target):
				continue
			var spec := _entity_spec(group, id, data)
			var key := group + ":" + id
			var entity: Dictionary = _entities.get(key, {})
			var just_built := group == "buildings" and str(entity.get("spec", "")) == "site" and spec != "site"
			var previous_transform: Variant = null
			if not entity.is_empty() and entity.spec != spec:
				if spec == "gate" and entity.spec in ["palisade", "stone_wall"]:
					previous_transform = entity.node.transform
				entity.node.hide()
				remove_child(entity.node)
				entity.node.queue_free()
				entity = {}
			if entity.is_empty():
				entity = _spawn_entity(group, id, data, spec, target, just_built)
				if entity.is_empty():
					continue
				if previous_transform is Transform3D:
					entity.node.transform = previous_transform
				_entities[key] = entity
			seen[key] = true
			if group == "drops":
				var bucket := target.snappedf(0.25)
				var index := int(drop_slots.get(bucket, 0))
				drop_slots[bucket] = index + 1
				var angle := float(index) * 2.39996
				entity.node.position = _ground(target) + Vector3(cos(angle), 0.0, sin(angle)) * minf(0.58, float(index) * 0.21)
			elif group in ACTORS:
				_update_actor_record(entity, data, target)
			elif group == "captives":
				entity.node.position = _ground(target)
			elif group == "buildings":
				_sync_building_state(entity, data)
				var cell := Vector2i(target.round())
				if spec == "gate":
					var axis := str(data.get("gate_axis"))
					entity.node.rotation.y = 0.0 if axis == "x" else PI * 0.5
					var across := Vector2i.DOWN if axis == "x" else Vector2i.RIGHT
					entity.visual.set_approaches(_is_gate_approach(cell - across) and _is_gate_approach(cell + across))
					entity.visual.set_open(Placement.gate_open(data), not _reduced_motion)
				elif Placement.is_fence(str(data.get("type", ""))):
					var connections := _fence_connections(cell)
					entity.node.rotation.y = _fence_yaw(connections, Placement.turns_of(data))
					if spec != "site":
						entity.visual.set_connections(connections)
	for key: String in _entities.keys():
		if not seen.has(key):
			_entities[key].node.hide()
			_entities[key].node.queue_free()
			_entities.erase(key)
	_update_building_selection()

func _is_gate_approach(cell: Vector2i) -> bool:
	return not _occupied.has(cell) and _world.is_walkable(cell)

func _entity_visible(group: String, id: String, data: Dictionary, target: Vector2) -> bool:
	if group == "players" and id == _own_id:
		return true
	if float(data.get("health", data.get("hp", 100.0))) <= 0.0:
		return false
	var tile := Vector2i(target.round())
	if not (fog.is_visible(tile) if group in Fog.MOVING_GROUPS else fog.is_explored(tile)):
		return false
	return target.distance_squared_to(_camera_center) <= float((_radius + 4) * (_radius + 4))

func _entity_spec(group: String, id: String, data: Dictionary) -> String:
	match group:
		"players": return "player"
		"npcs": return _models.resident_model(str(data.get("role", "")))
		"bandits": return "commander" if data.get("variant", "") in ["leader", "enforcer"] else "rival"
		"animals": return str(data.get("species", "pig"))
		"buildings":
			if Placement.is_gate(data):
				return "gate"
			return _models.building_model(str(data.get("type", "")), float(data.get("progress", 0.0)) >= 100.0)
		"drops": return _models.item_model(str(data.get("item", "")))
		"settlements": return "banner"
		"camps": return "campfire"
		"captives": return "worker" if not str(data.get("owner", "")).is_empty() else "captive_cage"
	return id

func _spawn_entity(group: String, id: String, data: Dictionary, spec: String, target: Vector2, just_built: bool) -> Dictionary:
	var humanoid := group in ["players", "npcs", "bandits"]
	var ambient: StringName = &"Ambient" if spec == "campfire" else &""
	var fence := group == "buildings" and spec in ["palisade", "stone_wall", "gate"]
	var construct := just_built and not _reduced_motion and spec != "gate"
	var visual: Node3D
	if fence:
		visual = (GATE_SCENE if spec == "gate" else FENCE_SCENE).instantiate()
	elif group == "animals":
		visual = _models.animal_model(spec)
	else:
		visual = _models.instantiate_model(spec, humanoid or ambient != &"" or construct)
	if visual == null:
		return {}
	var holder := Node3D.new()
	holder.name = "%s_%s" % [group, id.validate_node_name()]
	holder.position = _ground(target)
	if group == "camps":
		holder.position = _ground(_camp_fire_position(target))
	var extent := Vector3(0.70, 1.48, 0.70)
	holder.add_child(visual)
	if group == "buildings":
		var footprint := Placement.size_of(data)
		var kind := str(data.get("type", ""))
		var height := 0.0 if spec == "site" else float(BUILDING_HEIGHTS.get(kind, 0.0))
		holder.position = _ground(_foundation(target, footprint))
		if not fence:
			var turns := Placement.turns_of(data)
			var original_size := Placement.rotated_size(footprint, turns)
			_models.fit_model(visual, Vector2(original_size) * 0.97, height)
			holder.rotation.y = Placement.building_yaw(turns)
		extent = Vector3(footprint.x, maxf(height, maxf(0.52, Vector2(footprint).length() * 0.88)), footprint.y)
		if spec == "site":
			extent.y = 0.43
	elif humanoid:
		visual.scale = Vector3.ONE * 0.69
		if group == "players":
			var look := Character.normalized(data.get("appearance", {}))
			var width := lerpf(0.88, 1.19, float(look.build) / 100.0)
			visual.scale = Vector3(0.69 * width, 0.66 if int(look.gender) == 1 else 0.69, 0.69 * width)
	elif group == "animals":
		extent = Vector3(0.92, 0.76, 0.92) if spec == "pig" else Vector3(0.53, 0.63, 0.53)
	elif group == "drops":
		_models.fit_model(visual, Vector2.ONE * (0.76 if spec == "log" else 0.54))
		holder.rotation.y = _heading_for(Vector2i(target.round()))
		_remove_shadows(visual)
	else:
		_models.fit_model(visual, Vector2.ONE * (1.1 if group == "captives" else 0.88))
		if spec == "captive_cage":
			var captive := _models.instantiate_model("player")
			captive.scale = Vector3.ONE * 0.47
			holder.add_child(captive)
	var motion_visual := visual
	if fence and spec != "gate":
		motion_visual = visual.setup(_models, spec, FENCE_HEIGHT, construct)
	var animation := Motion.player_for(motion_visual)
	if group == "players" and animation != null:
		# Keep both libraries installed before playback and transitions begin.
		Motion.local_library(animation, &"")
		SwimMotion.install(visual, animation)
	var fire: OmniLight3D
	if group == "buildings" and spec in ["campfire", "torch"]:
		fire = OmniLight3D.new()
		fire.position.y = 0.46
		fire.light_color = Color("ffad60")
		fire.light_energy = 0.65
		fire.omni_range = 5.0 if data.get("type") == "bonfire" else (2.2 if spec == "torch" else 3.2)
		fire.visible = _quality != "low"
		holder.add_child(fire)
	if humanoid:
		Motion.play(animation, &"Idle", true)
	elif group == "animals":
		Motion.play(animation, &"Idle", true)
	elif construct:
		if Motion.play(animation, &"Construct", false, 0.0, 1.4):
			if ambient != &"":
				animation.animation_finished.connect(func(_clip: StringName) -> void: Motion.play(animation, ambient, true), CONNECT_ONE_SHOT)
		else:
			var rest_y := motion_visual.position.y
			motion_visual.position.y -= 0.24
			create_tween().tween_property(motion_visual, "position:y", rest_y, 0.24).set_trans(Tween.TRANS_SINE)
			Motion.play(animation, ambient, true)
	elif ambient != &"":
		Motion.play(animation, ambient, true)
	var nameplate: Label3D
	if group in ["players", "npcs", "bandits", "captives"] and (group != "players" or id != _own_id or _show_own_name):
		var hostile := group == "bandits"
		var text := ("Бандит" if _language == "ru" else "Bandit") if hostile else str(data.get("name", ""))
		if not text.is_empty():
			var tint := Color("f69c83") if hostile else Color("fff2d1")
			nameplate = _label(text, Color("9be0db") if group == "players" else tint, 28 if group == "players" else 21)
			nameplate.name = "ActorName"
			nameplate.position.y = 1.85 if group == "players" else 1.72
			holder.add_child(nameplate)
	add_child(holder)
	if spec == "gate":
		visual.setup(_models, FENCE_HEIGHT)
	var fade: BuildingFade
	if group == "buildings" and not fence and spec != "site" and BUILDING_HEIGHTS.has(data.get("type")):
		fade = BuildingFade.new(_meshes(visual))
	return {"node": holder, "visual": visual, "spec": spec, "id": id, "group": group, "look": "",
		"target": target, "extent": extent, "animation": animation, "swing": false, "block": false,
		"labor": &"", "carry": false, "health": float(data.get("health", data.get("hp", 100.0))), "fire": fire, "fade": fade,
		"owner": str(data.get("owner", "")), "nameplate": nameplate,
		"motion_at": float(_frame.get("game_time", 0.0)), "running": false, "swimming": false, "move_hold": 0.0,
		"motion_speed": 0.0, "travel_from": holder.position, "travel_length": 0.0, "travel_elapsed": 0.0}

func _sync_building_state(entity: Dictionary, data: Dictionary) -> void:
	var progress := float(data.get("progress", 100.0))
	var text := ""
	if not str(data.get("upgrade_to", "")).is_empty():
		text = "%d%%" % floori(float(data.get("upgrade_progress", 0.0)))
	elif progress < 100.0:
		text = "%d%%" % floori(progress)
	elif data.get("type") == "garden":
		var crop: Dictionary = data.get("crop", {})
		if not crop.is_empty():
			var ripe := float(_frame.get("game_time", 0.0)) >= float(crop.get("ready_at", INF))
			text = ("Урожай готов" if _language == "ru" else "Ready to harvest") if ripe \
				else ("Растёт" if _language == "ru" else "Growing")
	var marker: Label3D = entity.get("state_label")
	if text.is_empty():
		if is_instance_valid(marker):
			marker.hide()
		return
	if not is_instance_valid(marker):
		marker = _label(text, Color("ffe6ac"), 20)
		marker.name = "BuildingState"
		marker.position.y = 0.74 if entity.spec == "site" else 1.2
		entity.node.add_child(marker)
		entity.state_label = marker
	marker.text = text
	marker.show()

func _update_actor_record(entity: Dictionary, data: Dictionary, target: Vector2) -> void:
	var node: Node3D = entity.node
	var nameplate: Label3D = entity.nameplate
	if entity.group == "players" and is_instance_valid(nameplate):
		nameplate.text = str(data.get("name", ""))
	var clothing := str(data.get("clothing", ""))
	var held := str(data.get("held_item", data.get("tool", "")))
	if entity.group == "players" or (entity.group == "npcs" and (not clothing.is_empty() or entity.look != "")):
		var appearance: Dictionary = data.get("appearance", {})
		var key := Avatar.appearance_key({"appearance": appearance, "clothing": clothing})
		if entity.look != key:
			Avatar.apply(entity.visual, appearance, clothing)
			entity.look = key
	var previous: Vector2 = entity.target
	var distance := previous.distance_to(target)
	var sample_at := float(_frame.get("game_time", 0.0))
	if distance > 6.0:
		node.position = _ground(target)
		entity.travel_length = 0.0
		entity.move_hold = 0.0
		entity.motion_at = sample_at
	elif distance > 0.012:
		# Residents and wildlife make decisions less often than the network sends frames.
		var interval := clampf(sample_at - float(entity.motion_at), 0.10, 0.28)
		entity.motion_at = sample_at
		entity.motion_speed = distance / interval
		entity.move_hold = maxf(0.25, interval + 0.08)
		entity.travel_from = node.position
		entity.travel_length = interval
		entity.travel_elapsed = 0.0
		if entity.group == "animals":
			entity.running = data.get("state") == "flee"
		elif entity.group == "npcs":
			entity.running = data.get("job_status") == "seeking_shelter" or float(entity.motion_speed) > 3.75
		else:
			entity.running = bool(data.get("running", float(entity.motion_speed) > 3.75))
	var aim := Vector2(float(data.get("facing_x", 0.0)), float(data.get("facing_y", 0.0)))
	_face(node, aim if aim.length_squared() > 0.01 else target - previous)
	entity.target = target
	entity.swimming = entity.group == "players" and bool(data.get("swimming", false))
	var swinging := bool(data.get("swing", float(data.get("swing_until", 0.0)) > float(_frame.get("game_time", 0.0))))
	var health := float(data.get("health", data.get("hp", entity.health)))
	var animation: AnimationPlayer = entity.animation
	if not entity.swimming and swinging and not bool(entity.swing):
		if is_instance_valid(animation):
			animation.speed_scale = 1.0
		Motion.play(animation, SWING_CLIPS.get(held, &"Attack"), false, 0.04, 2.15, true)
	elif health < float(entity.health):
		if is_instance_valid(animation) and animation.has_animation(&"Hit"):
			animation.speed_scale = 1.0
			Motion.play(animation, &"Hit", false, 0.04, 1.55, true)
	entity.swing = swinging
	entity.health = health
	entity.block = bool(data.get("block", false))
	var work: Variant = data.get("working", "")
	entity.labor = &""
	if (work is String and not work.is_empty()) or bool(data.get("building_work", false)):
		entity.labor = &"Build"
	elif data.get("state") == "chop":
		entity.labor = &"Chop"
	elif work is bool and work:
		entity.labor = SWING_CLIPS.get(held, &"Idle")
	if entity.look != "":
		var hand := "hammer" if entity.labor == &"Build" else held
		Avatar.set_held_item(entity.visual, "" if entity.swimming else hand)
	entity.carry = int(data.get("carried", 0)) > 0

func _move_actor(entity: Dictionary, delta: float) -> void:
	var node: Node3D = entity.node
	var nameplate: Label3D = entity.nameplate
	if entity.group == "players" and is_instance_valid(nameplate):
		nameplate.pixel_size = camera.size * 0.00063
	var target: Vector3 = _ground(entity.target)
	entity.move_hold = maxf(0.0, float(entity.move_hold) - delta)
	if float(entity.travel_length) > 0.0:
		entity.travel_elapsed = minf(float(entity.travel_elapsed) + delta, float(entity.travel_length))
		var origin: Vector3 = entity.travel_from
		node.position = origin.lerp(target, float(entity.travel_elapsed) / float(entity.travel_length))
	var moving := float(entity.move_hold) > 0.0
	var animation: AnimationPlayer = entity.animation
	if entity.group == "players":
		_update_swimming_pose(entity, moving, delta)
	if not is_instance_valid(animation):
		return
	if entity.swimming:
		animation.speed_scale = 1.0
		if Motion.play(animation, SwimMotion.SWIM if moving else SwimMotion.TREAD, true, 0.18):
			return
	if (animation.is_playing() and animation.current_animation in ACTION_CLIPS
			and animation.get_animation(animation.current_animation).loop_mode == Animation.LOOP_NONE):
		return
	var clip := &"Idle"
	if entity.block:
		clip = &"Block"
	elif moving:
		clip = &"Run" if entity.running else (&"Carry" if entity.carry else &"Walk")
	elif entity.labor != &"":
		clip = entity.labor
	var reference := 4.4 if entity.running else 3.0
	if entity.group == "animals":
		reference = 3.25 if entity.running else 1.45
	animation.speed_scale = clampf(float(entity.motion_speed) / reference, 0.74, 1.28) if moving else 1.0
	if not Motion.play(animation, clip, true, 0.12):
		Motion.play(animation, &"Walk" if moving else &"Idle", true, 0.12)

func _update_swimming_pose(entity: Dictionary, moving: bool, delta: float) -> void:
	var visual: Node3D = entity.visual
	var tilt := 0.0
	var height := 0.0
	if entity.swimming:
		tilt = 1.18 if moving else 0.22
		height = World.WATER_SURFACE_Y - (0.13 if moving else 0.84)
		if not _reduced_motion:
			height += sin(float(_frame.get("game_time", 0.0)) * 8.0) * 0.025
	var weight := 1.0 if _reduced_motion else 1.0 - exp(-9.0 * delta)
	visual.rotation.x = lerpf(visual.rotation.x, tilt, weight)
	visual.position.y = lerpf(visual.position.y, height, weight)
	var nameplate: Label3D = entity.nameplate
	if is_instance_valid(nameplate):
		nameplate.position.y = lerpf(nameplate.position.y, 0.65 if entity.swimming else 1.85, weight)

func _pick_entity(cursor: Vector2, group: String, owner := "") -> String:
	var ray := _cursor_ray(cursor)
	var closest := INF
	var hit := ""
	for entity: Dictionary in _entities.values():
		if entity.group != group or (not owner.is_empty() and entity.owner != owner):
			continue
		var node: Node3D = entity.node
		var distance := _hit_distance(ray, node.position, entity.extent)
		if distance < closest:
			closest = distance
			hit = entity.id
	return hit

func _nearby_id(group: String) -> String:
	var player: Dictionary = _frame.get("players", {}).get(_own_id, {})
	if player.is_empty():
		return ""
	var origin := _point(player)
	var selected := ""
	var limit := PICKUP_REACH * PICKUP_REACH + 0.0001
	var entries: Dictionary = _frame.get(group, {})
	for id: String in entries:
		var record: Dictionary = entries[id]
		if group == "captives" and str(record.get("owner", "")) not in ["", _own_id]:
			continue
		var distance := origin.distance_squared_to(_point(record))
		if distance < limit:
			limit = distance
			selected = id
	return selected

func _update_hint() -> void:
	if not is_instance_valid(_hint):
		return
	var captive: Dictionary = _frame.get("captives", {}).get(get_nearby_captive_id(), {})
	var drop: Dictionary = _frame.get("drops", {}).get(get_nearby_drop_id(), {})
	var message := ""
	var anchor := Vector3.ZERO
	if not captive.is_empty() and int(captive.get("remaining", 0)) == 0:
		var freed := not str(captive.get("owner", "")).is_empty()
		message = ("Поговорить" if freed else "Открыть клетку") if _language == "ru" else ("Talk" if freed else "Free captive")
		anchor = _ground(_point(captive)) + Vector3.UP * 1.66
	elif not drop.is_empty():
		var item := str(drop.get("item", ""))
		message = ("%s %s ×%d" % ["Подобрать" if _language == "ru" else "Pick up",
			Inventory.item_name(item, _language), int(drop.get("qty", 1))])
		anchor = _ground(_point(drop)) + Vector3.UP * 0.73
	_hint.visible = not message.is_empty()
	if _hint.visible:
		_hint.text = "%s  %s" % [_interact_key, message]
		_hint.position = anchor

func _observe_world_sounds(events: Array, initial: bool) -> void:
	for event: Dictionary in events:
		var serial := int(event.get("id", 0))
		if serial <= _sound_serial:
			continue
		_sound_serial = serial
		if initial or _reduced_motion:
			continue
		var point: Vector2 = event.get("position", Vector2.ZERO)
		var cell := Vector2i(point.round())
		match str(event.get("cue", "")):
			"stone-break":
				_scatter_stone(point)
			"wood-chop", "stone-hit":
				var record: Dictionary = _resources.get(cell, {})
				if not record.is_empty() and record.available:
					var shake := create_tween()
					shake.tween_property(record.node, "rotation:z", 0.065, 0.07)
					shake.tween_property(record.node, "rotation:z", 0.0, 0.14)

func _scatter_stone(point: Vector2) -> void:
	if _quality == "low":
		return
	for index in range(4):
		var shard := _models.instantiate_model("stone")
		if shard == null:
			return
		shard.scale *= 0.21
		shard.position = _ground(point) + Vector3.UP * 0.28
		_effects.add_child(shard)
		var angle := float(index) * TAU / 4.0
		var end := _ground(point) + Vector3(cos(angle), 0.01, sin(angle)) * 0.75
		var tween := create_tween()
		tween.tween_property(shard, "position", end, 0.22)
		tween.tween_property(shard, "scale", Vector3.ZERO, 0.19)
		tween.tween_callback(shard.queue_free)

func _fence_connections(cell: Vector2i) -> Array[Vector2i]:
	return Placement.fence_connections(cell, _frame.get("buildings", {}), _occupied)

static func _fence_yaw(connections: Array[Vector2i], turns: int) -> float:
	if connections.is_empty():
		return PI * 0.5 if turns % 2 == 0 else 0.0
	# Junction arms use world directions and the holder stays aligned to X.
	return 0.0 if Vector2i.LEFT in connections or Vector2i.RIGHT in connections else PI * 0.5

func _camp_fire_position(target: Vector2) -> Vector2:
	var cell := Vector2i(target.round())
	var captives: Dictionary = _frame.get("captives", {})
	for offset: Vector2i in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)]:
		var spot := cell + offset
		if not _world.is_walkable(spot) or _occupied.has(spot) or not _world.resource_at(spot).is_empty():
			continue
		var near_captive := false
		for captive: Dictionary in captives.values():
			if _point(captive).distance_squared_to(Vector2(spot)) < 0.40:
				near_captive = true
				break
		if not near_captive:
			return Vector2(spot)
	return target + Vector2(-0.62, -0.52)

func _cursor_ray(cursor: Vector2) -> Array[Vector3]:
	var screen := camera.unproject_position(_ground(cursor))
	return [camera.project_ray_origin(screen), camera.project_ray_normal(screen)]

func _hit_distance(ray: Array[Vector3], base: Vector3, extent: Vector3) -> float:
	var box := AABB(base - Vector3(extent.x * 0.5, 0.04, extent.z * 0.5), extent + Vector3.UP * 0.04)
	var point: Variant = box.intersects_ray(ray[0], ray[1])
	return ray[0].distance_squared_to(point) if point is Vector3 else INF

func _label(value: String, color: Color, font_size: int) -> Label3D:
	var label := Label3D.new()
	label.text = value
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = font_size
	label.outline_size = 6
	label.pixel_size = 0.007
	label.modulate = color
	return label

func _tile(size: Vector2, color: Color, height: float) -> MeshInstance3D:
	var tile := MeshInstance3D.new()
	var shape := PlaneMesh.new()
	shape.size = size
	shape.center_offset.y = height
	tile.mesh = shape
	tile.material_override = _flat_material(color)
	tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return tile

func _create_book() -> Node3D:
	var stand := Node3D.new()
	stand.name = "SettlementBook"
	stand.rotation.y = 0.55
	var blocks := [
		[Vector3(0.13, 0.65, 0.13), Vector3(0.0, 0.32, 0.0), Color("67472e")],
		[Vector3(0.48, 0.10, 0.36), Vector3(0.0, 0.64, 0.0), Color("483223")],
		[Vector3(0.41, 0.06, 0.30), Vector3(0.0, 0.71, 0.0), Color("7c4b2d")],
		[Vector3(0.36, 0.04, 0.26), Vector3(0.0, 0.75, 0.0), Color("ead09b")],
		[Vector3(0.038, 0.015, 0.25), Vector3(0.0, 0.78, 0.0), Color("876743")],
	]
	for part: Array in blocks:
		var block := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = part[0]
		var material := StandardMaterial3D.new()
		material.albedo_color = part[2]
		mesh.material = material
		block.mesh = mesh
		block.position = part[1]
		stand.add_child(block)
	return stand

func _flat_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material

static func _meshes(node: Node3D) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		meshes.append(node)
	for child in node.find_children("*", "MeshInstance3D", true, false):
		meshes.append(child as MeshInstance3D)
	return meshes

static func _remove_shadows(node: Node3D) -> void:
	for mesh in _meshes(node):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func _resource_size(source: String) -> Vector2:
	var factor := 1.45 if source == "wood" else (1.04 if source in ["stone", "iron_ore"] else 0.74)
	return Vector2.ONE * factor

static func _heading_for(cell: Vector2i) -> float:
	return float(posmod(hash(cell), 1000)) * TAU / 1000.0

static func _ground(point: Vector2) -> Vector3:
	return Vector3(point.x, 0.0, point.y)

static func _point(record: Dictionary) -> Vector2:
	return Vector2(float(record.get("x", 0.0)), float(record.get("y", 0.0)))

static func _foundation(anchor: Vector2, footprint: Vector2i) -> Vector2:
	return anchor + (Vector2(footprint) - Vector2.ONE) * 0.5

static func _face(node: Node3D, direction: Vector2) -> void:
	if direction.length_squared() > 0.002:
		node.rotation.y = atan2(direction.x, direction.y)
