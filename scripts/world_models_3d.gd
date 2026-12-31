extends RefCounted

const RaidEquipment = preload("res://scripts/raid_equipment_3d.gd")

const Animals = preload("res://art/models/medieval_animals.gd")
const Motion = preload("res://scripts/asset_motion_3d.gd")
const Catalogue = preload("res://data/asset_catalog_3d.gd")
const Items = preload("res://scripts/inventory_system.gd")
const FallingTrunk = preload("res://scripts/falling_trunk.gd")
const Canopy = preload("res://art/ash/canopy.gdshader")
const Foliage = preload("res://art/nature/foliage.gdshader")
const Matter = preload("res://art/nature/matter.gdshader")
const SnowCap = preload("res://art/ash/snow_cap.gdshader")
const FIELDS = preload("res://art/valley_fields.png")
const ASH_BUILDING_PATH := "res://art/ash/buildings/%s.glb"
const ASH_NATURE_PATH := "res://art/ash/nature/%s.glb"
const TREE_PATH := "res://GraphicsOverhaul/Vegetation/models/%s.glb"
const ASH_LOOT_PATH := "res://art/ash/loot/%s.glb"
const ASH_SIEGE_PATH := "res://art/ash/siege/%s.glb"
const SIEGE := ["ram", "catapult"]
const ASH_PLACES_PATH := "res://art/ash/places/%s.glb"
const PLACES := ["old_smithy", "lost_mine", "shrine", "brazier", "ballista", "bear_den", "fur_heap"]
## Tools without a model of their own for the ground: the one from the hand lies flat.
const LYING := {"dawn_blade": "res://art/ash/tools/dawn_blade.glb", "hand_torch": "res://art/ash/tools/torch.glb"}
const NATURE_PROPS := ["pine", "spruce", "birch", "tree", "stump", "banner", "old_camp", "ruins"]
# Extra shapes of the same thing. The cell picks one, so neighbors do not look copied.
const VARIANTS := {"tree": ["tree", "tree_b", "tree_c", "tree_d", "tree_e", "tree_dry"], "birch": ["birch", "birch_b", "birch_c", "birch_d"],
	"pine": ["pine", "pine_b", "pine_c", "pine_dry"], "spruce": ["spruce", "spruce_b", "spruce_c", "spruce_d", "spruce_dry"],
	"rock": ["rock", "rock_b", "rock_c", "rock_d", "rock_e", "rock_f", "rock_g", "rock_h"]}
# A dead tree stands last in its list, and only one of so many trees is dead.
const DRY := "_dry"
const LIVING_PER_DRY := 11
const TREES := ["tree", "birch", "spruce", "pine"]
# Undergrowth that only decorates the land. The terrain plants it.
const UNDERGROWTH := ["fern", "bush", "shrub", "nettle", "sapling", "flowers", "tall_grass", "pebbles", "old_stump", "fallen_log", "old_log",
	"cattails", "river_stones"]

# Leaf colors in the shade, in the sun, and where a crown turns warmer.
const LEAF_PAINT := {
	"tree": [Vector3(0.010, 0.028, 0.012), Vector3(0.112, 0.160, 0.044), Vector3(0.190, 0.172, 0.046)],
	"birch": [Vector3(0.026, 0.044, 0.010), Vector3(0.200, 0.215, 0.058), Vector3(0.330, 0.240, 0.056)],
	"spruce": [Vector3(0.005, 0.016, 0.009), Vector3(0.076, 0.118, 0.050), Vector3(0.118, 0.134, 0.052)],
	"pine": [Vector3(0.010, 0.026, 0.014), Vector3(0.096, 0.136, 0.062), Vector3(0.150, 0.152, 0.060)],
	"bush": [Vector3(0.010, 0.026, 0.010), Vector3(0.096, 0.136, 0.042), Vector3(0.155, 0.146, 0.044)],
	"shrub": [Vector3(0.012, 0.024, 0.011), Vector3(0.104, 0.128, 0.048), Vector3(0.166, 0.140, 0.050)],
	"nettle": [Vector3(0.010, 0.026, 0.010), Vector3(0.088, 0.128, 0.046), Vector3(0.130, 0.138, 0.050)],
	"sapling": [Vector3(0.006, 0.018, 0.010), Vector3(0.082, 0.122, 0.054), Vector3(0.120, 0.136, 0.054)],
	"fern": [Vector3(0.014, 0.034, 0.008), Vector3(0.112, 0.162, 0.042), Vector3(0.170, 0.170, 0.046)],
	"flowers": [Vector3(0.020, 0.038, 0.010), Vector3(0.120, 0.165, 0.040), Vector3(0.180, 0.180, 0.050)],
	"tall_grass": [Vector3(0.024, 0.036, 0.011), Vector3(0.150, 0.180, 0.056), Vector3(0.235, 0.205, 0.080)],
	"cattails": [Vector3(0.012, 0.022, 0.012), Vector3(0.108, 0.136, 0.062), Vector3(0.205, 0.178, 0.086)],
}
# What the leaves turn into in autumn: the shade, the sun and the brightest crowns. Needles stay green.
const FALL_PAINT := {
	"tree": [Vector3(0.050, 0.018, 0.006), Vector3(0.300, 0.105, 0.022), Vector3(0.420, 0.215, 0.030)],
	"birch": [Vector3(0.070, 0.044, 0.006), Vector3(0.440, 0.270, 0.034), Vector3(0.520, 0.360, 0.050)],
	"bush": [Vector3(0.046, 0.016, 0.008), Vector3(0.260, 0.080, 0.026), Vector3(0.340, 0.160, 0.032)],
	"shrub": [Vector3(0.050, 0.024, 0.008), Vector3(0.290, 0.140, 0.030), Vector3(0.380, 0.230, 0.040)],
	"nettle": [Vector3(0.030, 0.026, 0.010), Vector3(0.170, 0.140, 0.050), Vector3(0.220, 0.170, 0.060)],
	"fern": [Vector3(0.036, 0.022, 0.008), Vector3(0.210, 0.130, 0.040), Vector3(0.270, 0.170, 0.050)],
	"tall_grass": [Vector3(0.040, 0.030, 0.012), Vector3(0.270, 0.205, 0.090), Vector3(0.340, 0.250, 0.110)],
	"cattails": [Vector3(0.036, 0.027, 0.013), Vector3(0.235, 0.180, 0.092), Vector3(0.300, 0.232, 0.122)],
}
const CATTAIL_HEAD := Vector3(0.150, 0.078, 0.036)
# These lose their leaves for the winter.
const LEAFLESS := ["tree", "birch", "bush", "shrub"]
# Paint, desaturation, moss and gloss for the solid parts of nature models.
const MATTER := {
	"clay": [Color(0.88, 0.80, 0.70), 0.52, 0.0, 0.25],
	"branch": [Color(1.9, 1.65, 1.35), 0.10, 0.10, 0.0],
	"ore_deposit": [Color(2.0, 1.85, 1.75), 0.60, 0.10, 0.30],
	"rock": [Color(2.55, 2.52, 2.45), 0.60, 0.50, 0.0],
	"stone": [Color(4.6, 4.5, 4.3), 0.65, 0.0, 0.0],
	"birch": [Color(0.92, 0.92, 0.92), 0.0, 0.4, 0.0],
	"tree": [Color(0.80, 0.74, 0.66), 0.0, 0.5, 0.0],
	"pine": [Color(1.05, 0.72, 0.52), 0.0, 0.4, 0.0],
	"spruce": [Color(0.72, 0.64, 0.58), 0.0, 0.4, 0.0],
	"pebbles": [Color(3.8, 3.7, 3.5), 0.65, 0.0, 0.0],
	# Washed by the water: darker and with some shine.
	"river_stones": [Color(2.0, 2.0, 2.0), 0.70, 0.15, 0.45],
	"dry": [Color(1.55, 1.45, 1.32), 0.35, 0.15, 0.0],
	"old_stump": [Color(1.25, 1.15, 1.02), 0.25, 0.45, 0.0],
	"fallen_log": [Color(1.25, 1.15, 1.02), 0.25, 0.5, 0.0],
	"old_log": [Color(1.25, 1.15, 1.02), 0.25, 0.4, 0.0],
}

