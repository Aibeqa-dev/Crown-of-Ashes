extends Node
## Experimental life of the villages in World3D: cottages that differ, and firewood, carts, laundry and beds in the yards.
## Only the picture knows about it. The things have no collision and never stand on a path, before a door or on a resource.
## Every player sees the same yards, because they depend on the buildings and the land alone.
## Removing the node gives every house its own model back and clears the yards.
##
## var village := VillageOverhaul.attach(view)

const VillageOverhaul = preload("res://GraphicsOverhaul/Village/village_overhaul.gd")
const Placement = preload("res://scripts/building_placement.gd")
const BuildingFade = preload("res://scripts/building_fade_3d.gd")
const LAUNDRY_SHADER = preload("res://GraphicsOverhaul/Village/laundry.gdshader")
const FOLDER := "res://GraphicsOverhaul/Village/models/%s.glb"
const COTTAGES := ["", "cottage_long", "cottage_stone", "cottage_log", "cottage_lean"]
## Houses nearer than this get different models as long as there are enough of them.
const NEIGHBORS := 9.0
const SEARCH_SECONDS := 0.25
## What people keep beside each kind of building, the most typical first.
const WISHES := {
	"house": ["woodpile", "laundry", "garden", "bench", "stores", "haystack"],
	"player_house": ["woodpile", "garden", "laundry", "bench"],
	"builder_hut": ["cart", "woodpile"], "carpenter": ["woodpile", "cart"], "smith": ["stores", "woodpile"],
	"warehouse": ["cart", "stores", "stores"], "trader": ["cart", "stores"], "kitchen": ["woodpile", "stores"],
	"tavern": ["stores", "bench", "woodpile"], "washhouse": ["laundry", "laundry"], "tailor": ["laundry", "stores"],
	"herbalist": ["garden", "bench"], "settlement_center": ["bench", "stores"], "pen": ["haystack"], "church": ["bench"],
}
const THINGS_OF_A_HOUSE := 4
## These lean on the wall. The others need air around them and stand a little away from it.
const AT_WALL := ["woodpile", "stores", "bench"]
## Distance from the middle of a path that stays free.
const PATH_AT_WALL := 0.62
const PATH_FREE := 0.95
## The others stand up to this many cells from the walls.
const YARD := 2
## A piece of fence closes the yard behind these.
const FENCED := ["laundry", "haystack"]
const OPEN_FIRES := ["campfire", "bonfire"]
## Half of the ground around a thing where feet have worn the grass away.
const BARE := 0.35
const OWN_MESH := &"village_overhaul_mesh"
const RAIN := 0.08

var enabled := true:
	set(value):
		if enabled == value:
			return
		enabled = value
		if _view == null:
			return
		if enabled:
			_refresh()
		else:
			_restore()

var _view: Node3D
var _until_search := 0.0
var _known: Array = []
## Things in the yards by building: name, place on the map and turn.
var _plan: Dictionary[String, Array] = {}
var _cottage_of: Dictionary[String, String] = {}
var _yards: Dictionary[String, Node3D] = {}
## Bare ground under the things, among the yards of the game.
var _worn: Array[Rect2] = []
var _cloth := ShaderMaterial.new()
var _dry := true

static func attach(view: Node3D) -> Node:
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		return null
	var node := VillageOverhaul.new()
	node.name = "VillageOverhaul"
	node._view = view
	# New meshes must be there before the materials are looked for.
	node.process_priority = view.process_priority + 60
	node._cloth.shader = LAUNDRY_SHADER
	node._cloth.set_shader_parameter(&"grain", load("res://art/ash/fabric/cloth_grain.png"))
	node._cloth.set_shader_parameter(&"relief", load("res://art/ash/fabric/cloth_normal.png"))
	view.add_child(node)
	node._refresh()
	return node

func _exit_tree() -> void:
	if enabled:
		_restore()

func _process(delta: float) -> void:
	if not enabled:
		return
	_until_search -= delta
	if _until_search <= 0.0:
		_until_search = SEARCH_SECONDS
		_refresh()

func _refresh() -> void:
	var buildings: Dictionary = _view._frame.get("buildings", {})
	var survey := _survey(buildings)
	if survey != _known:
		_known = survey
		_choose_cottages(buildings)
		_plan = _furnish(buildings)
		_grow_over()
	_tread()
	for id in _plan:
		var entity: Dictionary = _view._entities.get("buildings:" + id, {})
		if not entity.is_empty() and is_instance_valid(entity.get("visual")) and entity.spec != "site":
			_rebuild(entity)
			_stock(id, entity)
	for id: String in _yards.keys():
		if not is_instance_valid(_yards[id]):
			_yards.erase(id)
		elif not _plan.has(id):
			_yards[id].queue_free()
			_yards.erase(id)
	_weather()

## Everything the yards depend on, in one order for all players.
static func _survey(buildings: Dictionary) -> Array:
	var ids := buildings.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	return ids.map(func(id: String) -> Array:
		var building: Dictionary = buildings[id]
		return [id, building.type, Vector2i(Placement.point(building).round()), Placement.turns_of(building),
			Placement.size_of(building), float(building.get("progress", 100.0)) >= 100.0])

