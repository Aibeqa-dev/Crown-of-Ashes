extends RefCounted
## Shows everything of a battle once out of sight, so that the first raid does not stop the game to load it.

const Models = preload("res://scripts/world_models_3d.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const Gatehouse = preload("res://scripts/gatehouse_3d.gd")
const Rampart = preload("res://scripts/rampart_mesh_3d.gd")
const BuildingFade = preload("res://scripts/building_fade_3d.gd")
const Clans = preload("res://scripts/clans.gd")
const Bosses = preload("res://scripts/raid_bosses.gd")
const Engines = preload("res://scripts/siege_engines.gd")
const Warriors = preload("res://scripts/raid_warriors.gd")
const Impact = preload("res://scripts/impact_fx.gd")
const WorldMotion = preload("res://scripts/world_motion_3d.gd")
const Couple = preload("res://scripts/married_couple.gd")
const Elshibek = preload("res://scripts/elshibek.gd")
const WorldSounds = preload("res://scripts/world_sounds_3d.gd")
const ShieldShards = preload("res://scripts/shield_shards_3d.gd")

const REHEARSAL_FRAMES := 4
# Fighters that are drawn once while the world opens.
const REHEARSAL_DEPTH := 300.0

var _rehearsal: Node3D
var _rehearsal_frames := 0
var _battle_rehearsed := false
# Keep the alpha shader alive when the rehearsal mesh leaves the tree.
var _fade_materials: Array[Material] = []
var _view: Node3D

func _init(view: Node3D) -> void:
	_view = view

## Loads the models of a fight while the world opens. Otherwise the first raider, guard or engine of each kind
## stops the picture for a moment in the middle of the battle.
func prepare_battle() -> void:
	var everybody := cast()
	var bodies: Array = everybody.bodies
	Avatar.prepare(bodies, everybody.tools)
	_prepare_landscape()
	WorldSounds.Library.prepare()
	for model in ["rival"] + Engines.KINDS.keys():
		_view._models.instantiate_model(model, true).free()
	var hero: Node3D = _view._models.instantiate_model("player", true)
	var rigs := hero.find_children("*", "Skeleton3D", true, false)
	if not rigs.is_empty():
		Avatar.prepare_heroes(rigs[0])
	hero.free()
	_rehearse(bodies)

## Everybody who can be met in the world, and what they hold.
static func cast() -> Dictionary:
	var tools: Array = ["stone_knife"] + Avatar.ROLE_TOOLS.values() + Avatar.OFFHAND.values()
	var bodies := ["rival", "commander", "enforcer", "sentry", "guard"]
	bodies.append_array(Bosses.BOSSES.keys() + [Elshibek.VARIANT])
	bodies.append_array(Warriors.KINDS.keys())
	for fighter: Dictionary in Clans.FIGHTERS.values():
		bodies.append(fighter.body)
		tools.append(fighter.weapon)
	for body: String in Models.RESIDENTS.values():
		if body not in bodies:
			bodies.append(body)
	bodies.append_array(Couple.PEOPLE.keys())
	return {"bodies": bodies, "tools": tools}

## Load the small set of harvestable models under the loading cover. The
## transform depends on the resource, while rotation and growth vary by cell.
func _prepare_landscape() -> void:
	for tree: String in Models.TREES:
		for asset: String in Models.VARIANTS[tree]:
			_prepare_resource(asset, "wood")
	for source: String in Models.RESOURCES:
		var kind: String = Models.RESOURCES[source]
		for asset: String in Models.VARIANTS.get(kind, [kind]):
			_prepare_resource(asset, source)
	for kind: String in _view.PLACE_MODELS.values():
		var place: Node3D = _view._models.instantiate_model(kind)
		if place != null:
			place.free()

func _prepare_resource(asset: String, source: String) -> void:
	var model: Node3D = _view._models.instantiate_model(asset)
	if model == null:
		return
	_view._models.fit_model(model, _view._resource_size(source), 0.0, source == "wood")
	_view._resource_fits[asset] = model.transform
	model.free()

func _begin_rehearsal() -> void:
	_rehearsal_frames = REHEARSAL_FRAMES
	if is_instance_valid(_rehearsal):
		return
	_rehearsal = Node3D.new()
	_rehearsal.name = "Rehearsal"
	_rehearsal.position.y = -REHEARSAL_DEPTH
	_view.add_child(_rehearsal)

## Draws one fighter of every kind deep under the ground, so that the graphics driver builds their shaders now and not in battle.
func _rehearse(bodies: Array) -> void:
	if _battle_rehearsed:
		return
	_battle_rehearsed = true
	_begin_rehearsal()
	for body: String in bodies:
		for clan: String in ["", Clans.FIGHTERS.keys()[0]]:
			var figure: Node3D = _view._models.instantiate_model("rival", true)
			_rehearsal.add_child(figure)
			Avatar.apply(figure, _view._resident_look(body), "", body, true, false, clan)
	for undressed: bool in [false, true]:
		var hero: Node3D = _view._models.instantiate_model("player", true)
		_rehearsal.add_child(hero)
		Avatar.apply(hero, {}, "", "", false, undressed)
	_rehearsal.add_child(_view._models.instantiate_model("loot_death_backpack"))
	for animal: String in Models.ANIMAL_SCALE:
		_rehearsal.add_child(_view._models.animal_model(animal))
	for cue: String in ["stone-break", "tree-fall"]:
		var burst := Impact.new()
		_rehearsal.add_child(burst)
		burst.burst(cue, 0, false)
	var arrow := WorldMotion.Arrow.new()
	_rehearsal.add_child(arrow)
	arrow.setup(Vector3.ZERO, Vector3.FORWARD * 20.0, null, func(_at: Vector3) -> void: pass)
	arrow.kindle(null)
	for engine: String in Engines.KINDS:
		_rehearsal.add_child(_view._models.instantiate_model(engine, true))
	for remains: Node3D in _view._battlefield.samples():
		_rehearsal.add_child(remains)
	_rehearsal.add_child(_view._omens.sample())
	for chip: bool in [true, false]:
		ShieldShards.scatter(_rehearsal, Transform3D.IDENTITY, Vector3.ZERO, chip, func(_at: Vector2) -> Vector3: return Vector3.DOWN * 1000.0, Callable())

func _rehearse_occlusion() -> void:
	# Use the same meshes, surfaces and pass as a building obscuring the hero.
	_fade_materials.clear()
	var samples: Array[Node3D] = [Gatehouse.create(_view.WIDE_GATE_HEIGHT)]
	for stone: bool in [false, true]:
		var wall := MeshInstance3D.new()
		wall.mesh = Rampart.section(stone, _view.FENCE_HEIGHT, 1.0, Rampart.NORTH)
		samples.append(wall)
	for kind in ["house", "town_hall"]:
		samples.append(_view._models.instantiate_model(kind))
	for building in samples:
		_rehearsal.add_child(building)
		var surfaces: Array[MeshInstance3D] = _view._meshes(building)
		BuildingFade.new(surfaces, true).update(true, 0.0, true)
		for mesh in surfaces:
			# Force only the rehearsal instances to submit even if the camera
			# jumps to a distant saved position before the first draw.
			RenderingServer.instance_set_ignore_culling(mesh.get_instance(), true)
			for surface in mesh.mesh.get_surface_count():
				_fade_materials.append(mesh.get_active_material(surface))

## Once the initial terrain and lighting have been drawn, exercise the real
## building surfaces for one covered frame. Their alpha pass can have different
## specializations from the unloaded scene, even with the same materials.
func prepare_occlusion() -> void:
	if DisplayServer.get_name() == "headless" or not RenderingServer.render_loop_enabled:
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_view._warming_fades = true
	await RenderingServer.frame_post_draw
	_view._warming_fades = false
	for fade in _view._warm_fades:
		fade.update(false, 0.0, true)
	_view._warm_fades.clear()

func _end_rehearsal() -> void:
	if _rehearsal == null:
		return
	_rehearsal_frames -= 1
	if _rehearsal_frames <= 0:
		_rehearsal.queue_free()
		_rehearsal = null