# Snow must not hide what the player looks for on the ground.
const SNOW_FREE := ["clay", "branch", "stone", "ore_deposit"]

const RESOURCES := {
	"stone": "rock", "branch": "branch", "loose_stone": "stone", "fiber": "grass_tuft",
	"reed": "reed", "clay": "clay", "iron_ore": "ore_deposit", "cotton": "cotton_bush",
	"seeds": "wheat", "herbs": "herbs",
}
const BUILDINGS := {
	"campfire": "campfire", "shelter": "tent", "settlement_center": "town_hall",
	"house": "house", "builder_hut": "workshop", "well": "well",
	"washhouse": "hut", "player_house": "stone_house", "watchtower": "watchtower",
	"bonfire": "bonfire", "carpenter": "sawmill", "smith": "smithy", "warehouse": "warehouse",
	"kitchen": "bakery", "herbalist": "infirmary", "tailor": "weavery", "crematorium": "smelter",
	"trader": "market", "garden": "field", "pen": "coop", "tavern": "tavern", "church": "temple",
	"floor_torch": "torch", "warning_sign": "warning_sign", "wood_fence": "palisade", "stone_fence": "stone_wall",
	"spike_pit": "spike_pit", "jaw_trap": "jaw_trap", "tar_patch": "tar_patch",
	"log_trap": "log_trap", "stake_trench": "spike_pit_open",
	"ballista": "ballista",
}
const RESIDENTS := {
	"idle": "worker", "lumberjack": "worker", "builder": "builder", "guard": "guard",
	"miner": "miner", "hunter": "hunter", "farmer": "farmer", "smith": "smith",
	"cook": "cook", "medic": "medic", "merchant": "merchant", "fisher": "fisher",
}
# Every person moves on one rig. The avatar script dresses it for the role.
const PEOPLE_RIG := "player"
const PEOPLE := [
	"worker", "builder", "guard", "miner", "hunter", "farmer", "smith", "cook", "medic", "merchant", "fisher",
	"archer", "swordsman", "commander", "rival",
	"boss_ulf", "boss_ragna", "boss_gundar", "boss_morana", "elshibek", "asylbek", "gulzhan",
	"shieldman", "arsonist", "bowman", "berserker", "sapper", "armored", "standard_bearer", "drummer", "ladderman",
]
const ITEM_SUBSTITUTES := {
	"fiber": "reed", "rope": "reed", "plank": "wood", "iron_ore": "ore", "iron_pickaxe": "pickaxe",
	"iron_shovel": "shovel", "iron_sword": "stone_sword", "iron_knife": "stone_knife", "iron_shield": "shield",
	"cotton": "wool", "cloth": "fabric", "clothing": "fabric", "padded_clothing": "fabric",
	"animal_fat": "fat", "seeds": "wheat", "nails": "metal_fasteners", "metal_parts": "metal_fasteners",
	"remedy": "medicine", "eggs": "eggs", "camp_meal": "bread", "meal": "bread",
	"raw_meat": "meat", "roast_meat": "meat", "raw_chicken": "meat", "roast_chicken": "meat", "fried_eggs": "eggs", "pig_hide": "leather", "chicken_skin": "leather",
	"feather": "feather", "leather_clothing": "leather",
}
const TEMPORARY_MODELS := [
	"torch", "warning_sign", "captive_cage", "grass_tuft", "cotton_bush",
	"ore_deposit", "fat", "eggs", "feather", "metal_fasteners", "parcel",
]
const ANIMAL_SCALE := {"pig": 0.5, "chicken": 0.4, "wolf": 0.6, "deer": 0.5, "bear": 0.78}
# Box for the cursor and the health bar. Antlers are left out.
const ANIMAL_EXTENT := {
	"pig": Vector3(0.68, 0.49, 0.68), "chicken": Vector3(0.34, 0.32, 0.34),
	"wolf": Vector3(0.74, 0.62, 0.74), "deer": Vector3(0.80, 0.84, 0.80),
	"bear": Vector3(1.20, 0.92, 1.20),
}
# Joints of the animals whose legs bend, in model space. Front legs come first, the right side before the left one.
const LONG_LEGGED := {
	"wolf": {
		"neck": Vector3(0.0, 0.78, 0.36),
		"hips": [Vector3(-0.118, 0.50, 0.245), Vector3(0.118, 0.50, 0.245), Vector3(-0.118, 0.50, -0.395), Vector3(0.118, 0.50, -0.395)],
		"knees": [Vector3(-0.118, 0.290, 0.230), Vector3(0.118, 0.290, 0.230), Vector3(-0.118, 0.355, -0.343), Vector3(0.118, 0.355, -0.343)],
		"walk": {"length": 0.72, "swing": 0.42, "bend": 0.75}, "run": {"length": 0.42, "swing": 0.72, "bend": 1.25},
	},
	"deer": {
		"neck": Vector3(0.0, 1.09, 0.43),
		"hips": [Vector3(-0.135, 0.78, 0.285), Vector3(0.135, 0.78, 0.285), Vector3(-0.135, 0.80, -0.450), Vector3(0.135, 0.80, -0.450)],
		"knees": [Vector3(-0.135, 0.455, 0.290), Vector3(0.135, 0.455, 0.290), Vector3(-0.135, 0.615, -0.400), Vector3(0.135, 0.615, -0.400)],
		"walk": {"length": 0.84, "swing": 0.33, "bend": 0.70}, "run": {"length": 0.46, "swing": 0.60, "bend": 1.30},
	},
	"bear": {
		"neck": Vector3(0.0, 0.90, 0.62),
		"hips": [Vector3(-0.205, 0.58, 0.360), Vector3(0.205, 0.58, 0.360), Vector3(-0.205, 0.56, -0.520), Vector3(0.205, 0.56, -0.520)],
		"knees": [Vector3(-0.205, 0.310, 0.355), Vector3(0.205, 0.310, 0.355), Vector3(-0.205, 0.325, -0.475), Vector3(0.205, 0.325, -0.475)],
		"walk": {"length": 0.95, "swing": 0.36, "bend": 0.70}, "run": {"length": 0.50, "swing": 0.62, "bend": 1.15},
	},
}
# When each leg steps, as a share of the cycle: a walk goes leg by leg, a gallop in pairs.
const WALK_STEPS := [0.25, 0.75, 0.0, 0.5]
const GALLOP_STEPS := [0.0, 0.13, 0.52, 0.63]
const PIG_LEGS: Array[Vector3] = [
	Vector3(-0.25, 0.18, 0.30), Vector3(0.25, 0.18, 0.30),
	Vector3(-0.25, 0.18, -0.49), Vector3(0.25, 0.18, -0.49),
]
const CHICKEN_LEGS: Array[Vector3] = [Vector3(-0.09, 0.11, 0.02), Vector3(0.09, 0.11, 0.02)]