func _choose_cottages(buildings: Dictionary) -> void:
	var fresh: Dictionary[String, String] = {}
	for row: Array in _known:
		var id: String = row[0]
		if row[1] != "house" or not row[5]:
			continue
		var free := COTTAGES.duplicate()
		for other: String in fresh:
			if free.size() > 1 and Placement.point(buildings[other]).distance_to(Vector2(row[2])) < NEIGHBORS:
				free.erase(fresh[other])
		# A house keeps the walls it was seen with.
		fresh[id] = _cottage_of[id] if _cottage_of.has(id) else free[_seed(id) % free.size()]
	_cottage_of = fresh

func _furnish(buildings: Dictionary) -> Dictionary[String, Array]:
	var plan: Dictionary[String, Array] = {}
	var taken := {}
	for row: Array in _known:
		var building: Dictionary = buildings[row[0]]
		for cell in Placement.building_cells(building):
			taken[cell] = true
		if not Placement.is_fence(row[1]):
			taken[Placement.entrance_of(building)] = true
		if Placement.is_gate(building) or row[1] in OPEN_FIRES or row[1] == "well":
			# People gather around a fire and a well and walk through gates.
			for x in range(-1, 2):
				for y in range(-1, 2):
					taken[row[2] + Vector2i(x, y)] = true
	for row: Array in _known:
		if not row[5]:
			continue
		var id: String = row[0]
		var things := []
		plan[id] = things
		var wishes: Array = WISHES.get(row[1], []).duplicate()
		if row[1] == "house":
			# Everyone needs firewood. The rest differs from yard to yard.
			var rest := wishes.slice(1)
			wishes = [wishes[0]]
			var roll := _seed(id) / 7
			while not rest.is_empty():
				wishes.append(rest.pop_at(roll % rest.size()))
				roll /= 5
		var kept := 0
		for wish: String in wishes:
			if row[1] == "house" and kept == THINGS_OF_A_HOUSE:
				break
			var spot := _spot(row, wish, taken, _seed(id + wish))
			if not spot.is_empty():
				taken[spot[0]] = true
				kept += 1
				things.append([wish, Vector2(spot[0]) + spot[1], spot[2]])
				if wish in FENCED:
					things.append(["fence", Vector2(spot[0]) + spot[1].normalized() * 0.47, spot[2]])
	return plan

## A free cell beside the walls: the cell, a shift inside it and the turn that puts the back of the thing to the wall.
func _spot(row: Array, thing: String, taken: Dictionary, roll: int) -> Array:
	var building := Rect2i(row[2], row[4])
	var at_wall := thing in AT_WALL
	var reach := 1 if at_wall else YARD
	var spots := []
	for x in range(building.position.x - reach, building.end.x + reach):
		for y in range(building.position.y - reach, building.end.y + reach):
			var cell := Vector2i(x, y)
			var away := cell - cell.clamp(building.position, building.end - Vector2i.ONE)
			# A corner has no wall to lean on.
			if away == Vector2i.ZERO or (at_wall and away.x != 0 and away.y != 0) or not _is_free(cell, taken, PATH_AT_WALL if at_wall else PATH_FREE):
				continue
			var side := Vector2(away.x, 0) if absi(away.x) >= absi(away.y) else Vector2(0, away.y)
			spots.append([cell, side.sign() * (0.0 if at_wall else 0.06), atan2(side.x, side.y)])
	if spots.is_empty():
		return []
	if thing == "cart":
		# A cart waits close to the walls when there is room.
		var near := spots.filter(func(spot: Array) -> bool: return building.grow(1).has_point(spot[0]))
		if not near.is_empty():
			spots = near
	return spots[roll % spots.size()]

## Leaning things keep to the wall, so a path may pass closer to them.
func _is_free(cell: Vector2i, taken: Dictionary, path_distance: float) -> bool:
	var world: RefCounted = _view._world
	if taken.has(cell) or not world.is_walkable(cell) or not world.is_buildable(cell) or not world.resource_at(cell).is_empty() or world._is_road(cell):
		return false
	if path_distance == PATH_FREE:
		# The shore stays open.
		for x in range(-1, 2):
			for y in range(-1, 2):
				if world.terrain(cell + Vector2i(x, y)) != "plain":
					return false
	var at := Vector2(cell)
	for path: PackedVector2Array in _view._village.paths:
		for i in path.size() - 1:
			if at.distance_to(Geometry2D.get_closest_point_to_segment(at, path[i], path[i + 1])) < path_distance:
				return false
	return true

static func _seed(text: String) -> int:
	return absi(hash([text, "yard"]))

