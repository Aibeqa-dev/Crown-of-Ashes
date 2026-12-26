extends Node
## Experimental life of the villages in World3D: cottages that differ, and firewood, carts, laundry and beds in the yards.
## The host chooses the places, see scripts/yards.gd. Carts, haystacks and firewood have to be walked around, so the game
## itself draws them, see scripts/yard_things_3d.gd. The rest is a part of the picture.
## Removing the node gives every house its own model back and clears the yards.
##
## var village := VillageOverhaul.attach(view)

const VillageOverhaul = preload("res://GraphicsOverhaul/Village/village_overhaul.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Yards = preload("res://scripts/yards.gd")
const BuildingFade = preload("res://scripts/building_fade_3d.gd")
const LAUNDRY_SHADER = preload("res://GraphicsOverhaul/Village/laundry.gdshader")
const FOLDER := "res://GraphicsOverhaul/Village/models/%s.glb"
const COTTAGES := ["", "cottage_long", "cottage_stone", "cottage_log", "cottage_lean"]
## Houses nearer than this get different models as long as there are enough of them.
const NEIGHBORS := 9.0
const SEARCH_SECONDS := 0.25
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
	var survey := Yards.survey(buildings)
	if survey != _known:
		_known = survey
		_choose_cottages(buildings)
	var plan: Dictionary[String, Array] = {}
	for row: Array in survey:
		if row[5]:
			plan[row[0]] = buildings[row[0]].get("yard", [])
	if plan != _plan:
		_plan = plan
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
		fresh[id] = _cottage_of[id] if _cottage_of.has(id) else free[Yards.seed_of(id) % free.size()]
	_cottage_of = fresh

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
		if Yards.SOLID.has(thing[0]):
			continue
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