var _scenes: Dictionary = {}
var _meshes: Dictionary = {}
var _animal_meshes: Dictionary = {}
var _animal_clips: Dictionary = {}
var _nature_materials: Dictionary = {}
var _crowns: Dictionary[String, ShaderMaterial] = {}
var _snow_cap := ShaderMaterial.new()
var _wet := 0.0
var _snow := 0.0
var _autumn := 0.0
var _bare := 0.0
var _calm := false
var _low := false
var _fog := {}
var _cube := BoxMesh.new()
var _orb := SphereMesh.new()
var _paint := StandardMaterial3D.new()

func _init() -> void:
	_orb.radial_segments = 8
	_orb.rings = 3
	_paint.vertex_color_use_as_albedo = true
	_paint.roughness = 0.88
	_snow_cap.shader = SnowCap
	_snow_cap.set_shader_parameter(&"fields", FIELDS)

func set_low_detail(low: bool) -> void:
	if _low == low:
		return
	_low = low
	for material: ShaderMaterial in _nature_materials.values():
		_update_nature(material)

func climate(wet: float, snow: float, calm: bool, autumn := 0.0, bare := 0.0) -> void:
	if _wet == wet and _snow == snow and _calm == calm and _autumn == autumn and _bare == bare:
		return
	_autumn = autumn
	_bare = bare
	_wet = wet
	_snow = snow
	_calm = calm
	_snow_cap.set_shader_parameter(&"snow", snow)
	for material: ShaderMaterial in _nature_materials.values():
		_update_nature(material)

## Overlay for buildings while snow lies, null otherwise.
func snow_cap() -> Material:
	return _snow_cap if _snow > 0.01 else null

## Shader values of the fog of war, so trees and rocks darken with the ground around them.
func set_fog(values: Dictionary) -> void:
	_fog.merge(values, true)
	for material: ShaderMaterial in _nature_materials.values():
		for key: StringName in values:
			material.set_shader_parameter(key, values[key])

func _update_nature(material: ShaderMaterial) -> void:
	material.set_shader_parameter(&"rain", _wet)
	material.set_shader_parameter(&"snow", _snow)
	material.set_shader_parameter(&"wind", 0.0 if _calm else 1.0)
	if material.shader != Matter:
		material.set_shader_parameter(&"autumn", _autumn)
		material.set_shader_parameter(&"bare", _bare)
		material.set_shader_parameter(&"detail", not _low)

# Leaves between the camera and the hero thin out, so tall trees never hide the player.
func reveal(hero: Vector3, shown: bool) -> void:
	for id: String in _crowns:
		_crowns[id].set_shader_parameter(&"hero", Vector4(hero.x, hero.y, hero.z, 1.0 if shown else 0.0))

# Materials of plants the terrain draws itself, so they follow the same weather and fog of war.
func undergrowth(id: String) -> Array:
	var model := instantiate_model(id)
	var visual := model as MeshInstance3D
	if visual == null:
		visual = model.find_children("*", "MeshInstance3D", true, false)[0]
	var found := [visual.mesh, visual.get_surface_override_material(0)]
	model.free()
	return found

## One mesh of a tree or a rock with its materials inside, for land that is drawn many at a time.
func scenery_mesh(id: String) -> Mesh:
	var model := instantiate_model(id)
	var visual := model as MeshInstance3D
	if visual == null:
		visual = model.find_children("*", "MeshInstance3D", true, false)[0]
	var mesh: Mesh = visual.mesh.duplicate()
	for surface in mesh.get_surface_count():
		mesh.surface_set_material(surface, visual.get_active_material(surface))
	model.free()
	return mesh

