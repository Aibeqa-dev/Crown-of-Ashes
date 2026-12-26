extends RefCounted
## Draws the carts, haystacks and firewood that stop people, with the new graphics and without them.
## The host chooses the places, see yards.gd. The things hang on their building, so they disappear with it.

const Yards = preload("res://scripts/yards.gd")
const MODEL := "res://GraphicsOverhaul/Village/models/yard_%s.glb"
const SEARCH_SECONDS := 0.25

## The things of each building under one node.
var holders: Dictionary[String, Node3D] = {}

var _until_search := 0.0

func advance(delta: float, entities: Dictionary, buildings: Dictionary, ground: Callable, land: int, snow_cap: Material) -> void:
	_until_search -= delta
	if _until_search > 0.0:
		return
	_until_search = SEARCH_SECONDS
	for id: String in holders.keys():
		if not is_instance_valid(holders[id]):
			holders.erase(id)
	for id: String in buildings:
		var entity: Dictionary = entities.get("buildings:" + id, {})
		if not entity.is_empty():
			_keep(id, entity.node, buildings[id].get("yard", []), ground, land)
	for holder: Variant in holders.values():
		for thing: MeshInstance3D in holder.get_children():
			thing.material_overlay = snow_cap

func _keep(id: String, building: Node3D, yard: Array, ground: Callable, land: int) -> void:
	var things := yard.filter(func(thing: Array) -> bool: return Yards.SOLID.has(thing[0]))
	var holder: Variant = holders.get(id)
	if is_instance_valid(holder):
		if holder.get_parent() == building and holder.get_meta(&"things") == things and holder.get_meta(&"land") == land:
			return
		holder.queue_free()
		holders.erase(id)
	if things.is_empty():
		return
	holder = Node3D.new()
	holder.name = "SolidThings"
	holder.set_meta(&"things", things)
	holder.set_meta(&"land", land)
	building.add_child(holder)
	holders[id] = holder
	for thing: Array in things:
		var visual := MeshInstance3D.new()
		visual.name = thing[0]
		visual.mesh = _mesh(thing[0])
		holder.add_child(visual)
		visual.global_transform = Transform3D(Basis(Vector3.UP, thing[2]), ground.call(thing[1]))

static func _mesh(kind: String) -> Mesh:
	var scene: Node = (load(MODEL % kind) as PackedScene).instantiate()
	var found: MeshInstance3D = scene if scene is MeshInstance3D else scene.find_child("Body", true, false)
	var mesh := found.mesh
	scene.free()
	return mesh