## Gives a finished house its own walls and roof. The plot, the chimney and the smoke stay in place.
func _rebuild(entity: Dictionary) -> void:
	var cottage: String = _cottage_of.get(entity.id, "")
	var body := _body(entity.visual)
	if entity.spec != "house" or cottage.is_empty() or body == null or body.has_meta(OWN_MESH):
		return
	# A house that is see-through right now holds copies of its materials. It changes when it is solid again.
	if entity.fade != null and not entity.fade.is_solid():
		return
	var own := body.mesh
	body.set_meta(OWN_MESH, own)
	var mesh := _mesh(cottage, "Body")
	# The windows light up and the walls get wet through the materials of the game.
	for surface in mesh.get_surface_count():
		for other in own.get_surface_count():
			var material := own.surface_get_material(other)
			if material != null and material.resource_name == mesh.surface_get_material(surface).resource_name:
				mesh.surface_set_material(surface, material)
	_change(entity, body, mesh)

func _change(entity: Dictionary, body: MeshInstance3D, mesh: Mesh) -> void:
	for surface in body.get_surface_override_material_count():
		body.set_surface_override_material(surface, null)
	body.mesh = mesh
	if entity.fade != null:
		var meshes: Array[MeshInstance3D] = [body]
		entity.fade = BuildingFade.new(meshes)
	if enabled:
		_dress(entity.visual)

## Puts the things of one yard on the ground. They hang on the building, so they disappear with it.
func _stock(id: String, entity: Dictionary) -> void:
	# Untyped: the building may have taken its yard with it, and a freed node can't go into a typed variable.
	var yard: Variant = _yards.get(id)
	if is_instance_valid(yard) and yard.get_parent() == entity.node and yard.get_meta(&"plan") == _plan[id] \
			and yard.get_meta(&"land") == _view._surface_revision:
		return
	if is_instance_valid(yard):
		yard.queue_free()
	yard = Node3D.new()
	yard.name = "Yard"
	yard.set_meta(&"plan", _plan[id])
	yard.set_meta(&"land", _view._surface_revision)
	_yards[id] = yard
	entity.node.add_child(yard)
	for thing: Array in _plan[id]:
		var holder := Node3D.new()
		holder.name = thing[0]
		yard.add_child(holder)
		holder.global_transform = Transform3D(Basis(Vector3.UP, thing[2]), _view._ground(thing[1]))
		var model: String = "yard_" + str(thing[0])
		_add(holder, "Body", _mesh(model, "Body"))
		if thing[0] == "laundry":
			var cloth := _add(holder, "Cloth", _mesh(model, "Cloth"))
			cloth.material_override = _cloth
			cloth.visible = _dry
	_dress(yard)
	_cover(yard)

func _add(holder: Node3D, part: String, mesh: Mesh) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.name = part
	visual.mesh = mesh
	holder.add_child(visual)
	return visual

func _dress(model: Node) -> void:
	var materials := _view.get_node_or_null(^"MaterialOverhaul")
	if materials != null and materials.enabled:
		materials.dress(model)

## Grass must not grow through a bed or a cart. The game forgets these places when it draws its yards again.
func _tread() -> void:
	var ground: RefCounted = _view._village
	if _worn.is_empty():
		for id in _plan:
			for thing: Array in _plan[id]:
				if thing[0] != "fence":
					_worn.append(Rect2(thing[1], Vector2.ZERO).grow(BARE))
	if not _worn.is_empty() and _worn[0] not in ground._yards:
		ground._yards.append_array(_worn)
		ground.origin = Vector2i.MAX

func _grow_over() -> void:
	for place in _worn:
		_view._village._yards.erase(place)
	if not _worn.is_empty():
		_view._village.origin = Vector2i.MAX
	_worn.clear()

## Snow lies on the things as on the roofs, and nobody leaves the laundry out in the rain.
func _weather() -> void:
	_cloth.set_shader_parameter(&"pace", 0.0 if _view._reduced_motion else 1.0)
	_dry = _view.weather.wet < RAIN and _view.weather.snow < RAIN and _view.weather.gale < 0.5
	for id in _yards:
		_cover(_yards[id])

func _cover(yard: Node3D) -> void:
	var cap: Material = _view._models.snow_cap()
	for thing in yard.get_children():
		for visual: MeshInstance3D in thing.get_children():
			if visual.name == &"Cloth":
				visual.visible = _dry
			else:
				visual.material_overlay = cap

func _restore() -> void:
	for id in _yards:
		if is_instance_valid(_yards[id]):
			_yards[id].queue_free()
	_yards.clear()
	_known = []
	_plan = {}
	if not is_instance_valid(_view):
		return
	_grow_over()
	for entity: Dictionary in _view._entities.values():
		if entity.group != "buildings" or not is_instance_valid(entity.get("visual")):
			continue
		var body := _body(entity.visual)
		if body != null and body.has_meta(OWN_MESH):
			var own: Mesh = body.get_meta(OWN_MESH)
			body.remove_meta(OWN_MESH)
			_change(entity, body, own)

static func _body(model: Node) -> MeshInstance3D:
	if model is MeshInstance3D:
		return model
	return model.find_child("Body", true, false) as MeshInstance3D

static func _mesh(model: String, part: String) -> Mesh:
	var scene: Node = (load(FOLDER % model) as PackedScene).instantiate()
	var found: MeshInstance3D = scene if scene is MeshInstance3D else scene.find_child(part, true, false)
	var mesh := found.mesh
	scene.free()
	return mesh