func _apply_nature(model: Node3D, id: String) -> void:
	for part in model.find_children("*", "MeshInstance3D", true, false) + [model]:
		var visual := part as MeshInstance3D
		if visual == null or visual.mesh == null:
			continue
		for surface in visual.mesh.get_surface_count():
			var source := visual.mesh.surface_get_material(surface) as StandardMaterial3D
			if source == null or source.albedo_texture == null:
				continue
			# Leaves share one atlas but every kind of plant has its own colors.
			var key: Variant = source
			if not _nature_materials.has(key):
				var material: ShaderMaterial
				if source.resource_name == "foliage":
					material = _foliage(id)
				elif source.resource_name == "base" or id == "ore_deposit":
					material = _matter(id)
					if source.normal_texture != null:
						material.set_shader_parameter(&"bump_tex", source.normal_texture)
						material.set_shader_parameter(&"bump", 1.0)
				else:
					continue
				material.set_shader_parameter(&"grain_tex" if material.shader != Foliage else &"leaf_tex", source.albedo_texture)
				_update_nature(material)
				for name: StringName in _fog:
					material.set_shader_parameter(name, _fog[name])
				_nature_materials[key] = material
			visual.set_surface_override_material(surface, _nature_materials[key])

static func _family(id: String) -> String:
	var kind := id.get_slice("_", 0)
	return kind if VARIANTS.has(kind) else id

func _foliage(id: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	var family := _family(id)
	if not LEAF_PAINT.has(family):
		material.shader = Canopy
		return material
	var paint: Array = LEAF_PAINT[family]
	material.shader = Foliage
	material.set_shader_parameter(&"fields", FIELDS)
	material.set_shader_parameter(&"deep", paint[0])
	material.set_shader_parameter(&"bright", paint[1])
	material.set_shader_parameter(&"warm", paint[2])
	var fall: Array = FALL_PAINT.get(family, paint)
	material.set_shader_parameter(&"fall_deep", fall[0])
	material.set_shader_parameter(&"fall_bright", fall[1])
	material.set_shader_parameter(&"fall_warm", fall[2])
	material.set_shader_parameter(&"sheds", family in LEAFLESS)
	if id == "cattails":
		material.set_shader_parameter(&"petal", CATTAIL_HEAD)
		material.set_shader_parameter(&"snow_hold", 0.35)
	if id in UNDERGROWTH:
		material.set_shader_parameter(&"ground_plant", true)
	else:
		_crowns[id] = material
	return material

func _matter(id: String) -> ShaderMaterial:
	var look: Array = MATTER.get("dry" if id.ends_with(DRY) else _family(id), [Color.WHITE, 0.0, 0.2, 0.0])
	var paint: Color = look[0]
	var material := ShaderMaterial.new()
	material.shader = Matter
	material.set_shader_parameter(&"fields", FIELDS)
	material.set_shader_parameter(&"paint", Vector3(paint.r, paint.g, paint.b))
	material.set_shader_parameter(&"fade", look[1])
	material.set_shader_parameter(&"moss", look[2])
	material.set_shader_parameter(&"gloss", look[3])
	material.set_shader_parameter(&"ore", 1.0 if id == "ore_deposit" else 0.0)
	material.set_shader_parameter(&"trunk", LEAF_PAINT.has(_family(id)) and id not in UNDERGROWTH)
	if id in SNOW_FREE:
		material.set_shader_parameter(&"snow_cover", 0.32)
	return material

## Whether the wind finds leaves on this tree and not needles.
static func sheds_leaves(id: String) -> bool:
	return _family(id) in LEAFLESS and not id.ends_with(DRY)

# Every tree keeps its own size. Picking and movement still use the cell.
static func tree_growth(cell: Vector2i) -> float:
	return FallingTrunk.growth(cell)

func _ash_scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path) as PackedScene if ResourceLoader.exists(path, "PackedScene") else null
	return _scenes[path]

func instantiate_model(id: String, animated := false) -> Node3D:
	if id in ["log_trap", "log_trap_spent"]:
		return RaidEquipment.log_rig(id == "log_trap")
	if id in ANIMAL_SCALE:
		return animal_model(id)
	var nature := id in NATURE_PROPS or id in UNDERGROWTH or VARIANTS.has(_family(id)) or RESOURCES.find_key(id) != null
	var art_path := ASH_BUILDING_PATH % id
	if id.begins_with("loot_"):
		art_path = ASH_LOOT_PATH % id.trim_prefix("loot_")
	elif nature:
		art_path = (TREE_PATH if _family(id) in TREES else ASH_NATURE_PATH) % id
	elif id in SIEGE:
		art_path = ASH_SIEGE_PATH % id
	elif id in PLACES:
		art_path = ASH_PLACES_PATH % id
	elif LYING.has(id):
		return _lying(_ash_scene(LYING[id]))
	var ash_scene := _ash_scene(art_path)
	if ash_scene != null:
		var model := ash_scene.instantiate() as Node3D
		if nature:
			_apply_nature(model, id)
		return model
	if id in TEMPORARY_MODELS:
		return _temporary_model(id)
	var key := str(int(animated)) + ":" + id
	if not _scenes.has(key):
		var fallback := "campfire" if id == "bonfire" else (PEOPLE_RIG if animated and id in PEOPLE else id)
		var path := Motion.model_path(fallback, animated)
		if not ResourceLoader.exists(path, "PackedScene"):
			# The fire and river from the pack were supplied only as animated GLBs.
			path = Motion.model_path(fallback, true)
		_scenes[key] = load(path) as PackedScene if ResourceLoader.exists(path, "PackedScene") else null
	var scene: PackedScene = _scenes[key]
	if scene != null:
		return scene.instantiate() as Node3D
	return _temporary_model("parcel")

## The model of a tool stands on its handle. On the ground it lies flat.
func _lying(scene: PackedScene) -> Node3D:
	var holder := Node3D.new()
	var tool := scene.instantiate() as Node3D
	tool.rotation.x = PI * 0.5
	holder.add_child(tool)
	return holder

func resource_model(source: String, terrain: String, cell: Vector2i) -> String:
	var model := str(RESOURCES.get(source, ""))
	if source == "wood":
		model = FallingTrunk.kind_at(terrain, cell)
	var shapes: Array = VARIANTS.get(model, [model])
	if shapes.back().ends_with(DRY):
		if posmod(hash([cell, "dry"]), LIVING_PER_DRY) == 0:
			return shapes.back()
		shapes = shapes.slice(0, -1)
	return shapes[posmod(hash([cell, "shape"]), shapes.size())]

func building_model(kind: String, built: bool) -> String:
	return str(BUILDINGS.get(kind, "hut")) if built else "site"

func resident_model(role: String) -> String:
	return str(RESIDENTS.get(role, "worker"))

func item_model(item: String) -> String:
	if item in Items.STORABLE and _ash_scene(ASH_LOOT_PATH % item) != null:
		return "loot_" + item
	if LYING.has(item):
		return item
	item = Items.base_item(item)
	return str(ITEM_SUBSTITUTES.get(item, item if Catalogue.MODELS.has(item) else "parcel"))

func animal_model(kind: String) -> Node3D:
	if LONG_LEGGED.has(kind):
		return _long_legged_model(kind)
	if kind not in ["pig", "chicken"]:
		return null
	var pig := kind == "pig"
	var leg_centers := PIG_LEGS if pig else CHICKEN_LEGS
	var leg_length := 0.36 if pig else 0.22
	if not _animal_meshes.has(kind):
		var meshes: Array[ArrayMesh] = []
		meshes.append(Animals.pig_body() if pig else Animals.chicken_body())
		meshes.append(Animals.pig_head() if pig else Animals.chicken_head())
		for center in leg_centers:
			meshes.append(Animals.pig_leg(center) if pig else Animals.chicken_leg(center))
		_animal_meshes[kind] = meshes
		_animal_clips[kind] = _animal_library(leg_centers, leg_length, pig)
	var meshes: Array[ArrayMesh] = _animal_meshes[kind]
	var model := Node3D.new()
	var body := _animal_part(model, "Body", meshes[0])
	var head := Vector3(0.0, 0.49, 0.29) if pig else Vector3(0.0, 0.42, 0.12)
	_animal_part(body, "Head", meshes[1], head)
	for index in leg_centers.size():
		var pivot := leg_centers[index] + Vector3.UP * leg_length * 0.5
		_animal_part(model, "Leg%d" % index, meshes[index + 2], pivot)
	var animation := AnimationPlayer.new()
	animation.root_node = NodePath("..")
	model.add_child(animation)
	animation.add_animation_library(&"", _animal_clips[kind])
	return model

func _long_legged_model(kind: String) -> Node3D:
	var rig: Dictionary = LONG_LEGGED[kind]
	var model := Node3D.new()
	var body := _animal_part(model, "Body", Animals.part(kind, "Body"))
	_animal_part(body, "Head", Animals.part(kind, "Head"), rig.neck)
	for index in 4:
		var hip: Vector3 = rig.hips[index]
		var knee: Vector3 = rig.knees[index]
		var leg := _animal_part(model, "Leg%d" % index, Animals.part(kind, "Leg%d" % index), hip)
		var shin := _animal_part(leg, "Shin", Animals.part(kind, "Shin%d" % index), knee)
		shin.position = knee - hip
	if not _animal_clips.has(kind):
		var library := AnimationLibrary.new()
		library.add_animation(&"Walk", _gait_clip(rig, rig.walk, WALK_STEPS, 0.012, 0.0))
		library.add_animation(&"Run", _gait_clip(rig, rig.run, GALLOP_STEPS, 0.060, 0.085))
		library.add_animation(&"Idle", _grazing_clip(rig) if kind == "deer" else _watching_clip(rig))
		if kind == "wolf":
			library.add_animation(&"Attack", _bite_clip(rig))
		elif kind == "bear":
			_add_bear_clips(library, rig)
		_animal_clips[kind] = library
	var animation := AnimationPlayer.new()
	animation.root_node = NodePath("..")
	model.add_child(animation)
	animation.add_animation_library(&"", _animal_clips[kind])
	return model

## Tracks for every joint, so that no clip leaves a leg where another clip has put it.
func _long_legged_tracks(animation: Animation) -> Dictionary:
	var tracks := {
		"place": _transform_track(animation, Animation.TYPE_POSITION_3D, ^"Body"),
		"pitch": _transform_track(animation, Animation.TYPE_ROTATION_3D, ^"Body"),
		"head": _transform_track(animation, Animation.TYPE_ROTATION_3D, ^"Body/Head"),
		"hips": [], "legs": [], "shins": [],
	}
	for index in 4:
		tracks.hips.append(_transform_track(animation, Animation.TYPE_POSITION_3D, NodePath("Leg%d" % index)))
		tracks.legs.append(_transform_track(animation, Animation.TYPE_ROTATION_3D, NodePath("Leg%d" % index)))
		tracks.shins.append(_transform_track(animation, Animation.TYPE_ROTATION_3D, NodePath("Leg%d/Shin" % index)))
	return tracks

func _gait_clip(rig: Dictionary, gait: Dictionary, steps: Array, bob: float, pitch: float) -> Animation:
	var animation := Animation.new()
	animation.length = gait.length
	animation.loop_mode = Animation.LOOP_LINEAR
	var tracks := _long_legged_tracks(animation)
	for key in range(25):
		var phase := float(key) * TAU / 24.0
		var time := float(key) * animation.length / 24.0
		# A gallop leaps once in a cycle, a walk sways with every pair of steps.
		var leap := (1.0 - cos(phase - 0.6)) * 0.5 if pitch > 0.0 else (1.0 - cos(phase * 2.0)) * 0.5
		var lean := sin(phase - 0.6) * pitch
		animation.position_track_insert_key(tracks.place, time, Vector3.UP * bob * leap)
		animation.rotation_track_insert_key(tracks.pitch, time, Quaternion(Vector3.RIGHT, lean))
		animation.rotation_track_insert_key(tracks.head, time, Quaternion(Vector3.RIGHT, -lean * 1.3 + sin(phase * 2.0) * 0.035))
		for index in 4:
			var turn: float = phase + float(steps[index]) * TAU
			var hip: Vector3 = rig.hips[index]
			var angle: float = cos(turn) * float(gait.swing)
			# The leg folds while it swings forward and stretches before it lands.
			var bend: float = pow(maxf(0.0, sin(turn + 0.25)), 1.4) * float(gait.bend)
			var sink := hip.y * (1.0 - cos(angle)) * 0.8
			var place := Basis(Vector3.RIGHT, lean) * hip + Vector3.UP * (bob * leap - sink)
			animation.position_track_insert_key(tracks.hips[index], time, place)
			animation.rotation_track_insert_key(tracks.legs[index], time, Quaternion(Vector3.RIGHT, angle - bend * 0.25))
			animation.rotation_track_insert_key(tracks.shins[index], time, Quaternion(Vector3.RIGHT, bend))
	return animation

## A clip that keeps the legs on the ground. Each pose is [time, forward, body pitch, head pitch, head turn].
func _standing_clip(rig: Dictionary, poses: Array, loop: bool) -> Animation:
	var animation := Animation.new()
	animation.length = poses.back()[0]
	animation.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var tracks := _long_legged_tracks(animation)
	for pose: Array in _eased(poses) if loop else poses:
		var time := float(pose[0])
		var forward := float(pose[1])
		animation.position_track_insert_key(tracks.place, time, Vector3(0.0, 0.0, forward))
		animation.rotation_track_insert_key(tracks.pitch, time, Quaternion(Vector3.RIGHT, pose[2]))
		animation.rotation_track_insert_key(tracks.head, time, Quaternion(Vector3.UP, pose[4]) * Quaternion(Vector3.RIGHT, pose[3]))
		for index in 4:
			var hip: Vector3 = rig.hips[index]
			# Feet stay where they are while the body leans over them.
			var lean := atan2(forward, hip.y)
			animation.position_track_insert_key(tracks.hips[index], time, Basis(Vector3.RIGHT, pose[2]) * hip + Vector3(0.0, 0.0, forward))
			animation.rotation_track_insert_key(tracks.legs[index], time, Quaternion(Vector3.RIGHT, lean))
			animation.rotation_track_insert_key(tracks.shins[index], time, Quaternion.IDENTITY)
	return animation

## Extra poses that start and stop every movement gently.
## The cubic interpolation of the engine cannot do this: it turns an animal over between two nearly equal rotations.
func _eased(poses: Array) -> Array:
	var result := [poses[0]]
	for index in range(1, poses.size()):
		var steps := ceili((float(poses[index][0]) - float(poses[index - 1][0])) / 0.1)
		for step in range(1, steps + 1):
			var share := float(step) / steps
			var pose := []
			for value in poses[index].size():
				pose.append(lerpf(poses[index - 1][value], poses[index][value], share if value == 0 else smoothstep(0.0, 1.0, share)))
			result.append(pose)
	return result

func _grazing_clip(rig: Dictionary) -> Animation:
	return _standing_clip(rig, [
		[0.0, 0.0, 0.0, 0.0, 0.0], [1.4, 0.0, 0.0, -0.04, 0.35], [2.6, 0.0, 0.0, 0.0, 0.30], [3.9, 0.0, 0.16, 1.54, 0.0],
		[4.5, 0.0, 0.16, 1.64, 0.08], [5.1, 0.0, 0.16, 1.54, 0.10], [5.7, 0.0, 0.16, 1.64, 0.02], [6.4, 0.0, 0.16, 1.54, -0.08],
		[7.0, 0.0, 0.16, 1.64, -0.10], [8.2, 0.0, 0.0, 0.0, -0.25], [9.6, 0.0, 0.0, -0.03, -0.20], [10.6, 0.0, 0.0, 0.0, 0.0]], true)

func _watching_clip(rig: Dictionary) -> Animation:
	return _standing_clip(rig, [
		[0.0, 0.0, 0.0, 0.0, 0.0], [1.0, 0.0, 0.008, 0.05, 0.28], [2.2, 0.0, 0.0, 0.02, 0.25], [3.2, 0.0, 0.012, 0.26, 0.0],
		[4.2, 0.0, 0.012, 0.30, -0.15], [5.2, 0.0, 0.0, 0.0, -0.30], [6.2, 0.0, 0.008, 0.03, 0.0]], true)

func _bite_clip(rig: Dictionary) -> Animation:
	return _standing_clip(rig, [
		[0.0, 0.0, 0.0, 0.0, 0.0], [0.10, -0.07, 0.05, -0.22, 0.0], [0.22, 0.24, -0.08, -0.10, 0.0], [0.28, 0.26, -0.04, 0.28, 0.10],
		[0.36, 0.20, 0.0, 0.18, -0.16], [0.52, 0.0, 0.0, 0.0, 0.0]], false)

func _add_bear_clips(library: AnimationLibrary, rig: Dictionary) -> void:
	# time, height, pitch, head pitch, head turn, right paw, left paw, forelegs' bend, hind legs, their bend
	var standing := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var lying := [-0.33, 0.03, 0.30, 0.45, -1.35, -1.30, 0.10, -1.45, 1.75]
	var inhaled := [-0.315, 0.02, 0.28, 0.45, -1.35, -1.30, 0.10, -1.45, 1.75]
	library.add_animation(&"Sleep", _posed_clip(rig, [[0.0] + lying, [1.7] + inhaled, [3.6] + lying], true))
	library.add_animation(&"Howl", _posed_clip(rig, [
		[0.0] + standing, [0.20, -0.04, 0.06, 0.25, 0.0, 0.10, 0.10, 0.10, 0.0, 0.0],
		[0.45, 0.02, -0.16, -0.40, 0.0, -0.12, -0.12, 0.0, 0.0, 0.0], [0.62, 0.02, -0.18, -0.46, 0.18, -0.12, -0.12, 0.0, 0.0, 0.0],
		[0.80, 0.02, -0.18, -0.42, -0.18, -0.12, -0.12, 0.0, 0.0, 0.0], [1.0, 0.01, -0.10, -0.25, 0.05, -0.05, -0.05, 0.0, 0.0, 0.0],
		[1.2] + standing], false))
	# The view plays blows about twice as fast.
	library.add_animation(&"Attack", _posed_clip(rig, [
		[0.0] + standing, [0.34, 0.02, -0.34, 0.10, -0.25, -1.30, 0.25, 0.65, 0.05, 0.10], [0.52, 0.02, -0.40, 0.14, -0.30, -1.95, 0.25, 0.55, 0.05, 0.10],
		[0.72, 0.0, -0.12, 0.10, 0.30, -0.70, 0.05, 0.05, 0.0, 0.0], [0.92, 0.0, 0.0, 0.10, 0.20, 0.35, 0.0, 0.20, 0.0, 0.0], [1.35] + standing], false))
	library.add_animation(&"Slam", _posed_clip(rig, [
		[0.0] + standing, [0.16, -0.06, 0.05, 0.10, 0.0, 0.15, 0.15, 0.30, 0.0, 0.15], [0.55, 0.04, -1.05, 0.45, 0.0, -0.95, -0.95, 0.75, 0.10, 0.10],
		[0.80, 0.06, -1.15, 0.30, 0.10, -1.45, -1.45, 0.65, 0.10, 0.10], [0.98, 0.04, -0.85, 0.40, 0.0, -1.55, -1.55, 0.20, 0.05, 0.05],
		[1.10, -0.06, 0.10, 0.10, 0.0, -0.20, -0.20, 0.10, 0.0, 0.15], [1.30, -0.05, 0.07, 0.20, 0.0, -0.10, -0.10, 0.10, 0.0, 0.12], [1.65] + standing], false))

## A clip that turns the body around its hind legs, so that a bear can lie down and rear up.
## Each pose is [time, height, pitch, head pitch, head turn, right paw, left paw, bend of the forelegs, turn of the hind legs, their bend].
func _posed_clip(rig: Dictionary, poses: Array, loop: bool) -> Animation:
	var animation := Animation.new()
	animation.length = poses.back()[0]
	animation.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var tracks := _long_legged_tracks(animation)
	var pivot := Vector3(0.0, rig.hips[2].y, rig.hips[2].z)
	for pose: Array in _eased(poses):
		var time := float(pose[0])
		var turn := Basis(Vector3.RIGHT, pose[2])
		var place := pivot - turn * pivot + Vector3.UP * float(pose[1])
		animation.position_track_insert_key(tracks.place, time, place)
		animation.rotation_track_insert_key(tracks.pitch, time, turn.get_rotation_quaternion())
		animation.rotation_track_insert_key(tracks.head, time, Quaternion(Vector3.UP, pose[4]) * Quaternion(Vector3.RIGHT, pose[3]))
		for index in 4:
			var hind := index > 1
			animation.position_track_insert_key(tracks.hips[index], time, place + turn * rig.hips[index])
			animation.rotation_track_insert_key(tracks.legs[index], time, Quaternion(Vector3.RIGHT, pose[8] if hind else pose[5 + index]))
			animation.rotation_track_insert_key(tracks.shins[index], time, Quaternion(Vector3.RIGHT, pose[9] if hind else pose[7]))
	return animation

func _animal_part(parent: Node3D, part_name: String, mesh: ArrayMesh, pivot := Vector3.ZERO) -> Node3D:
	var joint := Node3D.new()
	joint.name = part_name
	joint.position = pivot
	parent.add_child(joint)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.position = -pivot
	joint.add_child(visual)
	return joint

func _animal_library(leg_centers: Array[Vector3], leg_length: float, pig: bool) -> AnimationLibrary:
	var library := AnimationLibrary.new()
	for clip: StringName in [&"Idle", &"Walk", &"Run"]:
		var idle := clip == &"Idle"
		var running := clip == &"Run"
		var animation := Animation.new()
		animation.length = 2.8 if idle else (0.42 if running else 0.78)
		animation.loop_mode = Animation.LOOP_LINEAR
		var body := _transform_track(animation, Animation.TYPE_POSITION_3D, ^"Body")
		var head := _transform_track(animation, Animation.TYPE_ROTATION_3D, ^"Body/Head")
		var rotations: Array[int] = []
		var positions: Array[int] = []
		for index in leg_centers.size():
			var path := NodePath("Leg%d" % index)
			rotations.append(_transform_track(animation, Animation.TYPE_ROTATION_3D, path))
			positions.append(_transform_track(animation, Animation.TYPE_POSITION_3D, path))
		for key in range(17):
			var phase := float(key) * TAU / 16.0
			var time := float(key) * animation.length / 16.0
			var bob := sin(phase) * 0.009 if idle else (1.0 - cos(2.0 * phase)) * (0.032 if running else 0.012)
			var nod := sin(phase) * 0.08 if pig else (maxf(0.0, sin(phase - 1.2)) ** 5.0 * 0.9 if idle else sin(phase * 2.0) * 0.16)
			animation.position_track_insert_key(body, time, Vector3.UP * bob)
			animation.rotation_track_insert_key(head, time, Quaternion(Vector3.RIGHT, nod))
			for index in leg_centers.size():
				var offset := PI if index in [1, 2] else 0.0
				var amplitude := 0.0 if idle else (0.82 if running else 0.52)
				var angle := cos(phase + offset) * amplitude
				var lift := maxf(0.0, sin(phase + offset)) * (0.135 if running else 0.074) if not idle else 0.0
				var height := leg_length * cos(angle) - leg_length * 0.5 + lift
				animation.rotation_track_insert_key(rotations[index], time, Quaternion(Vector3.RIGHT, angle))
				animation.position_track_insert_key(positions[index], time, leg_centers[index] + Vector3.UP * height)
		library.add_animation(clip, animation)
	return library

func _transform_track(animation: Animation, kind: Animation.TrackType, path: NodePath) -> int:
	var track := animation.add_track(kind)
	animation.track_set_path(track, path)
	return track

## A rooted model keeps what lies below its origin under the ground. Everything else stands on its lowest point.
## With `largest` above 1 a small model also grows to fill the footprint, up to that many times.
func fit_model(model: Node3D, footprint: Vector2, target_height := 0.0, rooted := false, largest := 1.0) -> void:
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		meshes.push_front(model)
	var bounds := AABB()
	var found := false
	for visual: MeshInstance3D in meshes:
		if visual.mesh == null:
			continue
		var relative := Transform3D.IDENTITY
		var part: Node3D = visual
		while part != model:
			relative = part.transform * relative
			part = part.get_parent() as Node3D
		var part_bounds := relative * visual.mesh.get_aabb()
		bounds = bounds.merge(part_bounds) if found else part_bounds
		found = true
	if not found:
		return
	var factor := minf(largest, minf(footprint.x / maxf(0.01, bounds.size.x), footprint.y / maxf(0.01, bounds.size.z)))
	var vertical := target_height / maxf(0.01, bounds.size.y) if target_height > 0.0 else factor
	var center := bounds.get_center()
	model.scale = Vector3(factor, vertical, factor)
	model.position = -Vector3(center.x, 0.0 if rooted else bounds.position.y, center.z) * model.scale

func _temporary_model(id: String) -> MeshInstance3D:
	if not _meshes.has(id):
		_meshes[id] = _build_mesh(_parts(id))
	var model := MeshInstance3D.new()
	model.mesh = _meshes[id]
	return model

# Each part specifies a primitive, its center, size, and paint color.
func _parts(id: String) -> Array:
	match id:
		"torch":
			return [
				[true, Vector3(0, 0.10, 0), Vector3(0.55, 0.22, 0.53), "727776"],
				[false, Vector3(0, 0.68, 0), Vector3(0.13, 1.20, 0.13), "6c4a30"],
				[true, Vector3(0, 1.33, 0), Vector3(0.35, 0.66, 0.35), "dc7535"],
				[true, Vector3(0, 1.30, 0.09), Vector3(0.19, 0.43, 0.20), "fdba65"],
			]
		"warning_sign":
			return [
				[false, Vector3(0, 0.52, 0), Vector3(0.13, 1.04, 0.12), "765239"],
				[false, Vector3(0, 1.12, 0), Vector3(0.72, 0.44, 0.10), "a57a4f"],
				[false, Vector3(0, 1.19, 0.06), Vector3(0.07, 0.20, 0.02), "722b29"],
				[false, Vector3(0, 1.02, 0.06), Vector3(0.07, 0.07, 0.02), "722b29"],
			]
		"captive_cage":
			var boards: Array = [
				[false, Vector3(0, 0.07, 0), Vector3(1.60, 0.14, 1.55), "715036"],
				[false, Vector3(0, 2.06, 0), Vector3(1.68, 0.13, 1.64), "815c38"],
			]
			for offset in [-0.73, -0.38, 0.0, 0.38, 0.73]:
				for side in [-0.72, 0.72]:
					boards.append([false, Vector3(offset, 1.03, side), Vector3(0.08, 2.02, 0.09), "805848"])
			for offset in [-0.36, 0.0, 0.36]:
				for side in [-0.73, 0.73]:
					boards.append([false, Vector3(side, 1.03, offset), Vector3(0.09, 2.02, 0.09), "805848"])
			return boards
		"grass_tuft":
			return [
				[true, Vector3(-0.17, 0.17, -0.06), Vector3(0.12, 0.38, 0.13), "7b873c"],
				[true, Vector3(0.0, 0.24, 0.03), Vector3(0.11, 0.50, 0.14), "a1a156"],
				[true, Vector3(0.16, 0.16, -0.04), Vector3(0.12, 0.34, 0.13), "616e3d"],
			]
		"cotton_bush":
			return [
				[true, Vector3(0, 0.20, 0), Vector3(0.75, 0.46, 0.65), "597544"],
				[true, Vector3(-0.23, 0.42, 0.07), Vector3(0.27, 0.25, 0.27), "f0e4c8"],
				[true, Vector3(0.21, 0.39, 0.12), Vector3(0.26, 0.24, 0.28), "f4ecd6"],
				[true, Vector3(0.02, 0.53, -0.12), Vector3(0.25, 0.23, 0.27), "dad6bf"],
			]
		"ore_deposit":
			return [
				[true, Vector3(-0.14, 0.33, 0), Vector3(1.52, 0.85, 1.34), "69716c"],
				[true, Vector3(0.43, 0.31, 0.14), Vector3(0.97, 0.66, 0.91), "7c8176"],
				[true, Vector3(-0.33, 0.51, 0.47), Vector3(0.55, 0.30, 0.34), "ac724c"],
				[true, Vector3(0.13, 0.30, 0.60), Vector3(0.43, 0.33, 0.30), "a46a45"],
				[true, Vector3(0.48, 0.58, 0.20), Vector3(0.45, 0.18, 0.34), "cc9968"],
			]
		"fat":
			return [[true, Vector3(0, 0.12, 0), Vector3(0.42, 0.29, 0.32), "e1c68b"]]
		"eggs":
			return [
				[true, Vector3(-0.14, 0.12, 0.02), Vector3(0.24, 0.29, 0.21), "e5cf9f"],
				[true, Vector3(0.14, 0.12, -0.02), Vector3(0.24, 0.29, 0.21), "f0e0ba"],
			]
		"feather":
			return [
				[true, Vector3(0, 0.04, 0), Vector3(0.17, 0.08, 0.49), "e4dcc3"],
				[false, Vector3(0, 0.08, 0.06), Vector3(0.024, 0.018, 0.61), "a88c69"],
			]
		"metal_fasteners":
			return [
				[false, Vector3(-0.09, 0.07, 0.05), Vector3(0.09, 0.09, 0.33), "757f80"],
				[false, Vector3(0.08, 0.04, -0.04), Vector3(0.10, 0.07, 0.32), "9aa7a3"],
			]
		_:
			return [
				[false, Vector3(0, 0.20, 0), Vector3(0.58, 0.39, 0.49), "876749"],
				[false, Vector3(0, 0.40, 0), Vector3(0.12, 0.03, 0.49), "bf9b62"],
			]

func _build_mesh(parts: Array) -> ArrayMesh:
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for part: Array in parts:
		var primitive: PrimitiveMesh = _orb if part[0] else _cube
		var source := primitive.surface_get_arrays(0)
		var extent: Vector3 = part[2]
		var center: Vector3 = part[1]
		var tint := Color(part[3]).srgb_to_linear()
		var offset := positions.size()
		for vertex: Vector3 in source[Mesh.ARRAY_VERTEX]:
			positions.append(center + vertex * extent)
			colors.append(tint)
		for normal: Vector3 in source[Mesh.ARRAY_NORMAL]:
			normals.append((normal / extent).normalized())
		for index: int in source[Mesh.ARRAY_INDEX]:
			indices.append(index + offset)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _paint)
	return mesh
