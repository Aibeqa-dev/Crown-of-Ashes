extends Node3D

const GraphicsDetail = preload("res://scripts/graphics_detail.gd")
const Terrain = preload("res://scripts/world_terrain_3d.gd")
const Models = preload("res://scripts/world_models_3d.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const Motion = preload("res://scripts/asset_motion_3d.gd")
const SwimMotion = preload("res://scripts/swim_motion_3d.gd")
const WallLadder = preload("res://scripts/fort_ladder_path.gd")
const LadderMotion = preload("res://scripts/fort_ladder_motion_3d.gd")
const SnowMotion = preload("res://scripts/snow_motion_3d.gd")
const TrenchWorks = preload("res://scripts/trench_works_3d.gd")
const RiverWorks = preload("res://scripts/river_works.gd")
const RiverWorks3D = preload("res://scripts/river_works_3d.gd")
const FellingArrow = preload("res://scripts/felling_arrow_3d.gd")
const Drifts = preload("res://scripts/snow_drifts.gd")
const World = preload("res://scripts/world_system.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Inventory = preload("res://scripts/inventory_ui.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Character = preload("res://art/character_sprites.gd")
const Gatehouse = preload("res://scripts/gatehouse_3d.gd")
const Rampart = preload("res://scripts/rampart_mesh_3d.gd")
const FenceLine = preload("res://scripts/fence_line.gd")
const FENCE_SCENE = preload("res://FenceSegment.tscn")
const GATE_SCENE = preload("res://GateSegment.tscn")
const GateNavigation = preload("res://scripts/gate_navigation_3d.gd")
const BuildingFade = preload("res://scripts/building_fade_3d.gd")
const Fog = preload("res://scripts/fog_of_war_manager.gd")
const TreeRemains = preload("res://scripts/tree_remains_3d.gd")
const FallingTrunk = preload("res://scripts/falling_trunk.gd")
const Wind = preload("res://scripts/wind.gd")
const Clans = preload("res://scripts/clans.gd")
const Bosses = preload("res://scripts/raid_bosses.gd")
const BossMarks = preload("res://scripts/boss_marks_3d.gd")
const Engines = preload("res://scripts/siege_engines.gd")
const CampChest = preload("res://scripts/camp_chest_3d.gd")
const FurHeap = preload("res://scripts/fur_heap_3d.gd")
const SiegeEngine = preload("res://scripts/siege_engine_3d.gd")
const SiegeStones = preload("res://scripts/siege_stones_3d.gd")
const Warriors = preload("res://scripts/raid_warriors.gd")
const RaidMissiles = preload("res://scripts/raid_missiles_3d.gd")
const RaidEquipment = preload("res://scripts/raid_equipment_3d.gd")
const Heroes = preload("res://scripts/heroes.gd")
const Sim = preload("res://scripts/simulation.gd")
const Weather = preload("res://scripts/world_weather.gd")
const Impact = preload("res://scripts/impact_fx.gd")
const WorldMotion = preload("res://scripts/world_motion_3d.gd")
const Trail = preload("res://scripts/actor_trail_3d.gd")
const ForwardLook = preload("res://scripts/forward_look_3d.gd")
const Sites = preload("res://scripts/expedition_sites.gd")
const Places = preload("res://scripts/rare_places.gd")
const Village = preload("res://scripts/lost_village.gd")
const Elshibek = preload("res://scripts/elshibek.gd")
const ShrineView = preload("res://scripts/shrine_view_3d.gd")
const Ballista = preload("res://scripts/ballista_3d.gd")
const VillageGround = preload("res://scripts/village_ground.gd")
const Hearths = preload("res://scripts/hearths_3d.gd")
const YardThings = preload("res://scripts/yard_things_3d.gd")
const Wildfire = preload("res://scripts/wildfire_3d.gd")
const TrapFires = preload("res://scripts/trap_fires_3d.gd")
const BuildingDamage = preload("res://scripts/building_damage_3d.gd")
const HeroLines = preload("res://scripts/hero_lines.gd")
const FiresideTalk = preload("res://scripts/fireside_talk.gd")
const Routine = preload("res://scripts/resident_routine.gd")
const Drawbridge = preload("res://scripts/drawbridge.gd")
const Bridge3D = preload("res://scripts/drawbridge_3d.gd")
const Lightning = preload("res://scripts/lightning_3d.gd")
const WorldSounds = preload("res://scripts/world_sounds_3d.gd")
const FlyingLeaves = preload("res://scripts/flying_leaves_3d.gd")
const CAMERA_OFFSET := Vector3(13.4, 15.6, 18.2)
const START_ZOOM := 19.2
# How fast the picture follows the wheel, and how slowly it backs away from a hero who has just stood up.
const ZOOM_PACE := 11.0
const GLIDE_PACE := 1.9
# A soft light on the hero of the prologue, who may lie in the shade or wake up at night.
const GLOW_RANGE := 3.4
const GLOW_ENERGY := 1.5
const PICKUP_REACH := 2.25
# Things lie low, so a pointer on what stands behind them does not catch them.
const DROP_EXTENT := Vector3(0.6, 0.22, 0.6)
const HEALTH_BAR_WIDTH := 56
const BUILDING_FADE_RANGE := 8.0
const BUILDING_FADE_RAY_LENGTH := 12.0
const ACTORS := ["players", "npcs", "bandits", "animals"]
## Raiders and residents may come into view many at a time. Only so many of them appear with the snapshot itself.
const CROWD := ["npcs", "bandits"]
const ARRIVALS_AT_ONCE := 1
# Raiders far from the middle of a big battle take a snapshot over this many frames, and their clips move less often.
const LATE_FRAMES := 4
const CLIP_FRAMES := 2
const HIDDEN_FRAMES := 4
# How far beyond the picture a raider still counts as seen, so that shadows and heads do not freeze at the edge.
const SEEN_MARGIN := 2.5
# Fighters that are drawn once while the world opens.
const REHEARSAL_DEPTH := 300.0
const REHEARSAL_FRAMES := 4
const PICTURE_MSAA := {"high": Viewport.MSAA_4X, "medium": Viewport.MSAA_2X}
# Model simplification error allowed on screen, in pixels.
const PICTURE_LOD := {"high": 1.0, "medium": 2.0, "low": 2.0}
const MENU_LOD := 1.0
const DAY_EXPOSURE := 1.16
const NIGHT_EXPOSURE := 1.45
## How far an old building leans, in radians, and how dark it is.
const LEAN := 0.13
const MOSS := 0.5
const Newcomers = preload("res://scripts/newcomers.gd")
const GROUPS := ["players", "npcs", "bandits", "animals", "buildings", "drops", "settlements", "camps", "chests", "captives", "sites", "places", "strangers"]
const PLACE_MODELS := {"smithy": "old_smithy", "mine": "lost_mine", "shrine": "shrine", "den": "bear_den"}
const PLACE_WIDTH := 3.0
const PLACE_NAME_HEIGHT := 2.5
## With this width the pack is a little over a third of the height of a hero.
const BACKPACK_WIDTH := 0.28
const STRATEGY_GROUPS := ["npcs", "buildings"]
# Work repeats these clips, a blow or a shot plays them once.
const WORK_CLIPS := [&"Chop", &"Mine", &"Shoot"]
const SWING_CLIPS := {"axe": &"Chop", "pickaxe": &"Mine", "iron_pickaxe": &"Mine", "bow": &"Shoot"}
# When the string and the torch leave the hand in the clips Shoot and Attack.
const BOW_LOOSED := 0.55
const TORCH_LOOSED := 0.30
## Light of a standing torch against the one of a campfire.
const TORCH_LIGHT := 0.6
const ACTION_CLIPS := [&"Chop", &"Mine", &"Attack", &"Shoot", &"Hit", &"Howl", &"Charge", &"Slam", &"Cast"]
const TALL_SOURCES := ["wood", "stone", "iron_ore"]
# A standing founder is the reference: a door is a little higher than a person and a floor holds one easily.
const FENCE_HEIGHT := 2.0 * Avatar.HERO_HEIGHT
const WIDE_GATE_HEIGHT := FENCE_HEIGHT
const STRUCTURE_HEIGHT := 4.3 * Avatar.HERO_HEIGHT
const SPRUNG := {"spike_pit": "spike_pit_open", "jaw_trap": "jaw_trap_shut", "log_trap": "log_trap_spent"}
const TRAP_HEIGHT := 0.14
## Heights of buildings of the full size. A building of an older world that had no room to grow is lower.
const BUILDING_HEIGHTS := {
	"shelter": 2.9 * Avatar.HERO_HEIGHT,
	"house": STRUCTURE_HEIGHT,
	"builder_hut": STRUCTURE_HEIGHT,
	"settlement_center": 4.7 * Avatar.HERO_HEIGHT,
	"washhouse": STRUCTURE_HEIGHT,
	"player_house": STRUCTURE_HEIGHT,
	"watchtower": 5.4 * Avatar.HERO_HEIGHT,
	"carpenter": STRUCTURE_HEIGHT,
	"smith": STRUCTURE_HEIGHT,
	"warehouse": STRUCTURE_HEIGHT,
	"kitchen": STRUCTURE_HEIGHT,
	"herbalist": STRUCTURE_HEIGHT,
	"tailor": STRUCTURE_HEIGHT,
	"crematorium": STRUCTURE_HEIGHT,
	"trader": STRUCTURE_HEIGHT,
	"tavern": STRUCTURE_HEIGHT,
	"church": 5.0 * Avatar.HERO_HEIGHT,
	"wood_fence": FENCE_HEIGHT,
	"stone_fence": FENCE_HEIGHT,
}
## A guard on the deck of any watchtower looks over the fence, even when the tower stands on one cell.
const LOWEST_TOWER := 4.3 * Avatar.HERO_HEIGHT
## Other buildings on their old plot become narrow, but no lower than this share of the full height.
const LOWEST_SHARE := 0.65
const LARGEST_MODEL := 2.2
const SITE_MODEL := 3.0
const PLAYER_NAME_HEIGHT := 1.32
const RESIDENT_NAME_HEIGHT := 1.22
const BOSS_NAME := Color("ffb347")
const BOSS_NAME_GAP := 0.42
# The paint of a leader is already in the model, so the skin and hair stay as drawn.
const BOSS_LOOK := {"skin": 1, "hair_color": 1}
const SWIMMERS := ["players", "bandits"]
const SWIM_TILT := 1.28
const SWIM_MIDDLE := 0.44
# The share of a drift that stays under a lying body, and half the length of that body.
const LYING_ON_SNOW := 0.55
const LYING_REACH := 0.36
const LYING_NAME_HEIGHT := 0.78
# How much lower the name of a crouching hero hangs.
const CROUCH_DROP := 0.2
const SWIM_NAME_HEIGHT := 0.65 - World.WATER_SURFACE_Y
const ACTOR_WARP_DISTANCE_SQUARED := 36.0
# Seconds behind the server. Fighters stay closer to their real position.
const RESIDENT_DELAY := 0.42
const FIGHTER_DELAY := 0.20
## Metres a second at which a hero on wall stairs follows land that has just changed its height.
const CLIMB_SETTLE_SPEED := 0.7
const RUN_PACE := 3.4

var _world: RefCounted
var _terrain: Terrain
var _models := Models.new()
var fog := Fog.new()
var weather := Weather.new()
var raid_mist := false
var _base_raid_fog: Array = []
var motion := WorldMotion.new()
var _boss_marks := BossMarks.new()
var _siege_stones := SiegeStones.new()
var _shrines := ShrineView.new()
var _missiles := RaidMissiles.new()
var _raid_ladders := {}
var _tremor := 0.0
# Set only when the game runs on the Forward+ renderer.
var _look: ForwardLook
var _frame: Dictionary = {}
var _own_id := ""
var _show_own_name := false
var _language := "ru"
var _interact_key := "E"
var _quality := "high"
# The parts of the picture that the player may have turned down, see graphics_detail.gd.
var _detail := GraphicsDetail.level("high")
var _world_share := 1.0
var _reduced_motion := false
var _focus := Vector2.ZERO
var _camera_center := Vector2.ZERO
# How far the camera is turned around its center, and the turn that it is easing to.
var _yaw := 0.0
var _turn := 0.0
var _follow_player := false
var _follow_offset := Vector2.ZERO
var _region := Vector2i.MAX
var _radius := 0
var _zoom := START_ZOOM
var _gliding := false
var _glow: OmniLight3D
## Only the world, without the ring, the names and the tips over things.
var quiet := false:
	set(value):
		quiet = value
		_update_hint()
		if quiet and _glow == null:
			_glow = OmniLight3D.new()
			_glow.omni_range = GLOW_RANGE
			_glow.light_color = Color("ffe9cc")
			_glow.light_energy = GLOW_ENERGY
			_glow.light_specular = 0.1
			add_child(_glow)
var _newcomers: Array[Array] = []
# Raiders of the crowd who have not taken over the last snapshot yet.
var _late := {}
var _late_at_once := 0
var _frame_count := 0
var _rehearsal: Node3D
var _rehearsal_frames := 0
var _battle_rehearsed := false
# Keep the alpha shader alive when the rehearsal mesh leaves the tree.
var _fade_materials: Array[Material] = []
var _warming_fades := false
var _warm_fades: Array[BuildingFade] = []
# Somebody has already appeared with the snapshot of this frame.
var _admitted := false
var _entities: Dictionary = {}
var _health_textures: Dictionary = {}
var _sources: Dictionary = {}
var _resources: Dictionary = {}
var _resource_fits: Dictionary[String, Transform3D] = {}
var _resource_footprints: Dictionary = {}
var _resource_fog := -1
var _tracked_deposits: Dictionary = {}
var _occupied: Dictionary = {}
## The drawbridges of all gates, see drawbridge.gd, and the cells of the lowered ones.
var bridges: Dictionary[String, Array] = {}
var _lowered: Dictionary[Vector2i, Dictionary] = {}
var _river_layout: Dictionary
var _river_decks: Dictionary[Vector2i, Dictionary] = {}
## The level land at the ends of the river bridges, by cell.
var _river_banks: Dictionary[Vector2i, String] = {}
var _river_ready := false
var _surface_revision := 0
var _placed_revision := -1
var _selection: MeshInstance3D
var _building_selection: MeshInstance3D
var _selected_building := ""
# What the interaction key would use: the group and the id. The client keeps it up to date.
var _target: Array[String] = ["", ""]
var _target_known := false
var _target_caption := ""
var _target_mark: Node3D
var _target_stamp := []
var _target_ring: MeshInstance3D
var _target_paint: StandardMaterial3D
var _demolition_stamp := []
var _strategy_markers: Dictionary[String, MeshInstance3D] = {}
var _hint: Label3D
var _book: Node3D
var _preview: Node3D
var _preview_cell := Vector2i.MAX
var _preview_type := ""
var _preview_valid := false
var _preview_surface_revision := -1
var _preview_turns := -1
var _preview_connections: Array[Vector2i] = []
var _preview_line: Array[Vector2i] = []
var _sound_serial := 0
var _calendar := 0.0
var _village := VillageGround.new()
var yard_things := YardThings.new()
var trench_works := TrenchWorks.new()
## The bridges, fords and dams of the rivers.
var river := RiverWorks3D.new()
var felling_arrow := FellingArrow.new()
var _hearths := Hearths.new()
var _wildfire := Wildfire.new()
var sounds := WorldSounds.new()
var _trap_fires := TrapFires.new()
var _building_damage := BuildingDamage.new()
var _hero_lines := HeroLines.new()
var _fireside := FiresideTalk.new()
var _moss: StandardMaterial3D
var _leaves := FlyingLeaves.new()
var _leaves_in := 0.0
var _strike_seen := 0

@onready var camera: Camera3D = $Camera3D
@onready var _light: DirectionalLight3D = $Sun
@onready var _fill: DirectionalLight3D = $Fill
@onready var _environment: Environment = $WorldEnvironment.environment
@onready var _effects: Node3D = $TransientEffects
@onready var _gate_navigation: GateNavigation = $GateNavigation

func setup(world: RefCounted, language: String = "ru", show_own_name := false) -> void:
	_world = world
	_sources.clear()
	_region = Vector2i.MAX
	_language = language
	_show_own_name = show_own_name
	_terrain = Terrain.new()
	add_child(_terrain)
	_terrain.setup(world)
	_terrain.renewed.connect(_settle_on_ground)
	_terrain.set_undergrowth(_models)
	_terrain.set_quality(_detail.grass, _detail.water_reflections)
	_hearths.setup(_terrain, ForwardLook.active())
	_hearths.preferences(_quality == "low", _reduced_motion, _entities)
	_wildfire.setup(_hearths)
	_trap_fires.setup(_hearths)
	_wildfire.preferences(_quality == "low", _reduced_motion)
	_trap_fires.preferences(_quality == "low", _reduced_motion)
	_building_damage.preferences(_reduced_motion, _language)
	add_child(_building_damage)
	_leaves.preferences(_quality == "low", _reduced_motion)
	add_child(_leaves)
	weather.name = "Weather"
	add_child(weather)
	weather.setup(int(world.get("_world_seed")))
	weather.preferences(not _detail.dense_weather, _reduced_motion, _detail.screen_drops)
	motion.setup(world, _ground)
	motion.footing = _footing
	add_child(motion)
	motion.tracks.setup(_terrain)
	add_child(motion.tracks)
	motion.drifts.setup(_terrain, world)
	add_child(motion.drifts)
	sounds.name = "Sounds"
	add_child(sounds)
	sounds.setup(world, _ground, motion, _entities, _resources, _wildfire._fires, _village.wear_at)
	_hero_lines.name = "HeroLines"
	_hero_lines.setup(_entities, sounds.voices)
	add_child(_hero_lines)
	_fireside.name = "FiresideTalk"
	_fireside.setup(_entities, sounds.voices)
	add_child(_fireside)
	trench_works.tile = _surface_tile
	trench_works.ground = _ground
	trench_works.puff = func(at: Vector3) -> void:
		if not _reduced_motion:
			motion.ground_fx.puff(&"dust", at, 7, Color("6b5238d0"), 0.16, Vector3.UP * 0.5)
	trench_works.sound = sounds.play_at
	trench_works.stroke = func(id: String) -> float:
		var animation: AnimationPlayer = _entities.get(id, {}).get("animation")
		return animation.current_animation_position if is_instance_valid(animation) and animation.current_animation == SnowMotion.DIG else 0.0
	add_child(trench_works)
	river.setup(_terrain, _models, motion.ground_fx, fog.is_explored)
	add_child(river)
	felling_arrow.ground = _ground
	add_child(felling_arrow)
	_boss_marks.setup(_ground, motion.ground_fx)
	_boss_marks.shaken = _shake
	_boss_marks.preferences(_quality == "low", _reduced_motion)
	add_child(_boss_marks)
	_siege_stones.setup(_ground)
	_siege_stones.trail = func(at: Vector3) -> void:
		if not _reduced_motion and _quality != "low":
			motion.ground_fx.puff(&"dust", at, 1, Color("b8ac94a0"), 0.06)
	add_child(_siege_stones)
	_shrines.setup(_surface, _hearths, func() -> Node3D: return _models.instantiate_model("brazier"))
	_shrines.preferences(_quality == "low", _reduced_motion)
	add_child(_shrines)
	_missiles.setup(_ground)
	_missiles.is_taken = _is_somebody_at
	_missiles.trail = func(at: Vector3) -> void:
		if not _reduced_motion and _quality != "low":
			motion.ground_fx.puff(&"spark", at, 2, Color("ffb057"), 0.08)
	add_child(_missiles)
	motion.preferences(_quality == "low", _reduced_motion, _entities)
	camera.make_current()
	if _look == null and ForwardLook.active():
		_look = ForwardLook.new()
		_look.setup(self, _environment, _light, _fill)
		_apply_picture_quality()
	_update_camera()
	_selection = _flat_marker(ImmediateMesh.new(), Color("d6b977ac"))
	_selection.hide()
	add_child(_selection)
	_building_selection = _tile(Vector2.ONE * 1.15, Color("eac879bb"), 0.037)
	_building_selection.hide()
	add_child(_building_selection)
	_target_paint = _flat_material(Color("ffd98a38"))
	_target_paint.grow = true
	_target_paint.grow_amount = 0.015
	_target_ring = _flat_marker(ImmediateMesh.new(), Color("ffd98acc"))
	_target_ring.hide()
	add_child(_target_ring)
	_hint = _label("", Color("ffe6ac"), 30)
	_hint.no_depth_test = true
	_hint.hide()
	add_child(_hint)
	_book = _create_book()
	_book.hide()
	add_child(_book)
	if DisplayServer.get_name() != "headless" and RenderingServer.render_loop_enabled:
		_begin_rehearsal()
		_rehearse_occlusion()

func set_language(language: String) -> void:
	_language = language
	_building_damage.preferences(_reduced_motion, language)
	for entity: Dictionary in _entities.values():
		if entity.group == "sites":
			entity.site_label.text = _site_title(entity.spec)
		elif entity.group == "places":
			entity.site_label.text = Places.text(PLACE_MODELS.find_key(entity.spec), "title", language)
		elif entity.group == "camps" and is_instance_valid(entity.site_label):
			entity.site_label.text = Village.text(Village.TITLE, language)
	_update_hint()

## detail holds the values that differ from the ones of the quality level.
func set_display_preferences(quality: String, reduce_motion: bool, interact_key: String, detail := {}) -> void:
	_quality = quality
	_detail = GraphicsDetail.of(detail, quality)
	_world_share = detail.get("world_share", 1.0)
	_terrain.set_quality(_detail.grass, _detail.water_reflections)
	_models.set_low_detail(quality == "low")
	if reduce_motion and not _reduced_motion:
		for effect: Node3D in _effects.get_children():
			effect.hide()
			effect.queue_free()
		for record: Dictionary in _resources.values():
			var shake: Tween = record.get("shake")
			if shake != null and shake.is_valid():
				shake.kill()
				_rock_resource(0.0, record.node, Vector3.RIGHT)
	_reduced_motion = reduce_motion
	weather.preferences(not _detail.dense_weather, reduce_motion, _detail.screen_drops)
	motion.preferences(quality == "low", reduce_motion, _entities)
	_hearths.preferences(quality == "low", reduce_motion, _entities)
	_wildfire.preferences(quality == "low", reduce_motion)
	_trap_fires.preferences(quality == "low", reduce_motion)
	_building_damage.preferences(reduce_motion, _language)
	_leaves.preferences(quality == "low", reduce_motion)
	_boss_marks.preferences(quality == "low", reduce_motion)
	_shrines.preferences(quality == "low", reduce_motion)
	_interact_key = interact_key
	_light.shadow_enabled = _detail.shadows != "off"
	_apply_picture_quality()
	for entity: Dictionary in _entities.values():
		var fire: OmniLight3D = entity.get("fire")
		if is_instance_valid(fire):
			fire.visible = quality != "low"
	_update_hint()

func _exit_tree() -> void:
	# The menus share this viewport and do not need smoothed 3D edges.
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	get_viewport().mesh_lod_threshold = MENU_LOD
	if _look != null:
		ForwardLook.release(get_viewport())

func _apply_picture_quality() -> void:
	get_viewport().msaa_3d = PICTURE_MSAA.get(_quality, Viewport.MSAA_DISABLED)
	get_viewport().mesh_lod_threshold = PICTURE_LOD.get(_quality, MENU_LOD)
	# Tone mapping runs inside the material shaders. Glow and grading need extra full-screen passes.
	_environment.glow_enabled = _detail.glow and _quality == "high"
	_environment.adjustment_enabled = _quality != "low"
	if _look != null:
		_look.apply(get_viewport(), _quality, _reduced_motion, _detail, _world_share)

func book_at_screen_point(screen_point: Vector2) -> bool:
	if not _book.is_visible_in_tree():
		return false
	var ray: Array[Vector3] = [camera.project_ray_origin(screen_point), camera.project_ray_normal(screen_point)]
	var to_local_book := _book.global_transform.affine_inverse()
	var bounds := AABB(Vector3(-0.24, 0.0, -0.18), Vector3(0.48, 0.79, 0.36))
	var local_hit: Variant = bounds.intersects_ray(to_local_book * ray[0], to_local_book.basis * ray[1])
	return local_hit is Vector3 and ray[0].distance_squared_to(_book.to_global(local_hit)) < _ground_hit_distance(ray)

func pick_map(screen_point: Vector2) -> Vector2:
	var hit: Variant = _terrain.intersect_ray(
		camera.project_ray_origin(screen_point), camera.project_ray_normal(screen_point))
	return Vector2(hit.x, hit.z) if hit is Vector3 else _focus

func screen_direction_to_map(direction: Vector2) -> Vector2:
	var right := camera.global_basis.x
	var down := camera.global_basis.z
	return (Vector2(right.x, right.z).normalized() * direction.x +
		Vector2(down.x, down.z).normalized() * direction.y).normalized()

func zoom_by(factor: float) -> void:
	_gliding = false
	_zoom = clampf(_zoom / factor, 6.5, 26.0)

## Swings the camera around its center. A positive angle moves it to its own right.
func turn_by(angle: float) -> void:
	_turn += angle

func reset_turn() -> void:
	# Come back the short way, however many times the camera went around.
	_yaw = wrapf(_yaw, -PI, PI)
	_turn = 0.0

## Shows where a tree falls if the hero chops it down now, by the same rule as `strike_deposit` on the host.
func mark_felling(cell: Vector2i, hero: Vector2) -> void:
	var blows := steady_wind()
	var angle := blows.angle() if Wind.leans(blows) else (Vector2(cell) - hero).angle()
	felling_arrow.point_from(cell, angle, FallingTrunk.length_at(_world.terrain(cell), cell), hero, _surface_revision)

func steady_wind() -> Vector2:
	return weather.steady_wind(_calendar)

## How a direction on the map runs across the screen, with y pointing down.
func map_direction_to_screen(direction: Vector2) -> Vector2:
	var way := Vector3(direction.x, 0.0, direction.y)
	return Vector2(way.dot(camera.global_basis.x), -way.dot(camera.global_basis.y)).normalized()

## Direction on the map that points up on the screen.
func heading() -> Vector2:
	return screen_direction_to_map(Vector2.UP)

## Size of the picture and turn of the camera, as the player has asked for them.
func camera_pose() -> Vector2:
	return Vector2(_zoom, _turn)

## A view closer than the wheel allows, for the hero who lies on the ground.
func close_up(extent: float) -> void:
	_zoom = extent
	camera.size = extent

func back_away() -> void:
	_zoom = START_ZOOM
	_gliding = true

func ground_at(point: Vector2) -> Vector3:
	return _ground(point)

## The closest tree, deposit or plant of the given kinds that still has something to give and has been seen.
func nearest_source(kinds: Array, from: Vector2) -> Dictionary:
	var best := {}
	var nearest := INF
	var deposits: Dictionary = _frame.get("deposits", {})
	for cell: Vector2i in _sources:
		if _sources[cell][0] not in kinds:
			continue
		var distance := from.distance_squared_to(Vector2(cell))
		if distance >= nearest or _occupied.has(cell) or not fog.is_explored(cell):
			continue
		var deposit: Variant = deposits.get(_sources[cell][2], 1)
		if int(deposit.get("left", 1) if deposit is Dictionary else deposit) <= 0:
			continue
		nearest = distance
		best = {"place": Vector2(cell)}
	return best

func reset_zoom() -> void:
	_zoom = START_ZOOM
	camera.size = _zoom

func snap_focus(point: Vector2) -> void:
	_focus = point
	_camera_center = point
	_follow_offset = Vector2.ZERO
	_recenter()
	_update_camera()

func set_focus(point: Vector2) -> void:
	_follow_player = false
	_focus = point

## Shows the own hero at this point at once, ahead of the snapshots.
func lead_player(point: Vector2) -> void:
	var player: Dictionary = _entities.get("players:" + _own_id, {})
	if player.is_empty() or player.has("fort_climb"):
		return
	if not player.has("trail"):
		player.trail = Trail.new()
		player.trail.reset(Vector2(player.node.position.x, player.node.position.z))
	player.trail.lead(point)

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
		motion.aim(actor, target - _point(_frame.get("players", {}).get(_own_id, {})))

## Loads the models of a fight while the world opens. Otherwise the first raider, guard or engine of each kind
## stops the picture for a moment in the middle of the battle.
func prepare_battle() -> void:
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
	Avatar.prepare(bodies, tools)
	_prepare_landscape()
	WorldSounds.Library.prepare()
	for model in ["rival"] + Engines.KINDS.keys():
		_models.instantiate_model(model, true).free()
	var hero := _models.instantiate_model("player", true)
	var rigs := hero.find_children("*", "Skeleton3D", true, false)
	if not rigs.is_empty():
		Avatar.prepare_heroes(rigs[0])
	hero.free()
	_rehearse(bodies)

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
	for kind: String in PLACE_MODELS.values():
		var place := _models.instantiate_model(kind)
		if place != null:
			place.free()

func _prepare_resource(asset: String, source: String) -> void:
	var model := _models.instantiate_model(asset)
	if model == null:
		return
	_models.fit_model(model, _resource_size(source), 0.0, source == "wood")
	_resource_fits[asset] = model.transform
	model.free()

func _begin_rehearsal() -> void:
	_rehearsal_frames = REHEARSAL_FRAMES
	if is_instance_valid(_rehearsal):
		return
	_rehearsal = Node3D.new()
	_rehearsal.name = "Rehearsal"
	_rehearsal.position.y = -REHEARSAL_DEPTH
	add_child(_rehearsal)

## Draws one fighter of every kind deep under the ground, so that the graphics driver builds their shaders now and not in battle.
func _rehearse(bodies: Array) -> void:
	if _battle_rehearsed:
		return
	_battle_rehearsed = true
	_begin_rehearsal()
	for body: String in bodies:
		for clan: String in ["", Clans.FIGHTERS.keys()[0]]:
			var figure := _models.instantiate_model("rival", true)
			_rehearsal.add_child(figure)
			Avatar.apply(figure, _resident_look(body), "", body, true, false, clan)
	for undressed: bool in [false, true]:
		var hero := _models.instantiate_model("player", true)
		_rehearsal.add_child(hero)
		Avatar.apply(hero, {}, "", "", false, undressed)
	_rehearsal.add_child(_models.instantiate_model("loot_death_backpack"))
	for animal: String in Models.ANIMAL_SCALE:
		_rehearsal.add_child(_models.animal_model(animal))
	for cue: String in ["stone-break", "tree-fall"]:
		var burst := Impact.new()
		_rehearsal.add_child(burst)
		burst.burst(cue, 0, false)
	var arrow := WorldMotion.Arrow.new()
	_rehearsal.add_child(arrow)
	arrow.setup(Vector3.ZERO, Vector3.FORWARD * 20.0, null, func(_at: Vector3) -> void: pass)
	arrow.kindle(null)
	for engine: String in Engines.KINDS:
		_rehearsal.add_child(_models.instantiate_model(engine, true))

func _rehearse_occlusion() -> void:
	# Use the same meshes, surfaces and pass as a building obscuring the hero.
	_fade_materials.clear()
	var samples: Array[Node3D] = [Gatehouse.create(WIDE_GATE_HEIGHT)]
	for stone: bool in [false, true]:
		var wall := MeshInstance3D.new()
		wall.mesh = Rampart.section(stone, FENCE_HEIGHT, 1.0, Rampart.NORTH)
		samples.append(wall)
	for kind in ["house", "town_hall"]:
		samples.append(_models.instantiate_model(kind))
	for building in samples:
		_rehearsal.add_child(building)
		var surfaces := _meshes(building)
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
	_warming_fades = true
	await RenderingServer.frame_post_draw
	_warming_fades = false
	for fade in _warm_fades:
		fade.update(false, 0.0, true)
	_warm_fades.clear()

func _end_rehearsal() -> void:
	if _rehearsal == null:
		return
	_rehearsal_frames -= 1
	if _rehearsal_frames <= 0:
		_rehearsal.queue_free()
		_rehearsal = null

func set_snapshot(snapshot: Dictionary, own_id: String) -> void:
	var initial := _frame.is_empty()
	var previous := _frame
	_frame = snapshot
	_own_id = own_id
	_calendar = float(snapshot.get("calendar_time", 0.0))
	var visibility_changed := fog.apply_snapshot(snapshot.get("fog", {}), not initial)
	var broken := motion.ice.adopt(_calendar, snapshot.get("ice", {}))
	if not initial:
		motion.shatter(broken)
	_occupied.clear()
	var buildings: Dictionary = snapshot.get("buildings", {})
	var pits: Array[Vector2i] = []
	var leaning: Dictionary[Vector2i, bool] = {}
	motion.lit_tar.clear()
	motion.flat.clear()
	for id: String in buildings:
		var building: Dictionary = buildings[id]
		for cell in Placement.building_cells(building):
			_occupied[cell] = id
			if Placement.is_fence(building.type):
				leaning[cell] = true
		if Placement.is_trap(building.type):
			motion.flat[Vector2i(_point(building).round())] = true
		if building.has("sprung") and building.type == "spike_pit":
			pits.append(Vector2i(_point(building).round()))
		if building.has("alight"):
			motion.lit_tar[_point(building)] = float(building.alight)
	var flooded := _flood(snapshot, not initial)
	_lay_bridges(buildings)
	var surface_changed := _terrain.set_footprints(_level_ground(), not initial, leaning) or flooded
	if surface_changed:
		_surface_revision += 1
		motion.tracks.resurface()
		motion.drifts.resurface(_occupied)
	_terrain.dig(pits)
	if initial:
		_village.survey(_world, buildings)
	else:
		_village.survey_later(_world, buildings)
	var followed: Dictionary = snapshot.get("players", {}).get(own_id, {})
	var camera_warp := _follow_player and not followed.is_empty() \
		and _actor_warps(_entities.get("players:" + own_id, {}), followed, _point(followed))
	if camera_warp:
		_focus = _point(followed)
		_camera_center = _focus
		_follow_offset = Vector2.ZERO
		_recenter(false)
	_sync_resources(surface_changed or camera_warp, initial)
	motion.observe(previous, snapshot, _entities, _occupied, own_id)
	trench_works.observe(snapshot, fog.is_visible)
	trench_works.show_plan(snapshot.get("trench_plan", PackedInt32Array()), _surface_revision)
	_sync_entities(previous.get("drops", {}) if not initial else snapshot.get("drops", {}), initial or camera_warp)
	if visibility_changed:
		fog.finish_texture()
		_terrain.set_visibility(fog)
	if camera_warp:
		_update_camera()
	_observe_casts(snapshot)
	_wildfire.observe(snapshot, _resources, _entities)
	_trap_fires.observe(snapshot, _entities)
	_building_damage.observe(snapshot, _entities, _camera_center, float(_radius))
	_observe_lightning(snapshot.get("strikes", []), initial)
	sounds.observe(previous, snapshot, own_id, _language)
	_hero_lines.observe(snapshot, _language)
	_fireside.observe(snapshot, _language)
	_prune_strategy_selection()
	_update_gate_navigation()
	_observe_world_sounds(snapshot.get("sound_events", []), initial)
	var altar: Variant = snapshot.get("resident_book", {}).get("altar")
	_book.visible = altar is Vector2i and fog.is_explored(altar)
	if _book.visible:
		_book.position = _ground(Placement.ledger_position(altar))
	_update_hint()

## The gates and the land of the snapshot tell where bridges lie, just as on the host.
func _lay_bridges(buildings: Dictionary) -> void:
	bridges = Drawbridge.all(_world, buildings, _occupied)
	if _world.set_bridged(Drawbridge.covered(_world, buildings, bridges)):
		_gate_navigation.invalidate_ground()
	_lowered = _river_decks.duplicate()
	for id in bridges:
		if not Placement.gate_open(buildings[id]):
			continue
		var out := Vector2(Placement.gate_across(buildings[id].gate_axis))
		for deck: Dictionary in bridges[id]:
			var line := {"from": _point(buildings[id]), "out": out * deck.side, "length": deck.length}
			for cell: Vector2i in deck.cells + deck.landing:
				_lowered[cell] = line

## The cells that share one level: the buildings and the ends of the bridges.
func _level_ground() -> Dictionary:
	var plots := _occupied.duplicate()
	plots.merge(_river_banks)
	for id in bridges:
		for deck: Dictionary in bridges[id]:
			for cell: Vector2i in deck.landing:
				if not _world.is_water(cell) and not plots.has(cell):
					plots[cell] = "%s:%d" % [id, deck.side]
	return plots

## The height of the lowered bridge at this place, or -INF beside it.
func _bridge_height(point: Vector2) -> float:
	var cell := Vector2i(point.round())
	if not _lowered.has(cell):
		return -INF
	var line: Dictionary = _lowered[cell]
	var along: float = (point - line.from).dot(line.out) - Bridge3D.HINGE
	var reach := Bridge3D.reach_of(line.length)
	if along < 0.0 or along > reach:
		return -INF
	var banks := _bridge_banks(line.from, line.out, line.length)
	return lerpf(banks.x, banks.y, along / reach) + Bridge3D.LIFT

## The heights of the ground at the gate and on the far bank.
func _bridge_banks(from: Vector2, out: Vector2, length: int) -> Vector2:
	return Vector2(_terrain.height_at(from), _terrain.height_at(from + out * (length + Bridge3D.REST)))

func _settle_bridges(entity: Dictionary, building: Dictionary) -> void:
	var plan: Array[Dictionary] = []
	var from := _point(building)
	for deck: Dictionary in bridges.get(entity.id, []):
		var banks := _bridge_banks(from, Vector2(Placement.gate_across(building.gate_axis)) * deck.side, deck.length)
		plan.append({"side": deck.side, "length": deck.length,
			"near": banks.x - entity.node.position.y, "far": banks.y - entity.node.position.y})
	var inside := -_outer_edge(entity.node, Vector2i(from.round()), entity.owner) if entity.gate_span > 1 else 1
	if entity.visual.set_bridges(plan, inside) or (not plan.is_empty() and entity.get("bridge_down") != Placement.gate_open(building)):
		entity.bridge_down = Placement.gate_open(building)
		_renew_fade(entity)

## The parts of a building have changed, so its fading has to know the new ones.
func _renew_fade(entity: Dictionary) -> void:
	entity.fade.update(false, 0.0, true)
	var parts := _meshes(entity.visual)
	entity.fade = BuildingFade.new(entity.visual.fading_parts(parts) if entity.spec == "gate" else parts, entity.spec == "gate")
	entity.erase("snow_cap")

## Brings the land in line with the trenches of the server. Returns whether anything changed.
func _flood(snapshot: Dictionary, later: bool) -> bool:
	var trenches: PackedInt32Array = snapshot.get("trenches", PackedInt32Array())
	river.learn(_world, snapshot.get("river", {}))
	# Water age, health and repair progress do not move a bank or open a ford.
	# Refresh the geometry only when the set of crossings or their state changes.
	var layout := {}
	for id: String in river.states:
		var state: Dictionary = river.states[id]
		layout[id] = int(state.get("broken", false)) + 2 * int(state.get("shut", false))
	if _river_ready and layout == _river_layout and trenches == _world.trench_list():
		return false
	_river_ready = true
	_river_layout = layout
	_river_decks = river.decks()
	var changed: Array[Vector2i] = []
	var channels := RiverWorks.channels_of(river.sites)
	var shallows := RiverWorks.shallows_of(river.sites)
	if trenches != _world.trench_list() or channels != _world.channels() or shallows != _world.shallows():
		changed = _terrain.flood(World.trench_cells(trenches), later, channels, shallows)
	_river_banks = river.banks(_world)
	if RiverWorks.lay(_world, river.sites, river.states) or not changed.is_empty():
		_gate_navigation.invalidate_ground()
	if changed.is_empty():
		return false
	motion.drifts.drifts.setup(_world)
	_village.forget()
	for cell in changed:
		_sources.erase(cell)
		var source: String = _world.resource_at(cell)
		if not source.is_empty() and _region != Vector2i.MAX and cell.distance_squared_to(_region * 4 + Vector2i(2, 2)) <= _radius * _radius:
			_record_source(cell, source)
	return true

func surface_revision() -> int:
	return _surface_revision

func select_strategy_targets(screen_point: Vector2, area: Rect2, dragged: bool) -> String:
	clear_strategy_selection()
	var owner: String = _frame.get("settlement_owner", _own_id)
	var ray_origin := camera.project_ray_origin(screen_point)
	var ray_direction := camera.project_ray_normal(screen_point)
	var closest := INF
	var hit := ""
	for key: String in _entities:
		var entity: Dictionary = _entities[key]
		if entity.group not in STRATEGY_GROUPS or entity.owner != owner:
			continue
		var node: Node3D = entity.node
		if camera.is_position_behind(node.global_position):
			continue
		var bounds := _entity_bounds(entity)
		if dragged:
			if area.intersects(_projected_bounds(bounds)):
				_add_strategy_marker(key, entity)
		else:
			var intersection: Variant = bounds.intersects_ray(ray_origin, ray_direction)
			if intersection is Vector3:
				var distance := ray_origin.distance_squared_to(intersection)
				if distance < closest:
					closest = distance
					hit = key
	var ray: Array[Vector3] = [ray_origin, ray_direction]
	if not hit.is_empty() and closest < _ground_hit_distance(ray):
		var entity: Dictionary = _entities[hit]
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
	var marker := _tile(Vector2.ONE, Color("eac879bb"), 0.055) if building else _flat_marker(ImmediateMesh.new(), Color("eac879ac"))
	if building:
		_fit_building_marker(marker, _frame.buildings[entity.id])
		marker.position = entity.node.position
	else:
		_place_ring(marker, entity.node.position)
	add_child(marker)
	_strategy_markers[key] = marker

func _prune_strategy_selection() -> void:
	var owner: String = _frame.get("settlement_owner", _own_id)
	for key: String in _strategy_markers.keys():
		var group := key.get_slice(":", 0)
		var record: Dictionary = _frame.get(group, {}).get(key.substr(group.length() + 1), {})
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
		var entity: Dictionary = _entities.get(key, {})
		marker.visible = not entity.is_empty()
		if marker.visible:
			if entity.group == "buildings":
				marker.position = entity.node.position
			else:
				_place_ring(marker, entity.node.position)

func _projected_bounds(bounds: AABB) -> Rect2:
	var rect := Rect2(camera.unproject_position(bounds.position), Vector2.ZERO)
	for index in range(1, 8):
		rect = rect.expand(camera.unproject_position(bounds.get_endpoint(index)))
	return rect

func set_building_selected(id: String) -> void:
	_selected_building = id
	_update_building_selection()

## The bridges that this gate has or would have.
func bridges_of(gate: Dictionary) -> Array[Dictionary]:
	return Drawbridge.of_gate(_world, gate, _occupied)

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
		var distance := _bounds_distance(ray, _entity_bounds(entity))
		if distance < closest:
			closest = distance
			result = entity.id
	return result if not result.is_empty() and closest < _ground_hit_distance(ray) else ""

func _fence_pick_extent(entity: Dictionary) -> Vector3:
	if entity.spec == "gate":
		if entity.gate_span > 1:
			var size: Vector3 = entity.extent
			size.y = FENCE_HEIGHT + Gatehouse.EXTRA_HEIGHT
			if size.x > size.z:
				size.z = Gatehouse.DEPTH
			else:
				size.x = Gatehouse.DEPTH
			return size
		return entity.extent
	var high := FENCE_HEIGHT + Rampart.PARAPET
	if entity.visual.has_junction():
		return Vector3(Rampart.DEPTH, high, Rampart.DEPTH)
	var holder: Node3D = entity.node
	if absf(holder.rotation.y) > 1.0:
		return Vector3(Rampart.DEPTH, high, 1.0)
	return Vector3(1.0, high, Rampart.DEPTH)

func _update_building_selection() -> void:
	var entity: Dictionary = _entities.get("buildings:" + _selected_building, {})
	_building_selection.visible = not entity.is_empty()
	if _building_selection.visible:
		_building_selection.position = entity.node.position
		var size := Placement.size_of(_frame.get("buildings", {}).get(_selected_building, {}))
		_building_selection.scale = Vector3(size.x, 1.0, size.y)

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
			and _preview_turns == turns and _preview_connections == connections \
			and _preview_surface_revision == _surface_revision:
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
	_preview_surface_revision = _surface_revision
	_preview = Node3D.new()
	_preview.name = "BuildingPreview"
	add_child(_preview)
	var tint := Color("82cf9490") if valid else Color("e7796790")
	var original_size: Vector2i = definition.footprint
	var footprint := Placement.rotated_size(original_size, turns)
	for square in Placement.cells(cell, footprint):
		_preview.add_child(_surface_tile(Vector2(square), 0.96, tint, 0.025))
	var holder := Node3D.new()
	holder.position = _ground(_foundation(Vector2(cell), footprint))
	_preview.add_child(holder)
	var model_id := _models.building_model(kind, true)
	var ghost: Node3D
	if fence:
		ghost = FENCE_SCENE.instantiate()
		holder.add_child(ghost)
		ghost.setup(_models, model_id, FENCE_HEIGHT, false, false)
		holder.rotation.y = _fence_yaw(connections, turns)
		ghost.set_connections(connections, _outer_edge(holder, cell))
		_lay_fence(ghost, holder, cell, connections)
	else:
		var entrance := Vector2(cell + Placement.rotated_offset(definition.entrance, original_size, turns))
		_preview.add_child(_surface_tile(entrance, 0.72, Color("e7c879b0") if valid else tint, 0.032))
		ghost = _models.instantiate_model(model_id)
		if ghost == null:
			return
		_models.fit_model(ghost, Vector2(original_size) * 0.97, _building_height(kind, footprint), false, _largest_model(kind, model_id))
		holder.rotation.y = Placement.building_yaw(turns)
		holder.add_child(ghost)
	var material := _flat_material(tint.lightened(0.16))
	for mesh in _meshes(ghost):
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Paints the building that a click would take down: red when it can go, grey when it cannot.
func set_demolition(id: String, allowed: bool) -> void:
	var entity: Dictionary = _entities.get("buildings:" + id, {})
	var record: Dictionary = _frame.get("buildings", {}).get(id, {})
	if entity.is_empty() or record.is_empty():
		clear_preview()
		return
	# The model changes while people build, and the mark follows it.
	var stamp := [id, allowed, entity.visual.get_instance_id(), Placement.building_cells(record), _surface_revision]
	if _demolition_stamp == stamp:
		return
	clear_preview()
	_demolition_stamp = stamp
	_preview = Node3D.new()
	_preview.name = "DemolitionMark"
	add_child(_preview)
	var tint := Color("e0452ea0") if allowed else Color("8c8c8c90")
	for cell in Placement.building_cells(record):
		_preview.add_child(_surface_tile(Vector2(cell), 0.96, tint, 0.03))
	var paint := _flat_material(tint)
	paint.albedo_color.a = 0.45
	paint.grow = true
	paint.grow_amount = 0.015
	for mesh in _meshes(entity.visual):
		if not mesh.is_visible_in_tree():
			continue
		var shell := MeshInstance3D.new()
		shell.mesh = mesh.mesh
		shell.material_override = paint
		shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_preview.add_child(shell)
		shell.global_transform = mesh.global_transform

## The building that is drawn under the pointer, or the one that covers the cell on the ground.
func building_under_cursor(screen_point: Vector2) -> String:
	var hit: String = building_attack_target(screen_point).get("id", "")
	return hit if not hit.is_empty() else building_at_point(pick_map(screen_point))

func clear_preview() -> void:
	_demolition_stamp = []
	_preview_cell = Vector2i.MAX
	_preview_type = ""
	_preview_line = []
	if is_instance_valid(_preview):
		_preview.hide()
		_preview.queue_free()
		_preview = null

func set_fence_preview(path: Array[Vector2i], kind: String, valid: bool) -> void:
	if _preview_line == path and _preview_type == kind and _preview_valid == valid \
			and _preview_surface_revision == _surface_revision:
		return
	clear_preview()
	_preview_line = path
	_preview_type = kind
	_preview_valid = valid
	_preview_surface_revision = _surface_revision
	_preview = Node3D.new()
	_preview.name = "FenceLinePreview"
	add_child(_preview)
	var tint := Color("82cf9490") if valid else Color("e7796790")
	var material := _flat_material(tint.lightened(0.16))
	var model_id := _models.building_model(kind, true)
	for cell in path:
		_preview.add_child(_surface_tile(Vector2(cell), 0.96, tint, 0.025))
		var connections := _fence_connections(cell)
		for direction in World.DIRECTIONS:
			if cell + direction in path and direction not in connections:
				connections.append(direction)
		var ghost: Node3D = FENCE_SCENE.instantiate()
		ghost.position = _ground(Vector2(cell))
		ghost.rotation.y = _fence_yaw(connections, 0)
		_preview.add_child(ghost)
		ghost.setup(_models, model_id, FENCE_HEIGHT, false, false)
		ghost.set_connections(connections, _outer_edge(ghost, cell))
		_lay_fence(ghost, ghost, cell, connections)
		for mesh in _meshes(ghost):
			mesh.material_override = material
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func resource_at_point(cursor: Vector2) -> Dictionary:
	var direct := Vector2i(cursor.round())
	var record: Dictionary = _resources.get(direct, {})
	if not record.is_empty() and record.available:
		return {"cell": direct, "source": record.source}
	var ray := _cursor_ray(cursor)
	var best := INF
	var result := {}
	for cell: Vector2i in _resources:
		if Vector2(cell).distance_squared_to(cursor) > 49.0:
			continue
		record = _resources[cell]
		if not record.available:
			continue
		var distance := _resource_hit_distance(ray, cell, record.source)
		if distance < best:
			best = distance
			result = {"cell": cell, "source": record.source}
	return result if not result.is_empty() and best < _ground_hit_distance(ray) else {}

func resident_under_cursor(screen_point: Vector2, eligible: Dictionary) -> String:
	if eligible.is_empty():
		return ""
	var ray: Array[Vector3] = [camera.project_ray_origin(screen_point), camera.project_ray_normal(screen_point)]
	var owner: String = _frame.get("settlement_owner", _own_id)
	var closest := INF
	var resident := ""
	for entity: Dictionary in _entities.values():
		var group: String = entity.group
		if group not in ACTORS and group not in ["buildings", "captives"]:
			continue
		var node: Node3D = entity.node
		if not node.is_visible_in_tree():
			continue
		var distance := _bounds_distance(ray, _entity_bounds(entity))
		if distance < closest:
			closest = distance
			resident = entity.id if group == "npcs" and entity.owner == owner else ""
	if resident.is_empty() or not eligible.has(resident):
		return ""
	var terrain_hit: Variant = _terrain.intersect_ray(ray[0], ray[1])
	if terrain_hit is Vector3 and ray[0].distance_squared_to(terrain_hit) < closest:
		return ""
	var cursor := Vector2(terrain_hit.x, terrain_hit.z) if terrain_hit is Vector3 else _focus
	return "" if _resource_blocks_ray(ray, cursor, closest) else resident

func bandit_at_point(cursor: Vector2, before_distance := INF) -> String:
	return _pick_entity(cursor, "bandits", "", "", before_distance)

func animal_at_point(cursor: Vector2, before_distance := INF) -> String:
	return _pick_entity(cursor, "animals", "", "", before_distance)

func building_at_point(cursor: Vector2) -> String:
	var direct: String = _occupied.get(Vector2i(cursor.round()), "")
	return direct if not direct.is_empty() else _pick_entity(cursor, "buildings")

func building_attack_target(screen_point: Vector2) -> Dictionary:
	var ray: Array[Vector3] = [camera.project_ray_origin(screen_point), camera.project_ray_normal(screen_point)]
	var closest := INF
	var closest_opaque := INF
	var building_id := ""
	var surface := Vector3.ZERO
	for entity: Dictionary in _entities.values():
		# A trap on the ground hides nobody.
		if entity.group != "buildings" or entity.has("trap"):
			continue
		var node: Node3D = entity.node
		if not node.is_visible_in_tree():
			continue
		var intersection: Variant = _entity_bounds(entity).intersects_ray(ray[0], ray[1])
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
	var ground_hit: Variant = _terrain.intersect_ray(ray[0], ray[1])
	if ground_hit is Vector3:
		if ray[0].distance_squared_to(ground_hit) < closest:
			return {}
		if _resource_blocks_ray(ray, Vector2(ground_hit.x, ground_hit.z), closest):
			return {}
	var cells := Placement.building_cells(_frame.buildings[building_id])
	# Use the surface point's column so tall roofs and wide gates aim at the clicked part of the footprint.
	var cell := Vector2i(Vector2(surface.x, surface.z).round()).clamp(cells.front(), cells.back())
	return {"id": building_id, "point": Vector2(cell), "distance": closest_opaque}

## Marks what the interaction key would use, so that the player sees it before pressing.
func set_interaction_target(group: String, id: String, caption := "") -> void:
	_target_known = true
	if _target != ([group, id] as Array[String]) or _target_caption != caption:
		_target = [group, id]
		_target_caption = caption
		_update_hint()
	_update_target_mark()

func _update_target_mark() -> void:
	var entity: Dictionary = _entities.get("%s:%s" % _target, {})
	_target_ring.visible = _target[0] == "drops" and not entity.is_empty() and not quiet
	if _target_ring.visible:
		_place_ring(_target_ring, entity.node.position)
	if _target[0] != "buildings" or entity.is_empty() or quiet:
		_clear_target_mark()
		return
	# The model changes while people build, and the mark follows it.
	var stamp := [_target[1], entity.visual.get_instance_id(), _surface_revision, entity.get("bridge_down", false)]
	if stamp == _target_stamp:
		return
	_clear_target_mark()
	_target_stamp = stamp
	_target_mark = Node3D.new()
	_target_mark.name = "InteractionMark"
	add_child(_target_mark)
	var parts := _meshes(entity.visual)
	if entity.spec == "gate":
		# The paint on a lowered bridge would hide whoever swims below it.
		parts = entity.visual.fading_parts(parts)
	for mesh in parts:
		if not mesh.is_visible_in_tree():
			continue
		var shell := MeshInstance3D.new()
		shell.mesh = mesh.mesh
		shell.material_override = _target_paint
		shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_target_mark.add_child(shell)
		shell.global_transform = mesh.global_transform

func _clear_target_mark() -> void:
	_target_stamp = []
	if is_instance_valid(_target_mark):
		_target_mark.queue_free()
		_target_mark = null

## Everything on the ground that the hero can pick up from where they stand.
func drops_in_reach() -> Array[String]:
	var found: Array[String] = []
	var player: Dictionary = _frame.get("players", {}).get(_own_id, {})
	if player.is_empty():
		return found
	var drops: Dictionary = _frame.get("drops", {})
	for id: String in drops:
		if not _is_foreign_pack(drops[id]) and _point(player).distance_squared_to(_point(drops[id])) <= PICKUP_REACH * PICKUP_REACH + 0.0001:
			found.append(id)
	return found

## A thing within reach that is drawn under the pointer and is not behind a building.
func drop_under_cursor(screen_point: Vector2) -> String:
	var reach := drops_in_reach()
	if reach.is_empty():
		return ""
	var ray: Array[Vector3] = [camera.project_ray_origin(screen_point), camera.project_ray_normal(screen_point)]
	var closest := float(building_attack_target(screen_point).get("distance", INF))
	var result := ""
	for id in reach:
		var entity: Dictionary = _entities.get("drops:" + id, {})
		if entity.is_empty():
			continue
		var distance := _hit_distance(ray, entity.node.position, DROP_EXTENT)
		if distance < closest:
			closest = distance
			result = id
	return result

func book_position() -> Vector2:
	return Vector2(_book.global_position.x, _book.global_position.z)

func get_nearby_drop_id() -> String:
	return _nearby_id("drops")

## A point above a fallen hero, whether or not the hero is close enough to be drawn.
func above_fallen(id: String, record: Dictionary) -> Vector3:
	var node: Node3D = _entities.get("players:" + id, {}).get("node")
	return (node.position if node != null else _ground(_point(record))) + Vector3.UP * 1.35

func get_nearby_captive_id() -> String:
	return _nearby_id("captives")

func get_nearby_chest_id() -> String:
	return _nearby_id("chests")

## Chests of the camps. They come with the camps in a snapshot.
func _chests() -> Dictionary:
	var chests := {}
	var camps: Dictionary = _frame.get("camps", {})
	for id: String in camps:
		if camps[id].has("chest"):
			chests[id] = {"x": camps[id].chest.x, "y": camps[id].chest.y, "opened": camps[id].opened, "remaining": camps[id].remaining, "place": camps[id].get("place", "")}
			if camps[id].has("carts"):
				chests[id].carts = camps[id].carts
	return chests

## The houses of the rare places. They come with the camps too.
func _places() -> Dictionary:
	var places := {}
	var camps: Dictionary = _frame.get("camps", {})
	for id: String in camps:
		if camps[id].has("place"):
			var where := Places.house(camps[id])
			places[id] = {"x": where.x, "y": where.y, "kind": camps[id].place, "opened": camps[id].get("opened", false)}
	return places

## People who wait at the gate. They come among the residents of a snapshot.
func _refugees() -> Dictionary:
	var refugees := {}
	var people: Dictionary = _frame.get("npcs", {})
	for id: String in people:
		if people[id].get("refugee", false) and people[id].state != "leaving":
			refugees[id] = people[id]
	return refugees

func get_nearby_refugee_id() -> String:
	return _nearby_id("refugees")

func get_nearby_stranger_id() -> String:
	return _nearby_id("strangers")

## Wounded peddlers. They come with the events of the map in a snapshot.
func _strangers() -> Dictionary:
	var strangers := {}
	var events: Dictionary = _frame.get("events", {})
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
	return _frame.get(group, {})

## An unlit brazier of a haunted shrine within reach: its camp and number, or nothing.
func get_nearby_brazier() -> Array:
	var here := _point(_frame.get("players", {}).get(_own_id, {}))
	for id: String in _frame.get("shrines", {}):
		var camp: Dictionary = _frame.get("camps", {}).get(id, {})
		if camp.is_empty():
			continue
		var spots := Places.braziers(camp)
		for index in spots.size():
			if not _frame.shrines[id].lit[index] and here.distance_to(spots[index]) <= Sim.Rescues.Spirits.LIGHT_REACH:
				return [id, index]
	return []

func _process(delta: float) -> void:
	var weight := 1.0 if _reduced_motion else 1.0 - exp(-11.0 * delta)
	_gliding = _gliding and absf(camera.size - _zoom) > 0.05 and not _reduced_motion
	camera.size = lerpf(camera.size, _zoom, 1.0 - exp(-GLIDE_PACE * delta) if _gliding else weight)
	_yaw = lerpf(_yaw, _turn, weight) if absf(_turn - _yaw) > 0.0005 else _turn
	_tremor = move_toward(_tremor, 0.0, delta * 2.2)
	_admit_newcomer()
	motion.share_detail(_camera_center, delta, _entities)
	_end_rehearsal()
	_update_late()
	_frame_count += 1
	var planes := camera.get_frustum()
	for key: String in _entities:
		var entity: Dictionary = _entities[key]
		if entity.get("crowd", false):
			_move_crowd(entity, delta, planes)
		elif entity.group in ACTORS:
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
	if _glow != null:
		_glow.position = _ground(_camera_center) + _camera_side() * 1.1 + Vector3.UP * 1.5
		_glow.light_energy = move_toward(_glow.light_energy, GLOW_ENERGY if quiet else 0.0, delta * 0.9)
		if _glow.light_energy <= 0.0:
			_glow.queue_free()
			_glow = null
	weather.blow(_calendar, delta)
	weather.update_weather(_calendar, _camera_center)
	weather.rain.frame(camera, _ground(_camera_center))
	_blow_leaves(delta)
	_wildfire.advance(delta, _camera_center, weather.wind, motion.ground_fx)
	_trap_fires.advance(delta, _camera_center, weather.wind, motion.ground_fx)
	_building_damage.visible = not quiet
	_building_damage.advance(delta, camera.size)
	_hero_lines.visible = not quiet
	_hero_lines.advance(delta, camera.size)
	_fireside.visible = not quiet
	_fireside.advance(delta, camera.size)
	trench_works.advance()
	river.survey(_camera_center, _surface_revision, _reduced_motion)
	river.advance(delta)
	motion.wind = weather.wind
	motion.climate = Vector2(weather.wet, weather.snow)
	sounds.voices.weather(weather.snow > 0.3, weather.kind == "storm")
	sounds.advance(delta, _camera_center, _yaw)
	if motion.wake.advance(delta):
		_terrain.set_wake(motion.wake.rings)
	_terrain.set_ice(weather.ice, motion.ice.cells, _camera_center)
	motion.tracks.advance(delta, weather.snow)
	motion.drifts.advance(_calendar, weather.snow, _camera_center, camera.size * 0.95)
	_models.climate(weather.wet, weather.snow, _reduced_motion or _quality == "low", weather.autumn, weather.bare)
	_models.reveal(player.node.position if not player.is_empty() else Vector3.ZERO, not player.is_empty())
	_terrain.set_climate(weather.wet, weather.snow, _reduced_motion, _quality == "low", weather.autumn)
	_terrain.set_zoom(camera.size)
	_update_daylight(delta)
	_village.take_survey()
	if _village.follow(_camera_center):
		_terrain.set_trodden(_village.texture, Vector2(_village.origin), VillageGround.WINDOW)
	_recenter()
	_update_building_fades(player, delta)
	_reveal_swimmers(delta)
	_update_building_snow()
	yard_things.advance(delta, _entities, _frame.get("buildings", {}), _ground, _surface_revision, _models.snow_cap())
	_update_strategy_markers()
	var selected: Dictionary = _entities.get("players:" + _own_id, {})
	_selection.visible = _strategy_markers.is_empty() and not selected.is_empty() and not quiet
	if _selection.visible:
		_place_ring(_selection, selected.node.position, selected.get("below", false))

func _settle_on_ground() -> void:
	_surface_revision += 1
	motion.tracks.resurface()
	motion.drifts.resurface(_occupied)
	_sync_resources(true)
	_sync_entities()

func _blow_leaves(delta: float) -> void:
	_leaves_in -= delta
	if _leaves_in <= 0.0:
		_leaves_in = 1.5
		var trees := PackedVector3Array()
		for cell: Vector2i in _resources:
			var record: Dictionary = _resources[cell]
			if record.source == "wood" and record.available and Models.sheds_leaves(record.get("asset", "")):
				trees.append(record.node.position)
		_leaves.grow_on(trees)
	_leaves.advance(weather.wind, weather.autumn, weather.bare)

func _observe_lightning(strikes: Array, initial: bool) -> void:
	for strike: Dictionary in strikes:
		var serial := int(strike.id)
		if serial <= _strike_seen:
			continue
		_strike_seen = serial
		if initial:
			continue
		var place: Vector2 = strike.position
		weather.crash(place.distance_to(_camera_center))
		_shake(0.5, place)
		if _reduced_motion:
			continue
		var bolt := Lightning.new()
		bolt.position = _ground(place)
		_effects.add_child(bolt)
		bolt.strike(serial, camera.global_basis.z)
		motion.ground_fx.puff(&"flame", bolt.position + Vector3.UP * 0.4, 14, Color("ffd9a0"), 0.3, Vector3.UP * 1.6)
		motion.ground_fx.puff(&"dust", bolt.position, 10, Color("6b6257b0"), 0.5)

func _place_ring(marker: MeshInstance3D, at: Vector3, below := false) -> void:
	var ring := marker.mesh as ImmediateMesh
	if marker.get_meta(&"surface_revision", -1) == _surface_revision and marker.position.is_equal_approx(at):
		return
	marker.set_meta(&"surface_revision", _surface_revision)
	marker.position = at
	ring.clear_surfaces()
	ring.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var center := Vector2(at.x, at.z)
	var offset_y := Vector3.UP * 0.019
	var surface := _floor if below else _ground
	for index in 33:
		var offset := Vector2.from_angle(-TAU * index / 32.0)
		ring.surface_add_vertex(surface.call(center + offset * 0.395) - at + offset_y)
		ring.surface_add_vertex(surface.call(center + offset * 0.359) - at + offset_y)
	ring.surface_end()

func _update_building_fades(player: Dictionary, delta: float) -> void:
	var has_player := not player.is_empty()
	var position: Vector3 = player.node.position if has_player else Vector3.ZERO
	var toward_camera := camera.global_basis.z * BUILDING_FADE_RAY_LENGTH
	var nearby_characters: Array[Vector3] = []
	for actor: Dictionary in _entities.values():
		if actor.group in ["players", "npcs", "bandits", "captives"]:
			var at: Vector3 = actor.node.position
			if Vector2(at.x, at.z).distance_squared_to(_camera_center) <= 144.0:
				nearby_characters.append(at)
	for entity: Dictionary in _entities.values():
		var fade: BuildingFade = entity.get("fade")
		if fade == null:
			continue
		var fade_out := false
		if entity.spec in ["palisade", "stone_wall", "gate"]:
			for at in nearby_characters:
				if at.distance_squared_to(entity.node.position) < BUILDING_FADE_RANGE * BUILDING_FADE_RANGE and fade.obscures(at, toward_camera):
					fade_out = true
					break
		elif has_player and position.distance_squared_to(entity.node.position) < BUILDING_FADE_RANGE * BUILDING_FADE_RANGE:
			fade_out = fade.obscures(position, toward_camera)
		if _warming_fades and not fade_out and fade.is_solid() and entity.spec in ["house", "town_hall", "gate"]:
			fade.update(true, 0.0, true)
			_warm_fades.append(fade)
			continue
		entity.showing_occluded_actor = fade_out
		fade.update(fade_out, delta, _reduced_motion)

## Nobody disappears below a bridge.
func _reveal_swimmers(delta: float) -> void:
	var swimmers: Array[Vector3] = []
	for actor: Dictionary in _entities.values():
		if actor.group == "players" and (actor.get("below", false) or actor.get("swim_pose", false)):
			swimmers.append(actor.node.position)
	var toward_camera := camera.global_basis.z * BUILDING_FADE_RAY_LENGTH
	river.reveal(swimmers, toward_camera, delta)
	for id in bridges:
		var entity: Dictionary = _entities.get("buildings:" + id, {})
		if entity.get("spec", "") == "gate":
			entity.visual.reveal(swimmers, toward_camera, delta, _reduced_motion)

func _update_building_snow() -> void:
	var cap := _models.snow_cap()
	for entity: Dictionary in _entities.values():
		if entity.group != "buildings" or entity.spec in ["campfire", "bonfire", "torch"]:
			continue
		# A see-through building sheds its snow, or the hero behind it would stay hidden.
		var fade: BuildingFade = entity.get("fade")
		var wanted: Material = cap if fade == null or fade.is_solid() else null
		if entity.get("snow_cap") == wanted:
			continue
		entity.snow_cap = wanted
		for visual in _meshes(entity.visual):
			visual.material_overlay = wanted

func _camera_side() -> Vector3:
	return Vector3(CAMERA_OFFSET.x, 0.0, CAMERA_OFFSET.z).normalized().rotated(Vector3.UP, _yaw)

func _update_camera() -> void:
	var center := _ground(_camera_center) + Vector3.UP * 0.45
	if _follow_player:
		var player: Dictionary = _entities.get("players:" + _own_id, {})
		if not player.is_empty():
			center.y = 0.45 + player.node.position.y
	camera.position = center + CAMERA_OFFSET.rotated(Vector3.UP, _yaw)
	camera.look_at(center)
	if _tremor > 0.0:
		var phase := Time.get_ticks_msec() * 0.001
		camera.position += (camera.basis.x * sin(phase * 61.0) + camera.basis.y * sin(phase * 47.0 + 1.0)) * 0.09 * _tremor * _tremor

func _update_daylight(delta := 0.0) -> void:
	var sun := clampf((Calendar.daylight(_calendar) + 0.35) / 1.1, 0.0, 1.0)
	var cloud := weather.cloud
	_light.light_energy = lerpf(0.12, 0.87, sun) * (1.0 - 0.49 * cloud) + weather.flash
	_light.light_color = Color("acbded").lerp(Color("fff0d1"), sun).lerp(Color("c2d6ee"), cloud * 0.79)
	_fill.light_energy = lerpf(0.03, 0.19, sun)
	_environment.background_color = Color("253044").lerp(Color("34494f"), sun)
	_environment.ambient_light_energy = lerpf(0.44, 0.70, sun) * (1.0 - 0.13 * cloud) + weather.flash * 0.54
	_environment.ambient_light_color = Color("9bb2df").lerp(Color("c2dbeb"), sun).lerp(Color("a4b9cb"), cloud * 0.5)
	# Snow already brightens the ground, so a snowy night needs less exposure to stay dark.
	_environment.tonemap_exposure = lerpf(NIGHT_EXPOSURE, DAY_EXPOSURE, sun) * (1.0 - 0.32 * weather.snow * (1.0 - sun))
	_hearths.update(sun, cloud, _entities, fog)
	if not has_node("AirOverhaul"):
		_update_raid_fog()
	if _look != null:
		# Noon falls between sunrise and sunset. The night keeps the moon where it is.
		var hour := fposmod(Calendar.minutes(_calendar), Calendar.MINUTES_PER_DAY) / 60.0
		_look.daylight(sun, clampf((hour - 12.0) / 6.0, -1.0, 1.0), cloud, weather.snow, weather.flash,
			Vector3(_camera_center.x, 0.0, _camera_center.y), delta, weather.gale)
		var fires: Array[OmniLight3D] = []
		for entity: Dictionary in _entities.values():
			var fire: OmniLight3D = entity.get("fire")
			if is_instance_valid(fire) and fire.visible:
				fires.append(fire)
		_look.share_light(fires)
		for fire in fires:
			_look.flicker(fire, sun)

func _update_raid_fog() -> void:
	if raid_mist:
		if _base_raid_fog.is_empty():
			_base_raid_fog = [_environment.fog_enabled, _environment.fog_mode, _environment.fog_density,
				_environment.fog_depth_begin, _environment.fog_depth_end, _environment.fog_light_color]
		_environment.fog_enabled = true
		_environment.fog_mode = Environment.FOG_MODE_DEPTH
		_environment.fog_density = 0.62
		_environment.fog_depth_begin = CAMERA_OFFSET.length() - 3.0
		_environment.fog_depth_end = CAMERA_OFFSET.length() + 9.0
		_environment.fog_light_color = Color("46586d")
	elif not _base_raid_fog.is_empty():
		_environment.fog_enabled = _base_raid_fog[0]
		_environment.fog_mode = _base_raid_fog[1]
		_environment.fog_density = _base_raid_fog[2]
		_environment.fog_depth_begin = _base_raid_fog[3]
		_environment.fog_depth_end = _base_raid_fog[4]
		_environment.fog_light_color = _base_raid_fog[5]
		_base_raid_fog.clear()

func _recenter(refresh_entities := true) -> void:
	var size := get_viewport().get_visible_rect().size
	var aspect := size.x / maxf(size.y, 1.0)
	var radius := clampi(ceili(_zoom * (0.52 + 0.36 * aspect)) + 2, 14, 32)
	# Project the viewport onto the ground. Along the view direction, relief shifts that projection.
	var camera_basis := camera.global_basis
	var slope := Vector2(camera_basis.z.x, camera_basis.z.z) / camera_basis.z.y
	var horizontal := Vector2(camera_basis.x.x, camera_basis.x.z).abs()
	var vertical := (Vector2(camera_basis.y.x, camera_basis.y.z) - slope * camera_basis.y.y).abs()
	var terrain_slack := slope.abs() * (Terrain.MAX_RELIEF_HEIGHT - World.WATER_SURFACE_Y + 0.45)
	var terrain_extent := (horizontal * aspect + vertical) * (0.5 * maxf(camera.size, _zoom)) + terrain_slack
	terrain_extent = terrain_extent.max(Vector2.ONE * float(radius + 2))
	if _terrain.recenter(_camera_center - terrain_extent, _camera_center + terrain_extent, slope):
		_surface_revision += 1
	var region := Vector2i(floori(_camera_center.x / 4.0), floori(_camera_center.y / 4.0))
	if region == _region and radius == _radius:
		return
	var known_origin := _region * 4 + Vector2i(2, 2)
	var known_radius := _radius if _region != Vector2i.MAX else -1
	_region = region
	_radius = radius
	var origin := region * 4 + Vector2i(2, 2)
	for cell: Vector2i in _sources.keys():
		if cell.distance_squared_to(origin) > radius * radius:
			_sources.erase(cell)
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			if x * x + y * y > radius * radius:
				continue
			var cell := origin + Vector2i(x, y)
			# Most of the circle was already read before the step.
			if known_radius >= 0 and cell.distance_squared_to(known_origin) <= known_radius * known_radius:
				continue
			if not _world.contains_cell(cell):
				continue
			var source: String = _world.resource_at(cell)
			if not source.is_empty():
				_record_source(cell, source)
	if refresh_entities:
		_sync_resources(_placed_revision != _surface_revision)
		_sync_entities()
		_update_gate_navigation()

func _record_source(cell: Vector2i, source: String) -> void:
	_sources[cell] = [source, _models.resource_model(source, _world.terrain(cell), cell), Placement.cell_key(cell)]

func _sync_resources(surface_changed: bool, area_changed := true) -> void:
	if surface_changed:
		_placed_revision = _surface_revision
	var deposits: Dictionary = _frame.get("deposits", {})
	var game_time := float(_frame.get("game_time", 0.0))
	# Only deposits present in this snapshot or the previous one can change on
	# unchanged ground. Keep watching fallen trunks until they fade or regrow.
	var tracked := {}
	for key: String in deposits:
		var place := Vector2i(key.get_slice(",", 0).to_int(), key.get_slice(",", 1).to_int())
		if _sources.has(place):
			tracked[place] = true
	var cells := _sources
	if surface_changed or area_changed or _resource_footprints != _occupied:
		_resource_footprints = _occupied.duplicate()
		for cell: Vector2i in _resources.keys():
			if not _sources.has(cell):
				_remove_resource(cell)
	else:
		cells = _tracked_deposits
		cells.merge(tracked)
		if fog.revision != _resource_fog:
			# Moving sight does not change the assets of already explored cells.
			# Only arrivals and departures need work beyond the tracked deposits.
			for cell: Vector2i in _sources:
				if not _occupied.has(cell) and fog.is_explored(cell) != _resources.has(cell):
					cells[cell] = true
	_resource_fog = fog.revision
	_tracked_deposits = tracked
	for cell: Vector2i in cells:
		if _occupied.has(cell) or not fog.is_explored(cell):
			if _resources.has(cell):
				_remove_resource(cell)
			continue
		var entry: Array = _sources[cell]
		var source: String = entry[0]
		var deposit: Variant = deposits.get(entry[2], 1)
		var available := int(deposit.get("left", 1) if deposit is Dictionary else deposit) > 0
		var age := INF
		if source == "wood" and not available and deposit is Dictionary and deposit.has("felled_at"):
			age = maxf(0.0, game_time - float(deposit.felled_at))
		var felled := age < TreeRemains.TOTAL_SECONDS
		var asset: String = entry[1] if available else ("tree_remains" if felled else "")
		var record: Dictionary = _resources.get(cell, {})
		if record.get("asset", "") == asset:
			if surface_changed and not record.is_empty():
				record.node.position = _ground(Vector2(cell))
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
			_models.fit_model(tree, _resource_size("wood"), 0.0, true)
			var stump := _models.instantiate_model("stump")
			_models.fit_model(stump, Vector2.ONE * 0.54)
			_remove_shadows(stump)
			var remains := TreeRemains.new()
			remains.position = _ground(Vector2(cell))
			remains.rotation.y = _heading_for(cell)
			if deposit.has("fall"):
				# The wind chose the side. The tree itself must not turn as it starts to fall.
				remains.rotation.y = PI - float(deposit.fall)
				var turn := Transform3D(Basis(Vector3.UP, _heading_for(cell) - remains.rotation.y), Vector3.ZERO)
				tree.transform = turn * tree.transform
				stump.transform = turn * stump.transform
			# The falling tree keeps the size it had while standing.
			remains.scale = Vector3.ONE * Models.tree_growth(cell)
			var trunk := FallingTrunk.new()
			var fall := float(deposit.get("fall", PI - remains.rotation.y))
			trunk.setup(cell, fall, FallingTrunk.length_at(_world.terrain(cell), cell), deposit.get("walls", []), _terrain.height_at)
			remains.struck.connect(_tree_struck)
			remains.touched.connect(_wood_landed)
			remains.setup(stump, tree, age, _reduced_motion, trunk)
			remains.landed.connect(motion.tree_landed)
			remains.landed.connect(func(at: Vector3, _along: Vector3) -> void: sounds.play_at("tree-land", Vector2(at.x, at.z)))
			add_child(remains)
			if deposit.has("burnt"):
				Wildfire.char_model(remains, 0.97)
			_resources[cell] = {"node": remains, "source": source, "asset": asset, "available": false}
			continue
		var visual := _models.instantiate_model(asset)
		if visual == null:
			continue
		var holder := Node3D.new()
		holder.position = _ground(Vector2(cell))
		holder.rotation.y = _heading_for(cell)
		if source == "wood":
			holder.scale = Vector3.ONE * Models.tree_growth(cell)
		holder.add_child(visual)
		if _resource_fits.has(asset):
			visual.transform = _resource_fits[asset]
		else:
			_models.fit_model(visual, _resource_size(source), 0.0, source == "wood")
			_resource_fits[asset] = visual.transform
		if source not in TALL_SOURCES:
			_remove_shadows(visual)
		add_child(holder)
		_resources[cell] = {"node": holder, "source": source, "asset": asset, "available": available}

## A trunk has met the wall or the roof of a building.
func _tree_struck(at: Vector3, broken: bool) -> void:
	var place := Vector2(at.x, at.z)
	motion.tree_struck(at, broken)
	sounds.play_at("ram-hit" if broken else "tree-land", place)
	if broken:
		sounds.play_at("tree-fall", place, -5.0)
	var nearest: Dictionary = {}
	for cell: Vector2i in _occupied:
		var entity: Dictionary = _entities.get("buildings:" + str(_occupied[cell]), {})
		if not entity.is_empty() and Vector2(cell).distance_to(place) < 1.3 \
				and (nearest.is_empty() or Vector2(cell).distance_to(place) < float(nearest.gap)):
			nearest = {"gap": Vector2(cell).distance_to(place), "visual": entity.visual}
	if broken and not nearest.is_empty():
		_rattle(nearest.visual)

func _rattle(visual: Node3D) -> void:
	if visual.has_meta(&"shaking"):
		return
	visual.set_meta(&"shaking", true)
	var rest := visual.position
	var tween := visual.create_tween()
	for swing: float in [0.05, -0.04, 0.025, -0.012]:
		tween.tween_property(visual, "position", rest + Vector3(swing, 0.0, -swing * 0.6), 0.05)
	tween.tween_property(visual, "position", rest, 0.06)
	tween.tween_callback(visual.remove_meta.bind(&"shaking"))

func _wood_landed(at: Vector3, speed: float) -> void:
	motion.wood_landed(at, speed)
	sounds.play_at("tree-land", Vector2(at.x, at.z), clampf(speed * 2.0 - 14.0, -12.0, -3.0))

func _remove_resource(cell: Vector2i) -> void:
	var node: Node3D = _resources[cell].node
	node.hide()
	node.queue_free()
	_resources.erase(cell)

func _sync_entities(known_drops: Dictionary = _frame.get("drops", {}), at_once := false) -> void:
	var seen: Dictionary = {}
	var arrivals := 0
	_newcomers.clear()
	var drop_slots: Dictionary = {}
	for group: String in GROUPS:
		var records := _records(group)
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
			var resized_gate: bool = spec == "gate" and int(entity.get("gate_span", 1)) != Placement.gate_span(data)
			if not entity.is_empty() and (entity.spec != spec or resized_gate):
				if spec == "gate" and entity.spec in ["palisade", "stone_wall", "gate"]:
					previous_transform = entity.node.transform
				entity.node.hide()
				remove_child(entity.node)
				entity.node.queue_free()
				entity = {}
			var spawned := entity.is_empty()
			if spawned:
				if group in CROWD and not at_once and not _entities.has(key):
					if arrivals >= ARRIVALS_AT_ONCE:
						_newcomers.append([group, raw_id])
						continue
					arrivals += 1
					_admitted = true
				entity = _spawn_entity(group, id, data, spec, target, just_built)
				if entity.is_empty():
					continue
				if previous_transform is Transform3D:
					entity.node.transform = previous_transform
				_entities[key] = entity
			entity.owner = str(data.get("owner", ""))
			seen[key] = true
			if group == "drops":
				var bucket := target.snappedf(0.25)
				var index := int(drop_slots.get(bucket, 0))
				drop_slots[bucket] = index + 1
				var angle := float(index) * 2.39996
				var spot := target + Vector2(cos(angle), sin(angle)) * minf(0.58, float(index) * 0.21)
				# Finds lie on top of the snow, where they can be seen.
				entity.node.position = _ground(spot) + Vector3.UP * motion.drifts.depth_at(spot)
				if spawned and not known_drops.has(raw_id):
					motion.toss(entity.visual, entity.node, _drop_source(target, str(data.get("group", ""))))
			elif group == "sites":
				entity.node.position = _ground(target)
				var opened := bool(data.get("opened", false)) and fog.is_visible(Vector2i(target.round()))
				entity.site_label.modulate = Color("b1b7ae") if opened else Color("f0cf91")
			elif group == "places":
				entity.node.position = _surface(target)
				entity.site_label.modulate = Color("b1b7ae") if data.opened else Color("f0cf91")
			elif group in ACTORS:
				if entity.get("crowd", false) and not spawned and not at_once:
					# Whoever still waits from the last snapshot keeps the place in the queue.
					_late[key] = raw_id
				else:
					_late.erase(key)
					_update_actor_record(entity, data, target, spawned)
			elif group == "captives":
				entity.node.position = _ground(target)
			elif group == "strangers":
				entity.node.position = _ground(target)
				if data.healed and not entity.get("on_feet", false):
					entity.on_feet = true
					Motion.play(entity.animation, &"Idle", true, 0.0 if spawned else 0.6)
			elif group == "chests":
				entity.visual.set_open(data.opened, not spawned and not _reduced_motion)
			elif group == "camps":
				entity.node.position = _ground(_camp_fire_position(target, data))
			elif group in ["buildings", "settlements"]:
				var base: Vector3 = entity.node.position
				entity.node.position.y = _terrain.height_at(Vector2(base.x, base.z))
				_paint_clan(entity, id if group == "settlements" else entity.owner)
				if group != "buildings":
					continue
				_sync_building_state(entity, data)
				_weather_building(entity, data)
				var cell := Vector2i(target.round())
				if spec == "gate":
					var axis: String = data.gate_axis
					entity.node.rotation.y = 0.0 if axis == "x" else PI * 0.5
					entity.visual.set_approaches(_gate_lanes(cell, axis, entity.gate_span))
					entity.visual.set_open(Placement.gate_open(data), not _reduced_motion)
					_settle_bridges(entity, data)
					_settle_fence(entity, cell, [])
				elif Placement.is_fence(str(data.get("type", ""))):
					var connections := _fence_connections(cell)
					entity.node.rotation.y = _fence_yaw(connections, Placement.turns_of(data))
					if spec != "site":
						var stairs := WallLadder.direction(data)
						var outside := _outer_edge(entity.node, cell, entity.owner, stairs)
						if entity.visual.set_connections(connections, outside, stairs, (cell.x + cell.y) % 2 != 0):
							_renew_fade(entity)
						_settle_fence(entity, cell, connections)
				_sync_fort_attachments(entity, data)
	for key: String in _entities.keys():
		if not seen.has(key):
			if _entities[key].has("engine"):
				_wreck_engine(_entities[key])
			elif _entities[key].has("dying"):
				motion.fall(_entities[key])
			_entities[key].node.hide()
			_entities[key].node.queue_free()
			_entities.erase(key)
			_late.erase(key)
	_late_at_once = ceili(_late.size() / float(LATE_FRAMES))
	_update_building_selection()

## The crowd of a battle takes over a snapshot in small groups, so that no single frame carries the whole army.
func _update_late() -> void:
	for _index in mini(_late_at_once, _late.size()):
		var key: String = _late.keys()[0]
		var raw_id: Variant = _late[key]
		_late.erase(key)
		var data: Dictionary = _frame.get("bandits", {}).get(raw_id, {})
		if _entities.has(key) and not data.is_empty():
			_update_actor_record(_entities[key], data, _point(data), false)

## Moves a raider of the crowd. Out of the picture this happens only every few frames, in the picture only the clips wait.
func _move_crowd(entity: Dictionary, delta: float, planes: Array[Plane]) -> void:
	entity.waited = float(entity.get("waited", 0.0)) + delta
	entity.unmoved = float(entity.get("unmoved", 0.0)) + delta
	var turn := _frame_count + int(entity.turn)
	var seen := _is_seen(entity.node.position, planes)
	if seen or turn % HIDDEN_FRAMES == 0:
		_move_actor(entity, entity.unmoved)
		entity.unmoved = 0.0
	if turn % (CLIP_FRAMES if seen else HIDDEN_FRAMES) == 0:
		motion.slow_pace(entity, entity.waited)
		entity.waited = 0.0

func _is_seen(at: Vector3, planes: Array[Plane]) -> bool:
	for plane in planes:
		if plane.distance_to(at) > SEEN_MARGIN:
			return false
	return true

## Whoever did not find a place in the last snapshot comes into view one by one, so that an army does not stop the picture.
func _admit_newcomer() -> void:
	if _admitted:
		_admitted = false
		return
	while not _newcomers.is_empty():
		var entry: Array = _newcomers.pop_front()
		var group: String = entry[0]
		var id := str(entry[1])
		var data: Dictionary = _frame.get(group, {}).get(entry[1], {})
		if data.is_empty() or _entities.has(group + ":" + id):
			continue
		var target := _point(data)
		if not _entity_visible(group, id, data, target):
			continue
		var entity := _spawn_entity(group, id, data, _entity_spec(group, id, data), target, false)
		if entity.is_empty():
			continue
		_entities[group + ":" + id] = entity
		_update_actor_record(entity, data, target, true)
		return

func _is_gate_approach(cell: Vector2i) -> bool:
	return not _occupied.has(cell) and _world.is_walkable(cell)

func _gate_lanes(center: Vector2i, axis: String, span: int) -> Array[int]:
	var lanes: Array[int] = []
	var along := Vector2i.RIGHT if axis == "x" else Vector2i.UP
	var across := Placement.gate_across(axis)
	var outer := 1 if span > 1 else 0
	for lane in range(-outer, outer + 1):
		var tile := center + along * lane
		if _is_gate_approach(tile - across) and _is_gate_approach(tile + across):
			lanes.append(lane)
	return lanes

func _entity_visible(group: String, id: String, data: Dictionary, target: Vector2) -> bool:
	if group == "players" and id == _own_id:
		return true
	if float(data.get("health", data.get("hp", 100.0))) <= 0.0 and not data.has("fallen") and data.get("state", "") != "sit":
		return false
	var tile := Vector2i(target.round())
	if group == "sites" and (_occupied.has(tile) or not Sites.TITLES.has(str(data.get("kind", "")))):
		return false
	if group == "camps" and data.get("place", "") in ["shrine", "den"]:
		return false
	if not (fog.is_visible(tile) if group in Fog.MOVING_GROUPS else fog.is_explored(tile)):
		return false
	return target.distance_squared_to(_camera_center) <= float((_radius + 4) * (_radius + 4))

func _entity_spec(group: String, id: String, data: Dictionary) -> String:
	match group:
		"players": return "player"
		"npcs":
			if data.has("fighter"):
				return str(Clans.FIGHTERS[data.fighter].body)
			var role := str(data.get("role", ""))
			# The clothes of a craft are worn until the hero gives another duty.
			if role in ["", "idle"] and data.has("craft"):
				return str(Newcomers.CRAFTS[data.craft].body)
			return _models.resident_model(role)
		"bandits":
			if _is_named(data.get("variant", "")) or Engines.is_engine(data.get("variant", "")) or Warriors.is_special(data.get("variant", "")):
				return str(data.variant)
			return "commander" if data.get("variant", "") in ["leader", "enforcer", "chief"] else "rival"
		"animals": return str(data.get("species", "pig"))
		"buildings":
			if Placement.is_gate(data):
				return "gate"
			if data.has("sprung") and SPRUNG.has(data.type):
				return SPRUNG[data.type]
			return _models.building_model(str(data.get("type", "")), float(data.get("progress", 0.0)) >= 100.0)
		"drops":
			var item := str(data.get("item", ""))
			return "loot_death_backpack" if item == "death_backpack" else _models.item_model(item)
		"settlements": return "banner"
		"camps": return "campfire"
		"chests": return "fur_heap" if data.get("place", "") == "den" else "chest"
		"captives": return "worker" if not str(data.get("owner", "")).is_empty() else "captive_cage"
		"sites": return str(data.kind)
		"places": return PLACE_MODELS[data.kind]
		"strangers": return "merchant"
	return id

func _spawn_entity(group: String, id: String, data: Dictionary, spec: String, target: Vector2, just_built: bool) -> Dictionary:
	var siege := group == "bandits" and Engines.is_engine(spec)
	var humanoid := group in ["players", "npcs", "bandits"] and not siege
	var boss := group == "bandits" and _is_named(spec)
	var ambient: StringName = &"Ambient" if spec in ["campfire", "bonfire", "torch"] else &""
	var fence := group == "buildings" and Placement.is_fence(str(data.get("type", ""))) and spec in ["palisade", "stone_wall", "gate"]
	var trap := group == "buildings" and spec != "site" and Placement.is_trap(str(data.get("type", "")))
	var construct := just_built and not _reduced_motion and spec != "gate"
	var visual: Node3D
	if fence:
		visual = (GATE_SCENE if spec == "gate" else FENCE_SCENE).instantiate()
	elif group == "animals":
		visual = _models.animal_model(spec)
	elif group == "chests":
		visual = FurHeap.new() if spec == "fur_heap" else CampChest.new()
		visual.setup(_models.instantiate_model(spec))
	elif siege:
		visual = SiegeEngine.new()
		visual.setup(_models.instantiate_model(spec), spec, _reduced_motion)
	elif spec == "ballista":
		visual = Ballista.new()
		visual.setup(_models.instantiate_model(spec), _reduced_motion)
	else:
		visual = _models.instantiate_model(spec, humanoid or group in ["captives", "strangers"] or ambient != &"" or construct)
	if visual == null:
		return {}
	var holder := Node3D.new()
	holder.name = "%s_%s" % [group, id.validate_node_name()]
	holder.position = _ground(target)
	if group == "camps":
		holder.position = _ground(_camp_fire_position(target, data))
	var extent := Vector3(0.70, 1.48, 0.70)
	var site_label: Label3D
	holder.add_child(visual)
	if group == "bandits":
		RaidEquipment.dress(visual, spec)
	if group == "buildings":
		var footprint := Placement.size_of(data)
		var kind := str(data.get("type", ""))
		var height := 0.0 if spec == "site" else _building_height(kind, footprint)
		holder.position = _surface(target if spec == "gate" else _foundation(target, footprint))
		if trap:
			holder.rotation.y = Placement.building_yaw(Placement.turns_of(data))
		elif not fence:
			var turns := Placement.turns_of(data)
			var original_size := Placement.rotated_size(footprint, turns)
			_models.fit_model(visual, Vector2(original_size) * 0.97, height, false, _largest_model(kind, spec))
			holder.rotation.y = Placement.building_yaw(turns)
		extent = Vector3(footprint.x, height if height > 0.0 else maxf(0.52, Vector2(footprint).length() * 0.88), footprint.y)
		if spec == "gate" and Placement.gate_span(data) > 1:
			extent.y = WIDE_GATE_HEIGHT
			if data.gate_axis == "x":
				extent.z = 1.26
			else:
				extent.x = 1.26
		if spec == "site":
			extent.y = 0.43 * visual.scale.y
		elif trap:
			extent.y = TRAP_HEIGHT
	elif siege:
		extent = SiegeEngine.EXTENT[spec]
	elif humanoid:
		visual.scale = Avatar.visual_scale(data.get("appearance", {}) if group == "players" else {})
		extent = Vector3(0.58, Avatar.HERO_HEIGHT + 0.06, 0.58)
		if boss:
			var size := Elshibek.SIZE if spec == Elshibek.VARIANT else float(Bosses.BOSSES[spec].size)
			visual.scale *= size
			extent *= size
	elif group == "animals":
		visual.scale = Vector3.ONE * Models.ANIMAL_SCALE[spec]
		extent = Models.ANIMAL_EXTENT[spec]
	elif group == "sites":
		_models.fit_model(visual, Vector2.ONE * 2.1)
		visual.position.z -= 0.34
		site_label = _label(_site_title(spec), Color("f0cf91"), 20)
		site_label.name = "SiteTitle"
		site_label.position.y = 1.79
		holder.add_child(site_label)
	elif group == "places":
		_models.fit_model(visual, Vector2.ONE * PLACE_WIDTH)
		extent = Vector3(PLACE_WIDTH, 2.0, PLACE_WIDTH)
		site_label = _label(Places.text(data.kind, "title", _language), Color("f0cf91"), 32)
		site_label.name = "PlaceTitle"
		site_label.position.y = PLACE_NAME_HEIGHT
		holder.add_child(site_label)
	elif group == "camps" and data.has("village"):
		_models.fit_model(visual, Vector2.ONE * 0.88)
		site_label = _label(Village.text(Village.TITLE, _language), Color("f0cf91"), 32)
		site_label.name = "VillageTitle"
		site_label.position.y = PLACE_NAME_HEIGHT
		holder.add_child(site_label)
	elif group == "drops":
		_models.fit_model(visual, Vector2.ONE * (BACKPACK_WIDTH if spec == "loot_death_backpack" else 0.78 if str(data.get("item", "")) == "log" else 0.54))
		holder.rotation.y = _heading_for(Vector2i(target.round()))
		if spec == "loot_death_backpack":
			# The flap looks at the camera, a little to one side.
			holder.rotation.y = atan2(CAMERA_OFFSET.x, CAMERA_OFFSET.z) + (holder.rotation.y / TAU - 0.5) * 1.2
		else:
			_remove_shadows(visual)
	elif group == "chests":
		holder.rotation.y = _heading_for(Vector2i(target.round())) * 0.12
		extent = Vector3(0.74, 0.56, 0.46)
		_park_carts(holder, data.get("carts", []))
	elif group == "captives" and spec != "captive_cage":
		visual.scale = Avatar.visual_scale()
		extent = Vector3(0.58, Avatar.HERO_HEIGHT + 0.06, 0.58)
		Avatar.apply(visual, _resident_look(id), "", "captive")
	elif group == "strangers":
		visual.scale = Avatar.visual_scale()
		extent = Vector3(0.58, Avatar.HERO_HEIGHT + 0.06, 0.58)
		holder.rotation.y = _heading_for(Vector2i(target.round()))
		Avatar.apply(visual, _resident_look(id), "", "merchant")
	else:
		_models.fit_model(visual, Vector2.ONE * (1.1 if spec == "captive_cage" else 0.88))
		if spec == "captive_cage":
			var captive := _models.instantiate_model("worker", true)
			captive.scale = Avatar.visual_scale()
			holder.add_child(captive)
			Avatar.apply(captive, _resident_look(id), "", "captive")
			Motion.play(Motion.player_for(captive), &"Idle", true)
	var motion_visual := visual
	if fence and spec != "gate":
		motion_visual = visual.setup(_models, spec, FENCE_HEIGHT, construct)
	var animation := Motion.player_for(motion_visual)
	if humanoid and animation != null:
		# Keep all libraries installed before playback and transitions begin.
		# Raiders do not work, so none of their clips is played both once and in a loop.
		Motion.share_library(animation, &"", [] if group == "bandits" else WORK_CLIPS)
		if group in SWIMMERS:
			SwimMotion.install(visual, animation)
		SnowMotion.install(visual, animation)
	var fire: OmniLight3D
	if group == "camps" or (group == "buildings" and spec in ["campfire", "bonfire", "torch"]):
		fire = OmniLight3D.new()
		fire.position.y = 0.88 if spec == "torch" else 0.46
		fire.light_color = Color("ffad60")
		fire.light_energy = 0.65
		fire.omni_range = 5.0 if data.get("type") == "bonfire" else (2.2 if spec == "torch" else 3.2)
		fire.visible = _quality != "low"
		holder.add_child(fire)
		if _look != null:
			_look.kindle(fire, visual, TORCH_LIGHT if spec == "torch" else 1.0)
	# A new building without a clip rises out of the ground. Its flame and smoke belong where it comes to rest.
	var rest_y := visual.position.y
	if group == "strangers":
		# He lies on his back until somebody helps him.
		if Motion.play(animation, &"Death", false, 0.0):
			animation.seek(animation.current_animation_length, true)
	elif humanoid or group in ["animals", "captives"]:
		Motion.play(animation, &"Idle", true)
	elif construct:
		if Motion.play(animation, &"Construct", false, 0.0, 1.4):
			if ambient != &"":
				animation.animation_finished.connect(func(_clip: StringName) -> void: Motion.play(animation, ambient, true), CONNECT_ONE_SHOT)
		else:
			var top_y := motion_visual.position.y
			motion_visual.position.y -= 0.24
			create_tween().tween_property(motion_visual, "position:y", top_y, 0.24).set_trans(Tween.TRANS_SINE)
			Motion.play(animation, ambient, true)
	elif ambient != &"":
		Motion.play(animation, ambient, true)
	var nameplate: Label3D
	if group in ["players", "npcs", "bandits", "captives"] and (group != "players" or id != _own_id or _show_own_name):
		var hostile := group == "bandits"
		var text := _barbarian_name(str(data.get("variant", ""))) if hostile else Newcomers.full_name(data, _language)
		if data.has("fighter"):
			text = "%s · %s" % [text, Clans.fighter_title(data.fighter, _language)]
		if not text.is_empty():
			var tint := Color("f69c83") if hostile else Color("fff2d1")
			if boss:
				tint = BOSS_NAME
			nameplate = _label(text, Color("9be0db") if group == "players" else tint, 28 if group == "players" or boss else 21)
			nameplate.name = "ActorName"
			nameplate.position.y = PLAYER_NAME_HEIGHT if group == "players" else RESIDENT_NAME_HEIGHT
			if boss:
				nameplate.position.y = extent.y + BOSS_NAME_GAP
			elif siege:
				nameplate.position.y = SiegeEngine.NAME_HEIGHT[spec]
			holder.add_child(nameplate)
	add_child(holder)
	if spec == "gate":
		var span := Placement.gate_span(data)
		visual.setup(_models, WIDE_GATE_HEIGHT if span > 1 else FENCE_HEIGHT, span)
	var fade: BuildingFade
	if group == "buildings" and spec != "site" and (fence or BUILDING_HEIGHTS.has(data.get("type"))):
		fade = BuildingFade.new(_meshes(visual), not fence or spec == "gate")
	var entity := {"node": holder, "visual": visual, "rest_y": rest_y, "spec": spec, "id": id, "group": group, "look": "", "gate_span": Placement.gate_span(data),
		"target": target, "extent": extent, "animation": animation, "swing": false, "block": false, "crouch": false,
		"labor": &"", "carry": false, "health": float(data.get("health", data.get("hp", 100.0))), "fire": fire, "fade": fade,
		"owner": str(data.get("owner", "")), "nameplate": nameplate, "site_label": site_label,
		"motion_at": float(_frame.get("game_time", 0.0)), "running": false, "swimming": false, "move_hold": 0.0,
		"motion_speed": 0.0, "hurry": false, "has_aim": false, "prone": false, "snow_depth": 0.0, "snow_age": 0.0, "delay": FIGHTER_DELAY, "travel_from": holder.position, "travel_length": 0.0, "travel_elapsed": 0.0,
		"stand_name_height": nameplate.position.y if nameplate != null else PLAYER_NAME_HEIGHT}
	if trap:
		entity.trap = true
	if group == "camps" or (group == "buildings" and spec != "site" and not fence and not trap and not _is_deserted(data)):
		_hearths.furnish(entity)
		entity.lived_in = true
	if spec == "shieldman":
		entity.guard = true
	if siege:
		entity.engine = visual
		entity.held_item = ""
	if group in ACTORS:
		motion.install(entity)
		if group != "players":
			entity.trail = Trail.new()
			entity.trail.reset(target)
	return entity

## Nobody lights a hearth in a house of the Vale of Crows.
static func _is_deserted(data: Dictionary) -> bool:
	return data.has("old") and str(data.get("owner", "")).is_empty()

## An old building leans and is dark with moss and soot until somebody repairs it.
func _weather_building(entity: Dictionary, data: Dictionary) -> void:
	if not data.has("old") or entity.spec == "site":
		return
	if not entity.has("lived_in") and not _is_deserted(data) and not Placement.is_fence(str(data.get("type", ""))):
		_hearths.furnish(entity)
		entity.lived_in = true
	var whole := float(Sim.BUILDINGS[data.type].hit_points)
	var wear := snappedf(clampf(1.0 - float(data.get("hp", whole)) / whole, 0.0, 1.0), 0.1)
	if entity.get("wear", -1.0) == wear:
		return
	entity.wear = wear
	if _moss == null:
		_moss = StandardMaterial3D.new()
		_moss.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_moss.roughness = 1.0
		_moss.albedo_color = Color(0.09, 0.11, 0.05, MOSS)
	for mesh in _meshes(entity.visual):
		mesh.material_overlay = _moss if wear > 0.0 else null
	var turn := float(posmod(hash(entity.id), 7) - 3) / 3.0
	if not Placement.is_fence(data.type):
		entity.visual.rotation.z = LEAN * wear * (turn if turn != 0.0 else 0.6)

## The carts of a caravan stand beside its chest, each on its own piece of the ground.
func _park_carts(holder: Node3D, carts: Array) -> void:
	for index in carts.size():
		var cart := MeshInstance3D.new()
		cart.name = "Cart%d" % index
		cart.mesh = YardThings.mesh_of("cart")
		holder.add_child(cart)
		cart.transform = holder.transform.affine_inverse() * Transform3D(Basis(Vector3.UP, 0.5 + 2.3 * index), _ground(carts[index]))

## The leaders of the raids and Elshibek have their own look, and a name in large letters.
static func _is_named(variant: Variant) -> bool:
	return Bosses.is_boss(variant) or variant == Elshibek.VARIANT

func _barbarian_name(variant: String) -> String:
	if variant == Elshibek.VARIANT:
		return Elshibek.text(Elshibek.TITLE, _language)
	if Bosses.is_boss(variant):
		return Bosses.title(variant, _language)
	if Engines.is_engine(variant):
		return Engines.text(variant, "", _language)
	if Warriors.is_special(variant):
		return Warriors.text(variant, "", _language)
	match variant:
		"chief": return "Маршал Серых Плащей" if _language == "ru" else "Greycloak Marshal"
		"brute": return "Ломщик" if _language == "ru" else "Breaker"
	return "Серый Плащ" if _language == "ru" else "Greycloak"

## Flags of the settlement and cloth on its town hall and watchtowers take the color of the clan.
func _paint_clan(entity: Dictionary, owner: String) -> void:
	var clan := str(_frame.get("clans", {}).get(owner, ""))
	if entity.get("clan", "") == clan or entity.spec not in ["town_hall", "watchtower", "banner"]:
		return
	entity.clan = clan
	var parts := _meshes(entity.visual)
	var fade: BuildingFade = entity.get("fade")
	if fade != null:
		fade.update(false, 0.0, true)
	for visual in parts:
		Avatar.wear_livery(visual, clan, "base" if entity.spec == "banner" else "cloth")
	if fade != null:
		# Capture the dyed cloth so clearing an occlusion keeps the clan colours.
		entity.fade = BuildingFade.new(parts, true)
		entity.fade.update(entity.get("showing_occluded_actor", false), 0.0, true)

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

func _resident_look(id: String) -> Dictionary:
	var seed_value := id.hash()
	return {"build": posmod(seed_value, 81) + 10, "skin": posmod(seed_value >> 7, Character.SKIN_COLORS.size()),
		"hair_style": posmod(seed_value >> 11, Character.LOOSE_HAIR),
		"hair_color": posmod(seed_value >> 16, Character.NATURAL_HAIR)}

func _sync_fort_attachments(entity: Dictionary, data: Dictionary) -> void:
	var forts = Sim.Fortifications
	if not forts.supports(data) or float(data.progress) < 100.0:
		return
	var tier: int = forts.level(data)
	var armed := bool(data.get("mounted_ballista", false))
	var oil := bool(data.get("oil_cauldron", false))
	var ladder_side := WallLadder.direction(data)
	if ladder_side != Vector2i.ZERO or entity.has("fort_ladder_mesh"):
		_sync_wall_ladder(entity, _point(data), ladder_side, forts.deck_height(data))
	var reinforced: bool = data.get("type") in ["watchtower", "ballista"]
	if not reinforced and not armed and not oil and not entity.has("fort_additions"):
		return
	var tag := str(tier) + str(armed) + str(oil)
	if entity.get("fort_look", "") == tag:
		return
	entity.fort_look = tag
	if is_instance_valid(entity.get("fort_additions")):
		entity.fort_additions.queue_free()
	var trim := Node3D.new()
	entity.node.add_child(trim)
	entity.fort_additions = trim
	var height := float(entity.extent.y)
	if reinforced and tier > 1:
		for side in [-1.0, 1.0]:
			var high := height * (0.58 + (tier - 2) * 0.045)
			RaidEquipment._box(trim, Vector3(float(entity.extent.x) * 0.85, 0.045 + tier * 0.014, tier * 0.035),
				Vector3(0, high, float(entity.extent.z) * 0.47 * side), Color("534b3e").lightened(tier * 0.045))

	if oil:
		var cauldron := RaidEquipment.cauldron()
		cauldron.position = Vector3(0, height + 0.15, 0)
		trim.add_child(cauldron)
	if armed:
		var mounted := Ballista.new()
		mounted.setup(_models.instantiate_model("ballista"), _reduced_motion)
		trim.add_child(mounted)
		mounted.position.y = forts.deck_height(data)
		mounted.scale = Vector3.ONE * 0.62
		entity.mounted_ballista = mounted
	else:
		entity.erase("mounted_ballista")

func _sync_wall_ladder(entity: Dictionary, center: Vector2, side: Vector2i, deck: float) -> void:
	var ladder: Node3D = entity.get("fort_ladder_mesh")
	if side == Vector2i.ZERO:
		ladder.hide()
		ladder.queue_free()
		entity.erase("fort_ladder_mesh")
		return
	var bottom := _ground(center + Vector2(side)).y
	var rise := snappedf(_deck_y(WallLadder.landing(center, Vector2(side)), deck) - bottom, 0.01)
	if ladder == null or entity.get("fort_ladder_rise") != rise:
		if ladder != null:
			ladder.hide()
			ladder.queue_free()
		ladder = RaidEquipment.wall_ladder(rise)
		entity.node.add_child(ladder)
		ladder.top_level = true
		entity.fort_ladder_mesh = ladder
		entity.fort_ladder_rise = rise
	ladder.transform = Transform3D(Basis(Vector3.UP, atan2(side.x, side.y)), Vector3(center.x, bottom, center.y))

func _actor_warps(entity: Dictionary, data: Dictionary, target: Vector2) -> bool:
	return entity.is_empty() or target.distance_squared_to(entity.target) > ACTOR_WARP_DISTANCE_SQUARED \
		or int(data.get("respawns", 0)) > int(entity.get("respawns", 0))

func _update_actor_record(entity: Dictionary, data: Dictionary, target: Vector2, spawned: bool) -> void:
	entity.fort_height = float(data.get("fort_height", 0.0))
	var node: Node3D = entity.node
	var nameplate: Label3D = entity.nameplate
	if entity.group == "players" and is_instance_valid(nameplate):
		var level := Heroes.level(data)
		nameplate.text = str(data.get("name", "")) + (" · %d" % level if level > 1 else "")
	if entity.has("dying"):
		motion.fall(entity, _fallen_double(entity))
	var clothing := str(data.get("clothing", ""))
	var held := Sim.Items.base_item(str(data.get("held_item", data.get("tool", ""))))
	var player: bool = entity.group == "players"
	var native_props := not player and clothing.is_empty()
	var boss: bool = entity.group == "bandits" and _is_named(entity.spec)
	if not entity.has("engine") and (player or entity.group in ["npcs", "bandits"]):
		var role := "" if player else str(entity.spec)
		if entity.group == "npcs" and data.get("role") == "lumberjack":
			role = "lumberjack"
		elif entity.group == "bandits" and data.get("variant") in ["sentry", "enforcer"]:
			role = str(data.variant)
		elif entity.group == "bandits" and data.get("variant") == "brute":
			role = "enforcer"
		var appearance: Dictionary = data.get("appearance", {}) if player else data.get("appearance", BOSS_LOOK if boss else _resident_look(str(data.get("look", entity.id))))
		var livery := ""
		var gear: Dictionary = data.get("gear", {}) if player else {}
		if entity.group == "npcs" and data.get("role") == "guard":
			livery = str(_frame.get("clans", {}).get(entity.owner, ""))
		# Nothing else can change the look of a raider.
		var worn := role + clothing
		var key: String = entity.look if entity.group == "bandits" and entity.get("worn", "") == worn \
			else Avatar.appearance_key({"appearance": appearance, "clothing": clothing, "respawns": data.get("respawns", 0), "bare": data.get("bare", false), "gear": gear}, role) + livery
		entity.worn = worn
		if entity.look != key:
			Avatar.apply(entity.visual, appearance, clothing, role, native_props, player and Avatar.is_undressed(data), livery, gear)
			entity.look = key
			entity.dress = [appearance, clothing, player and Avatar.is_undressed(data), gear]
	entity.carry = int(data.get("carried", 0)) > 0
	var previous: Vector2 = entity.target
	var distance := previous.distance_to(target)
	var sample_at := float(_frame.get("game_time", 0.0))
	var climb: Dictionary = data.get("fort_climb", {})
	var ended_climb := climb.is_empty() and entity.has("fort_climb")
	if not climb.is_empty():
		if not entity.has("fort_climb") or entity.fort_climb.started_at != climb.started_at:
			entity.fort_climb_time = sample_at
			entity.fort_climb_heading = float(entity.heading)
			entity.erase("fort_climb_levels")
			entity.erase("fort_climb_slip")
		else:
			entity.fort_climb_time = maxf(float(entity.fort_climb_time), sample_at)
		entity.fort_climb = climb
	elif ended_climb:
		entity.erase("fort_climb")
		entity.erase("fort_climb_time")
		entity.erase("fort_climb_heading")
		entity.erase("fort_climb_levels")
		entity.erase("fort_climb_slip")
	var snap := spawned or ended_climb or _actor_warps(entity, data, target)
	entity.respawns = int(data.get("respawns", 0))
	if snap:
		node.position = _ground(target)
		entity.travel_length = 0.0
		entity.move_hold = 0.0
		entity.motion_speed = 0.0
		entity.motion_at = sample_at
		if entity.has("trail"):
			entity.trail.reset(target)
	elif entity.has("trail"):
		entity.trail.push(target)
	elif distance > 0.012:
		# Residents and wildlife make decisions less often than the network sends frames.
		var interval := clampf(sample_at - float(entity.motion_at), 0.10, 0.28)
		entity.motion_at = sample_at
		entity.motion_speed = distance / interval
		entity.move_hold = maxf(0.25, interval + 0.08)
		entity.travel_from = node.position
		entity.travel_length = interval
		entity.travel_elapsed = 0.0
		entity.running = bool(data.get("running", float(entity.motion_speed) > 3.75))
	if entity.group == "animals":
		entity.hurry = data.get("state") == "flee"
		if entity.spec == "bear":
			_play_bear(entity, data, sample_at)
	elif entity.group == "npcs":
		entity.hurry = data.get("job_status") == "seeking_shelter"
	entity.delay = FIGHTER_DELAY if entity.group != "npcs" or data.get("job_status") in ["defending", "recovering_guard"] else RESIDENT_DELAY
	var aim := Vector2(float(data.get("facing_x", 0.0)), float(data.get("facing_y", 0.0)))
	entity.has_aim = aim.length_squared() >= 0.01
	if not entity.has_aim and not entity.has("trail"):
		aim = target - previous
	motion.aim(entity, aim, snap)
	entity.target = target
	entity.swimming = player and bool(data.get("swimming", false))
	if player:
		entity.told_below = [Vector2i(target.round()), bool(data.get("below_deck", false))]
	var stage := str(data.get("snow", ""))
	if entity.group != "animals" and not entity.has("engine") and (snap or stage != str(entity.get("snow_stage", ""))):
		entity.snow_stage = stage
		entity.snow_age = 0.0
		entity.prone = stage in Drifts.PRONE
		if stage != Drifts.CRAWL or snap:
			motion.forget_fall(entity)
		if stage == Drifts.FALL and data.has("fallen") and not snap:
			motion.knock_down(entity)
		var hands := Avatar.held_node(entity.visual)
		if entity.group == "npcs" and hands != null:
			hands.put_away = entity.prone
	entity.lifting = player and data.has("lifting")
	if entity.lifting and distance <= 0.012:
		var friend: Dictionary = _frame.get("fallen", {}).get(data.lifting, {})
		if not friend.is_empty():
			motion.aim(entity, _point(friend) - target)
	var swinging := bool(data.get("swing", float(data.get("swing_until", 0.0)) > float(_frame.get("game_time", 0.0))))
	var health := float(data.get("health", data.get("hp", entity.health)))
	_update_combat_health(entity, data, health, sample_at, swinging and not entity.has("engine"))
	var animation: AnimationPlayer = entity.animation
	if snap and not spawned and is_instance_valid(animation):
		animation.stop()
	if player and (snap or entity.swimming):
		entity.erase("shore_swing")
	var can_swing: bool = climb.is_empty() and not entity.swimming and not entity.prone and (not player or not snap or spawned)
	entity.casting = data.has("cast")
	entity.shielded = bool(data.get("blocked", false))
	if entity.has("engine"):
		if swinging and not bool(entity.swing) and not spawned:
			entity.engine.strike()
		if health < float(entity.health):
			entity.engine.hurt()
	if boss:
		_play_cast(entity, data, sample_at)
	var aiming: bool = data.has("aim") and not entity.prone
	if entity.group == "bandits" and Warriors.is_special(entity.spec):
		_play_aim(entity, data, aiming)
	var loosing: bool = entity.get("aiming", false) and swinging and not bool(entity.swing)
	entity.aiming = aiming
	if loosing:
		# The clip already runs since the aim began. Now it finishes at full speed.
		if is_instance_valid(animation):
			animation.speed_scale = 1.6 / animation.get_playing_speed() * animation.speed_scale if animation.get_playing_speed() > 0.0 else 1.0
	elif can_swing and swinging and (snap or not bool(entity.swing)):
		if is_instance_valid(animation):
			var clip: StringName = SWING_CLIPS.get(held, &"Attack")
			if player and entity.get("swim_pose", false):
				# Keep the accepted action until the rendered player and their weapon reach the bank.
				entity.shore_swing = clip
			else:
				_play_actor_swing(animation, clip)
	elif stage == Drifts.CRAWL and entity.group == "bandits" and swinging and not bool(entity.swing):
		if is_instance_valid(animation):
			animation.speed_scale = 1.0
			Motion.play(animation, SnowMotion.STRIKE, false, 0.06, 1.0, true)
	elif entity.shielded and health < float(entity.health):
		_ring_shield(entity)
	elif health < float(entity.health) and not entity.has("spin") and not motion.has_pending_hit(entity):
		motion.play_hit(entity)
	entity.swing = swinging
	entity.health = health
	if player:
		_observe_hero(entity, data, target, spawned)
	entity.block = bool(data.get("block", false))
	entity.crouch = bool(data.get("crouch", false))
	var work: Variant = data.get("working", "")
	entity.labor = &""
	if (work is String and not work.is_empty()) or bool(data.get("building_work", false)):
		entity.labor = &"Build"
	elif data.get("state") == "chop":
		entity.labor = &"Chop"
	elif data.get("state") == "sleep":
		entity.labor = &"Sleep"
	elif work is bool and work:
		entity.labor = SWING_CLIPS.get(held, &"Idle")
	if data.has("digging"):
		entity.labor = SnowMotion.DIG
		motion.aim(entity, Vector2(data.digging.cell) - target)
	elif data.has("river_work"):
		entity.labor = &"Build"
		motion.aim(entity, data.river_work.at - target)
	elif entity.labor != &"" and distance <= 0.012:
		_face_work(entity, target)
	if entity.group == "bandits" and data.get("state", "") == "sit":
		entity.labor = SnowMotion.SIT
	elif entity.group == "npcs" and data.get("job_status") == Routine.AT_FIRE:
		entity.labor = FiresideTalk.clip_of(entity.id, float(_frame.get("game_time", 0.0)))
	var hand := "hammer" if entity.labor == &"Build" else ("" if entity.lifting or entity.labor in SnowMotion.SEATED else held)
	entity.held_item = hand
	if player:
		Avatar.set_held_item(entity.visual, "" if not climb.is_empty() or entity.get("swim_pose", false) or entity.prone else hand)
	elif entity.look != "" and (not native_props or data.has("fighter") or boss):
		Avatar.set_held_item(entity.visual, hand)
	if snap:
		_move_actor(entity, 0.0, true)

# The bow is drawn and the torch swung back while the server counts down, so the clip ends in step with the shot.
func _play_aim(entity: Dictionary, data: Dictionary, aiming: bool) -> void:
	var animation: AnimationPlayer = entity.animation
	if not aiming or entity.get("aiming", false) or not is_instance_valid(animation):
		return
	animation.speed_scale = 1.0
	var bow: bool = entity.spec == "bowman"
	Motion.play(animation, &"Shoot" if bow else &"Attack", false, 0.10, (BOW_LOOSED if bow else TORCH_LOOSED) / maxf(0.1, float(data.aim)), true)

func _ring_shield(entity: Dictionary) -> void:
	if _reduced_motion:
		return
	var node: Node3D = entity.node
	motion.ground_fx.puff(&"spark", node.position + Vector3.UP * 0.6 + node.basis.z * 0.3, 5, Color("ffd9a0"), 0.10)

func _is_somebody_at(point: Vector2) -> bool:
	for entity: Dictionary in _entities.values():
		if entity.group in ["players", "npcs"] and Vector2(entity.target).distance_to(point) <= Warriors.HIT_RADIUS:
			return true
	return false

# Skills and new levels of every visible hero. What happened before the hero came into view is over.
func _observe_hero(entity: Dictionary, data: Dictionary, target: Vector2, spawned: bool) -> void:
	var level := Heroes.level(data)
	var grown := not spawned and level > int(entity.get("level", level))
	entity.level = level
	var skill: Dictionary = data.get("skill", {})
	var used := not spawned and not skill.is_empty() and float(skill.at) > float(entity.get("skill_at", -1.0))
	entity.skill_at = float(skill.get("at", -1.0))
	var fx := motion.ground_fx
	var base := _ground(target)
	var lively := _quality != "low" and not _reduced_motion
	if grown:
		_boss_marks.flash(target, 1.7, Color("ffcf5a"), 0.85)
		if lively:
			for step in 18:
				var out := Vector2.from_angle(TAU * step / 18.0)
				fx.puff(&"leaf", base + Vector3(out.x * 0.5, 0.15, out.y * 0.5), 2, Color("ffd873"), 0.1, Vector3(0.0, 1.3, 0.0))
	if not used:
		return
	var animation: AnimationPlayer = entity.animation
	match str(skill.id):
		"dash":
			if entity.has("trail"):
				entity.trail.surge()
			if lively:
				fx.puff(&"dust", _ground(Vector2(entity.node.position.x, entity.node.position.z)) + Vector3.UP * 0.08, 14, Color("a89a80c8"), 0.25)
		"whirl":
			_boss_marks.flash(target, float(Heroes.SKILLS.whirl.radius), Color("e9dcc0"), 0.6)
			_spin(entity)
			if lively:
				for step in 14:
					var out := Vector2.from_angle(TAU * step / 14.0)
					fx.puff(&"dust", _ground(target + out * 1.3) + Vector3.UP * 0.08, 2, Color("a89a80b8"), 0.15, Vector3(out.x, 0.1, out.y))
		"rally":
			_boss_marks.flash(target, float(Heroes.SKILLS.rally.radius), Color("ffc94d"), 0.6)
			if is_instance_valid(animation) and not entity.prone:
				animation.speed_scale = 1.0
				Motion.play(animation, Bosses.CAST_CLIPS.howl, false, 0.1, 1.5, true)

# The engine breaks into its parts. One that was left behind out of sight just disappears.
func _wreck_engine(entity: Dictionary) -> void:
	if not entity.has("dying") or _reduced_motion:
		return
	var engine: SiegeEngine = entity.engine
	var place: Transform3D = engine.global_transform
	engine.get_parent().remove_child(engine)
	add_child(engine)
	engine.global_transform = place
	engine.collapse(_ground)
	for step in 4 if _quality == "low" else 12:
		var out := Vector2.from_angle(TAU * step / 12.0)
		motion.ground_fx.puff(&"dust", place.origin + Vector3(out.x * 0.4, 0.15, out.y * 0.4), 2, Color("8f8068c0"), 0.2, Vector3(out.x, 0.5, out.y))

func _spin(entity: Dictionary) -> void:
	var visual: Node3D = entity.visual
	if _reduced_motion or entity.has("spin"):
		return
	entity.spin = true
	var turn := visual.create_tween()
	turn.tween_property(visual, "rotation:y", TAU, 0.42).from(0.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	turn.tween_callback(func() -> void:
		visual.rotation.y = 0.0
		entity.erase("spin"))

# A leader winds up in step with the mark on the ground, even for a player who has just come into view.
func _play_cast(entity: Dictionary, data: Dictionary, now: float) -> void:
	var cast: Dictionary = data.get("cast", {})
	var at := float(cast.get("at", 0.0))
	if cast.is_empty() or float(entity.get("cast_at", -1.0)) == at:
		return
	entity.cast_at = at
	var animation: AnimationPlayer = entity.animation
	if not is_instance_valid(animation):
		return
	animation.speed_scale = 1.0
	if Motion.play(animation, Bosses.CAST_CLIPS.get(cast.move, &"Attack"), false, 0.1, 1.0, true):
		animation.seek(clampf(float(cast.wind) - (at - now), 0.0, float(cast.wind)), true)

func _play_bear(entity: Dictionary, data: Dictionary, now: float) -> void:
	var state := str(data.get("state", ""))
	if state == "rise" and entity.get("bear_state", "") != "rise" and is_instance_valid(entity.animation):
		entity.animation.speed_scale = 1.0
		Motion.play(entity.animation, &"Howl", false, 0.15, 1.0, true)
	entity.bear_state = state
	_play_cast(entity, data, now)

func _observe_casts(snapshot: Dictionary) -> void:
	var casts := {}
	for id: String in snapshot.get("animals", {}):
		if snapshot.animals[id].has("cast") and _entities.has("animals:" + id):
			casts[id] = snapshot.animals[id].cast
	for id: String in snapshot.get("bandits", {}):
		var bandit: Dictionary = snapshot.bandits[id]
		if bandit.has("cast") and _entities.has("bandits:" + id):
			casts[id] = bandit.cast
		var entity: Dictionary = _entities.get("bandits:" + id, {})
		if entity.is_empty():
			continue
		var ladder: Dictionary = snapshot.get("raid", {}).get("ladders", {}).get(bandit.get("climb_wall", ""), {})
		if ladder.is_empty():
			entity.erase("raid_climb")
		else:
			entity.raid_climb = {
				"from": Vector2(float(ladder.x), float(ladder.y)), "to": Vector2(float(ladder.in_x), float(ladder.in_y)),
				"phase": clampf(1.0 - (float(bandit.climb_until) - float(snapshot.get("game_time", 0.0))) / 1.6, 0.0, 1.0),
			}
		var angry := bool(bandit.get("frenzy", false))
		if angry and _quality != "low" and not _reduced_motion:
			motion.ground_fx.puff(&"leaf", entity.node.position + Vector3.UP * 0.5, 1, Color("ff5a2c"), 0.2)
		if angry != entity.get("angry", false) and is_instance_valid(entity.nameplate):
			entity.angry = angry
			entity.nameplate.modulate = Color("ff4b35") if angry else (BOSS_NAME if _is_named(entity.spec) else Color("f69c83"))
	raid_mist = bool(snapshot.get("raid", {}).get("mist", false))
	_observe_ladders(snapshot.get("raid", {}).get("ladders", {}))
	# Stones are known to everybody, even when their catapult is too far away to be seen.
	var stones: Array = snapshot.get("raid", {}).get("stones", [])
	for stone: Dictionary in stones:
		casts[str(stone.id)] = stone
	_siege_stones.observe(stones, float(snapshot.get("game_time", 0.0)))
	var missiles: Array = snapshot.get("raid", {}).get("missiles", [])
	_missiles.observe(missiles, float(snapshot.get("game_time", 0.0)))
	for missile: Dictionary in missiles:
		if missile.kind == "bolt":
			var ballista: Dictionary = _entities.get("buildings:" + str(missile.id).get_slice("@", 0), {})
			var direction := Vector2(missile.to[0] - missile.from[0], missile.to[1] - missile.from[1])
			if is_instance_valid(ballista.get("mounted_ballista")):
				ballista.mounted_ballista.shoot(str(missile.id), direction)
			elif ballista.get("spec", "") == "ballista":
				ballista.visual.shoot(str(missile.id), direction)
	_shrines.observe(snapshot.get("shrines", {}), snapshot.get("camps", {}), fog.is_explored, fog.is_visible)
	_boss_marks.observe(casts, float(snapshot.get("game_time", 0.0)))

func _observe_ladders(ladders: Dictionary) -> void:
	var visible_ladders := {}
	for wall: String in ladders:
		var ladder: Dictionary = ladders[wall]
		var at := Vector2(float(ladder.x), float(ladder.y))
		if not fog.is_visible(Vector2i(at.round())) or at.distance_squared_to(_camera_center) > float((_radius + 4) * (_radius + 4)):
			continue
		visible_ladders[wall] = true
		if _raid_ladders.has(wall):
			continue
		var stand := Node3D.new()
		var end := Vector2(float(ladder.in_x), float(ladder.in_y))
		var rise := _deck_y((at + end) * 0.5, FENCE_HEIGHT + Rampart.PARAPET) - _ground(at).y
		var reach := 1.0 - WallLadder.HALF_WIDTH
		var rungs := RaidEquipment.ladder(Vector2(reach, rise).length())
		stand.add_child(rungs)
		rungs.rotation.x = -atan2(reach, rise)
		add_child(stand)
		stand.position = _ground(at)
		stand.look_at(stand.position + Vector3(end.x - at.x, 0.0, end.y - at.y))
		_raid_ladders[wall] = stand
	for wall: String in _raid_ladders.keys():
		if not visible_ladders.has(wall):
			_raid_ladders[wall].queue_free()
			_raid_ladders.erase(wall)

func _shake(strength: float, at: Vector2) -> void:
	if not _reduced_motion:
		_tremor = maxf(_tremor, strength * clampf(1.0 - at.distance_to(_camera_center) / 14.0, 0.0, 1.0))

# Snapshots have no aim for residents at work, so turn them toward the nearest thing they can be working on.
func _face_work(entity: Dictionary, target: Vector2) -> void:
	var cells: Dictionary = _occupied if entity.labor == &"Build" else _resources
	var origin := Vector2i(target.round())
	var best := 5.0
	var work := Vector2.INF
	for y in range(-2, 3):
		for x in range(-2, 3):
			var cell := origin + Vector2i(x, y)
			var distance := target.distance_squared_to(Vector2(cell))
			if distance < 0.04 or distance >= best or not cells.has(cell):
				continue
			if entity.labor != &"Build" and _resources[cell].source not in TALL_SOURCES:
				continue
			best = distance
			work = Vector2(cell)
	if work != Vector2.INF:
		motion.aim(entity, work - target)

# A defeated player keeps the model for the respawn, so the body on the ground is a copy.
func _fallen_double(entity: Dictionary) -> Node3D:
	var dress: Array = entity.get("dress", [{}, "", false, {}])
	var double := _models.instantiate_model("player", true)
	double.scale = entity.visual.scale
	Avatar.apply(double, dress[0], dress[1], "", false, dress[2], "", dress[3])
	if entity.prone:
		# A hero who was not helped in time dies lying.
		var animation := Motion.player_for(double)
		SnowMotion.install(double, animation)
		if Motion.play(animation, SnowMotion.REST, true, 0.0):
			animation.advance(0.0)
	return double

# New items fly out of whoever dropped them. Loot and items without a nearby source fall from chest height.
func _drop_source(target: Vector2, loot_from: String) -> Vector3:
	var from := _nearest_swinger(target) if loot_from.is_empty() else target
	if from == Vector2.INF or from.distance_squared_to(target) > 4.0:
		from = target
	return _ground(from) + Vector3.UP * 0.62

func _play_actor_swing(animation: AnimationPlayer, clip: StringName) -> bool:
	animation.speed_scale = 1.0
	return Motion.play(animation, clip, false, 0.04, 2.15, true)

func _update_combat_health(entity: Dictionary, data: Dictionary, health: float, time: float, swinging: bool) -> void:
	# Guards and bandits can fight each other without a player-issued attack.
	if entity.group != "players" and (swinging or health < float(entity.health)):
		entity.observed_combat_until = time + Sim.COMBAT_DISPLAY_TIME
	var expires := maxf(float(data.get("combat_until", 0.0)), float(entity.get("observed_combat_until", 0.0)))
	var bar: Sprite3D = entity.get("combat_bar")
	if health <= 0.0 or expires <= time:
		if is_instance_valid(bar):
			bar.hide()
		return
	var value: Label3D
	if not is_instance_valid(bar):
		bar = Sprite3D.new()
		bar.name = "CombatHealth"
		bar.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		bar.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		bar.no_depth_test = true
		value = _label("", Color("fff2d1"), 19)
		value.offset.y = 14.0
		value.no_depth_test = true
		bar.add_child(value)
		entity.node.add_child(bar)
		entity.combat_bar = bar
		entity.combat_value = value
	else:
		value = entity.combat_value
	var maximum := maxf(1.0, float(data.get("max_health", data.get("max_hp", 100.0))))
	var fill := clampi(roundi((HEALTH_BAR_WIDTH - 4) * health / maximum), 1, HEALTH_BAR_WIDTH - 4)
	if not _health_textures.has(fill):
		var image := Image.create_empty(HEALTH_BAR_WIDTH, 8, false, Image.FORMAT_RGBA8)
		image.fill(Color("201915"))
		image.fill_rect(Rect2i(2, 2, HEALTH_BAR_WIDTH - 4, 4), Color("543c31"))
		image.fill_rect(Rect2i(2, 2, fill, 4), Color("e88267"))
		_health_textures[fill] = ImageTexture.create_from_image(image)
	bar.texture = _health_textures[fill]
	value.text = "%s / %s" % [String.num(health, 1).trim_suffix(".0"), String.num(maximum, 1).trim_suffix(".0")]
	bar.show()
	_move_combat_health(entity)

func _move_combat_health(entity: Dictionary) -> void:
	var bar: Sprite3D = entity.get("combat_bar")
	if not is_instance_valid(bar) or not bar.visible:
		return
	var nameplate: Label3D = entity.nameplate
	if is_instance_valid(nameplate):
		bar.position.y = nameplate.position.y + 0.34
	elif entity.group == "animals":
		bar.position.y = entity.extent.y + 0.20
	else:
		bar.position.y = float(entity.get("name_height", PLAYER_NAME_HEIGHT)) + 0.34
	bar.pixel_size = camera.size * 0.00095
	entity.combat_value.pixel_size = bar.pixel_size

func _move_actor(entity: Dictionary, delta: float, snap_pose := false) -> void:
	var node: Node3D = entity.node
	var nameplate: Label3D = entity.nameplate
	if entity.group == "players" and is_instance_valid(nameplate):
		nameplate.pixel_size = camera.size * 0.00063
	if entity.has("fort_climb"):
		_move_ladder_climber(entity, delta)
		return
	entity.move_hold = maxf(0.0, float(entity.move_hold) - delta)
	var point := Vector2(node.position.x, node.position.z)
	var trail: Trail = entity.get("trail")
	if trail != null:
		if delta > 0.0:
			point = trail.advance(point, delta, entity.delay)
		entity.motion_speed = trail.pace
		# A gap between the thresholds keeps the gait from switching back and forth.
		entity.running = bool(entity.hurry) or (not entity.carry and trail.pace > (RUN_PACE - 0.5 if entity.running else RUN_PACE))
		if trail.moving() and not (entity.has_aim and (entity.swing or entity.group == "animals" or (entity.group == "players" and entity.block))):
			motion.aim(entity, trail.direction)
	elif float(entity.travel_length) > 0.0:
		entity.travel_elapsed = minf(float(entity.travel_elapsed) + delta, float(entity.travel_length))
		var origin: Vector3 = entity.travel_from
		point = Vector2(origin.x, origin.z).lerp(entity.target, float(entity.travel_elapsed) / float(entity.travel_length))
	var below := _is_below_deck(entity, point)
	var fort_height := float(entity.get("fort_height", 0.0))
	node.position = Vector3(point.x, _deck_y(point, fort_height), point.y) if fort_height > 0.0 else (_floor(point) if below else _ground(point))
	var climb: Dictionary = entity.get("raid_climb", {})
	if not climb.is_empty():
		climb.phase = minf(1.0, float(climb.phase) + delta / 1.6)
		var crossing: Vector2 = climb.from.lerp(climb.to, float(climb.phase))
		var top := _deck_y((climb.from + climb.to) * 0.5, FENCE_HEIGHT + Rampart.PARAPET)
		var ramp := (1.0 - WallLadder.HALF_WIDTH) * 0.5
		var height := clampf(minf(climb.phase, 1.0 - climb.phase) / ramp, 0.0, 1.0)
		node.position = Vector3(crossing.x, lerpf(_ground(crossing).y, top, height), crossing.y)
		motion.aim(entity, climb.to - climb.from)
		if is_instance_valid(entity.animation):
			if not Motion.play(entity.animation, &"Climb", true, 0.10):
				Motion.play(entity.animation, &"Walk", true, 0.10)
		return
	var moving := trail.moving() if trail != null else float(entity.move_hold) > 0.0
	var animation: AnimationPlayer = entity.animation
	var swim_pose := false
	if entity.group in SWIMMERS:
		# The snapshot's swim flag controls actions. The pose follows the rendered avatar at the waterline.
		swim_pose = is_equal_approx(node.position.y, World.WATER_SURFACE_Y) \
			and motion.ice.is_open_water_at(Vector2i(point.round()), below)
		if swim_pose:
			entity.bathed = true
		entity.swim_pose = swim_pose
		_stand_in_puddle(entity, point, delta, snap_pose)
		if not entity.has("engine") and (entity.group == "players" or entity.has("bathed")):
			_update_swimming_pose(entity, swim_pose, moving, delta, snap_pose)
		if not entity.has("engine"):
			Avatar.set_held_item(entity.visual, "" if swim_pose or entity.prone else entity.held_item)
	_move_combat_health(entity)
	motion.animate(entity, delta, _entities.get("players:" + _own_id, {}), _entities)
	if entity.group != "animals":
		_update_snow_pose(entity, delta, snap_pose)
	if not is_instance_valid(animation):
		return
	var blend := 0.0 if snap_pose else 0.12
	if swim_pose:
		animation.speed_scale = 1.0
		if Motion.play(animation, SwimMotion.SWIM if moving else SwimMotion.TREAD, true, 0.0 if snap_pose else 0.18):
			return
	elif _play_in_snow(entity, moving, 0.0 if snap_pose else 0.14):
		return
	elif entity.has("shore_swing"):
		var shore_swing: StringName = entity.shore_swing
		entity.erase("shore_swing")
		if _play_actor_swing(animation, shore_swing):
			return
	if (animation.is_playing() and animation.current_animation in ACTION_CLIPS
			and animation.get_animation(animation.current_animation).loop_mode == Animation.LOOP_NONE):
		return
	if entity.get("lifting", false) and not moving:
		animation.speed_scale = 1.0
		if Motion.play(animation, SnowMotion.TEND, true, maxf(blend, 0.25)):
			return
	var clip := &"Idle"
	if entity.block or (entity.get("guard", false) and not moving):
		clip = &"Block"
	elif moving:
		clip = motion.step_clip(entity)
	elif entity.labor != &"":
		clip = entity.labor
	# A wolf that leaps back from its prey keeps facing it.
	var backwards: bool = moving and trail != null and entity.group == "animals" and entity.has_aim \
			and trail.direction.dot(Vector2(sin(entity.heading), cos(entity.heading))) < -0.3
	if backwards:
		clip = &"Walk"
	animation.speed_scale = motion.gait(entity, clip, float(entity.motion_speed)) if moving else (float(entity.tempo) if clip == &"Idle" else 1.0)
	if backwards:
		animation.speed_scale *= -1.0
	if not snap_pose and (clip in SnowMotion.SEATED or animation.current_animation in SnowMotion.SEATED) and clip != animation.current_animation:
		# He lets himself down and gets up without haste.
		blend = 0.55
	if not Motion.play(animation, clip, true, blend):
		Motion.play(animation, &"Walk" if moving else &"Idle", true, blend)

func _move_ladder_climber(entity: Dictionary, delta: float) -> void:
	var climb: Dictionary = entity.fort_climb
	entity.fort_climb_time = float(entity.fort_climb_time) + delta
	var share := WallLadder.progress(climb, entity.fort_climb_time)
	var center := WallLadder.point(climb, "center_x", "center_y")
	var foot := WallLadder.point(climb, "foot_x", "foot_y")
	var bottom := _ground(foot).y
	var deck := _deck_y(WallLadder.landing(center, foot - center), climb.height)
	var rise := deck - bottom
	var sample := WallLadder.sample(climb, share)
	var down := bool(climb.down)
	var phase := 1.0 - share if down else share
	var began := WallLadder.point(climb, "start_x", "start_y")
	# Heights of the approach, the first step, the top step and the place on the deck.
	var levels := PackedFloat32Array([_ground(WallLadder.exit_point(center, foot) if down else began).y, bottom, deck,
		_deck_y(began if down else center, climb.height)])
	var y := _climb_height(levels, phase, sample.y)
	var before: PackedFloat32Array = entity.get("fort_climb_levels", levels)
	# The land around a new building is shaped on a worker thread. If it arrives now, the hero follows the wall without a jerk.
	entity.fort_climb_slip = move_toward(float(entity.get("fort_climb_slip", 0.0)) + _climb_height(before, phase, sample.y) - y,
		0.0, CLIMB_SETTLE_SPEED * delta)
	entity.fort_climb_levels = levels
	var node: Node3D = entity.node
	node.position = Vector3(sample.x, y + float(entity.fort_climb_slip), sample.z)
	LadderMotion.walk(entity, climb, share, rise)
	_move_combat_health(entity)

static func _climb_height(levels: PackedFloat32Array, phase: float, share: float) -> float:
	if phase < WallLadder.MOUNT_PHASE:
		return lerpf(levels[0], levels[1], smoothstep(0.0, WallLadder.MOUNT_PHASE, phase))
	if phase > WallLadder.DISMOUNT_PHASE:
		return lerpf(levels[2], levels[3], smoothstep(WallLadder.DISMOUNT_PHASE, 1.0, phase))
	return lerpf(levels[1], levels[2], share)

## The feet go down to the bottom of a puddle, a little at a time where its edge is steep.
func _stand_in_puddle(entity: Dictionary, point: Vector2, delta: float, snap_pose: bool) -> void:
	var node: Node3D = entity.node
	entity.wading = motion.ice.is_open_puddle_at(Vector2i(point.round()), entity.get("below", false))
	var sink := 0.0
	if not entity.swim_pose and not entity.prone and (entity.wading or _by_puddle(point)):
		sink = maxf(0.0, _terrain.height_at(point) - _terrain.bed_at(point))
	var weight := 1.0 if snap_pose or _reduced_motion else 1.0 - exp(-12.0 * delta)
	entity.sink = lerpf(float(entity.get("sink", 0.0)), sink, weight)
	if entity.sink > 0.001:
		node.position.y -= entity.sink

func _footing(point: Vector2) -> Vector3:
	var place := _ground(point)
	if _by_puddle(point):
		place.y = minf(place.y, _terrain.bed_at(point))
	return place

# The water reaches a little into the cells around the puddle.
func _by_puddle(point: Vector2) -> bool:
	var cell := Vector2i(point.round())
	if _lowered.has(cell) or not _world.is_by_puddle(cell):
		return false
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if motion.ice.is_open_puddle(cell + Vector2i(dx, dy)):
				return true
	return false

func _update_swimming_pose(entity: Dictionary, swimming: bool, moving: bool, delta: float, snap_pose: bool) -> void:
	var visual: Node3D = entity.visual
	var tilt := 0.0
	var height := 0.0
	if swimming:
		tilt = SWIM_TILT if moving else 0.14
		height = -0.178 if moving else -0.655
		var animation: AnimationPlayer = entity.animation
		if not _reduced_motion and is_instance_valid(animation) and animation.is_playing() and animation.current_animation_length > 0.0:
			# Every pull lifts the body a little.
			height += 0.014 * sin(2.0 * TAU * animation.current_animation_position / animation.current_animation_length)
	var weight := 1.0 if snap_pose or _reduced_motion else 1.0 - exp(-6.5 * delta)
	visual.rotation.x = lerpf(visual.rotation.x, tilt, weight)
	visual.position.y = lerpf(visual.position.y, height, weight)
	# The body turns around its middle, not around the feet, so it does not jump ahead of its place.
	visual.position.z = -SWIM_MIDDLE * sin(visual.rotation.x)
	var name_height := lerpf(float(entity.get("name_height", PLAYER_NAME_HEIGHT)),
		SWIM_NAME_HEIGHT if swimming else float(entity.stand_name_height) - (CROUCH_DROP if entity.crouch else 0.0), weight)
	entity.name_height = name_height
	var nameplate: Label3D = entity.nameplate
	if is_instance_valid(nameplate):
		nameplate.position.y = name_height
	# Raiders lie in the snow by other rules, so their pose is left alone once they stand again.
	if entity.group != "players" and not swimming and absf(visual.rotation.x) < 0.01 and absf(visual.position.y) < 0.01:
		visual.rotation.x = 0.0
		visual.position.y = 0.0
		entity.erase("bathed")

# The fall and the rise follow the clock of their stage, so the body lands in step with the clip.
func _update_snow_pose(entity: Dictionary, delta: float, snap_pose: bool) -> void:
	var before := float(entity.snow_age)
	entity.snow_age = before + delta
	var visual: Node3D = entity.visual
	if not entity.prone:
		# The swimming pose does this for players.
		if entity.group != "players" and entity.has("snow_lift"):
			visual.rotation.x = 0.0
			visual.position.y = 0.0
			entity.erase("snow_lift")
			entity.erase("snow_pitch")
			if is_instance_valid(entity.nameplate):
				entity.nameplate.position.y = entity.stand_name_height
		return
	var node: Node3D = entity.node
	var stage: String = entity.snow_stage
	var share := SnowMotion.prone_share(stage, entity.snow_age)
	if _reduced_motion:
		share = 0.0 if stage in [Drifts.RISE, Drifts.WAKE] else 1.0
	# The body lies along the slope, on the snow that it has pressed down.
	var ahead := Vector2(node.global_basis.z.x, node.global_basis.z.z) * LYING_REACH
	var point := Vector2(node.position.x, node.position.z)
	var front := _snow_top(point + ahead)
	var back := _snow_top(point - ahead)
	var lift := maxf((front + back) * 0.5, _snow_top(point)) - node.position.y
	var pitch := atan2(back - front, LYING_REACH * 2.0)
	var weight := 1.0 if snap_pose or _reduced_motion or before == 0.0 else 1.0 - exp(-9.0 * delta)
	entity.snow_lift = lerpf(float(entity.get("snow_lift", lift)), lift, weight)
	entity.snow_pitch = lerpf(float(entity.get("snow_pitch", pitch)), pitch, weight)
	visual.rotation.x = float(entity.snow_pitch) * share
	visual.position.y = float(entity.snow_lift) * share
	visual.position.z = entity.stagger.y
	entity.name_height = lerpf(entity.stand_name_height, LYING_NAME_HEIGHT, share)
	if is_instance_valid(entity.nameplate):
		entity.nameplate.position.y = entity.name_height
	if stage == Drifts.FALL and before < SnowMotion.KNEES_DOWN and entity.snow_age >= SnowMotion.KNEES_DOWN:
		motion.plop(Vector3(point.x, node.position.y + float(entity.snow_lift), point.y), Vector3.ZERO)
	elif stage == Drifts.FALL and before < SnowMotion.LANDING and entity.snow_age >= SnowMotion.LANDING:
		motion.plop(Vector3(point.x, node.position.y + float(entity.snow_lift), point.y), node.global_basis.z)

func _snow_top(point: Vector2) -> float:
	return _terrain.height_at(point) + motion.drifts.depth_at(point) * LYING_ON_SNOW

func _play_in_snow(entity: Dictionary, moving: bool, blend: float) -> bool:
	var stage := str(entity.get("snow_stage", ""))
	var animation: AnimationPlayer = entity.animation
	var pace := float(entity.motion_speed)
	if entity.prone:
		entity.erase("shore_swing")
		animation.speed_scale = 1.0
		if stage == Drifts.FALL and entity.snow_age < Drifts.FALL_SECONDS:
			return Motion.play(animation, SnowMotion.FALL, false, blend)
		if stage == Drifts.SLEEP:
			return Motion.play(animation, SnowMotion.SLEEP, true, blend)
		if stage == Drifts.WAKE:
			return entity.snow_age >= Drifts.WAKE_SECONDS or Motion.play(animation, SnowMotion.WAKE, false, blend)
		if stage == Drifts.RISE:
			# The next snapshot may be late, so the clip must not start again.
			return entity.snow_age >= Drifts.RISE_SECONDS or Motion.play(animation, SnowMotion.RISE, false, blend)
		if animation.is_playing() and animation.current_animation == SnowMotion.STRIKE:
			return true
		if not moving:
			return Motion.play(animation, SnowMotion.REST, true, maxf(blend, 0.3))
		animation.speed_scale = clampf(pace / Drifts.CRAWL_SPEED, 0.6, 1.5)
		return Motion.play(animation, SnowMotion.CRAWL, true, maxf(blend, 0.25))
	var in_snow := stage == Drifts.WADE and float(entity.snow_depth) >= 0.1
	if not (in_snow or entity.get("wading", false)) or not moving or entity.block \
			or (animation.is_playing() and animation.current_animation in ACTION_CLIPS):
		return false
	animation.speed_scale = clampf(pace / Drifts.WADE_SPEED, 0.8, 1.7)
	return Motion.play(animation, SnowMotion.WADE, true, maxf(blend, 0.2))

func _pick_entity(cursor: Vector2, group: String, owner := "", exclude := "", before_distance := INF) -> String:
	var ray := _cursor_ray(cursor)
	var closest := before_distance
	var hit := ""
	for entity: Dictionary in _entities.values():
		if entity.group != group or entity.id == exclude or (not owner.is_empty() and entity.owner != owner):
			continue
		var node: Node3D = entity.node
		var distance := _hit_distance(ray, node.position, entity.extent)
		if distance < closest:
			closest = distance
			hit = entity.id
	return hit if not hit.is_empty() and closest < _ground_hit_distance(ray) else ""

func _nearby_id(group: String, foreign_packs := false) -> String:
	var player: Dictionary = _frame.get("players", {}).get(_own_id, {})
	if player.is_empty():
		return ""
	var origin := _point(player)
	var selected := ""
	var limit := PICKUP_REACH * PICKUP_REACH + 0.0001
	var entries := _records(group)
	for id: String in entries:
		var record: Dictionary = entries[id]
		if record.get("opened", false):
			continue
		if group == "captives" and str(record.get("owner", "")) not in ["", _frame.get("settlement_owner", _own_id)]:
			continue
		if group == "drops" and _is_foreign_pack(record) != foreign_packs:
			continue
		var distance := origin.distance_squared_to(_point(record))
		if distance < limit:
			limit = distance
			selected = id
	return selected

# Only the hero who died may empty the backpack, so it must not hide other things to pick up.
func _is_foreign_pack(drop: Dictionary) -> bool:
	return drop.get("item") == "death_backpack" and str(drop.get("owner", "")) not in ["", _own_id]

func _update_hint() -> void:
	if not is_instance_valid(_hint):
		return
	var captive: Dictionary = _frame.get("captives", {}).get(get_nearby_captive_id(), {})
	var chest: Dictionary = _chests().get(get_nearby_chest_id(), {})
	var stranger: Dictionary = _strangers().get(get_nearby_stranger_id(), {})
	var refugee: Dictionary = _refugees().get(get_nearby_refugee_id(), {})
	var drop_id := get_nearby_drop_id()
	if stranger.get("healed", false) and not drop_id.is_empty():
		# His goods lie around him. They come first.
		stranger = {}
	if _target_known:
		drop_id = _target[1] if _target[0] == "drops" else ""
	if drop_id.is_empty() and _target[0].is_empty():
		drop_id = _nearby_id("drops", true)
	var drop: Dictionary = _frame.get("drops", {}).get(drop_id, {})
	var message := ""
	var anchor := Vector3.ZERO
	var brazier := get_nearby_brazier()
	if not brazier.is_empty():
		var kindling := float(_frame.shrines[brazier[0]].kindling[brazier[1]])
		message = "Зажечь жаровню" if _language == "ru" else "Light the brazier"
		if kindling > 0.0:
			message = ("Разгорается: %d%%" if _language == "ru" else "Catching fire: %d%%") % roundi(kindling * 100.0)
		anchor = _surface(Places.braziers(_frame.camps[brazier[0]])[brazier[1]]) + Vector3.UP * 1.25
	elif not captive.is_empty() and int(captive.get("remaining", 0)) == 0:
		var freed := not str(captive.get("owner", "")).is_empty()
		message = ("Поговорить" if freed else "Открыть клетку") if _language == "ru" else ("Talk" if freed else "Free captive")
		anchor = _ground(_point(captive)) + Vector3.UP * 1.66
	elif not chest.is_empty() and int(chest.remaining) == 0:
		message = "Открыть сундук" if _language == "ru" else "Open the chest"
		if chest.place == "den":
			message = "Забрать мех" if _language == "ru" else "Take the furs"
		anchor = _ground(_point(chest)) + Vector3.UP * 0.9
	elif not refugee.is_empty():
		message = ("Принять в деревню · %s" if _language == "ru" else "Take in · %s") % refugee.name
		anchor = _ground(_point(refugee)) + Vector3.UP * 1.66
	elif not stranger.is_empty():
		var healed: bool = stranger.healed
		message = "Перевязать торговца" if _language == "ru" else "Dress the trader’s wounds"
		if healed:
			message = "Позвать жить в деревню" if _language == "ru" else "Invite him to live in the village"
		anchor = _ground(_point(stranger)) + Vector3.UP * (1.66 if healed else 0.9)
	elif not drop.is_empty():
		var item := str(drop.get("item", ""))
		if _is_foreign_pack(drop):
			var keeper := str(drop.get("owner_name", ""))
			message = ("Чужой рюкзак · %s" if _language == "ru" else "Not your backpack · %s") % keeper
		elif item == "death_backpack":
			message = "Забрать вещи из рюкзака" if _language == "ru" else "Recover items from the backpack"
		else:
			message = ("%s %s ×%d" % ["Подобрать" if _language == "ru" else "Pick up",
				Inventory.item_name(item, _language), int(drop.get("qty", 1))])
		var holder: Node3D = _entities.get("drops:" + drop_id, {}).get("node")
		anchor = (holder.position if holder != null else _ground(_point(drop))) + Vector3.UP * 0.73
	elif not _target_caption.is_empty() and _entities.has("buildings:" + _target[1]):
		var building: Dictionary = _entities["buildings:" + _target[1]]
		message = _target_caption
		anchor = building.node.position + Vector3.UP * (building.extent.y + 0.35)
	# The same key helps a fallen friend first.
	var here := _point(_frame.get("players", {}).get(_own_id, {}))
	for id: String in _frame.get("fallen", {}):
		if id == _own_id or here.distance_to(_point(_frame.fallen[id])) <= Sim.Fallen.REACH:
			message = ""
	_hint.visible = not message.is_empty() and not quiet
	if _hint.visible:
		_hint.text = message if message == _target_caption or (_is_foreign_pack(drop) and captive.is_empty()) else "%s  %s" % [_interact_key, message]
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
		var cue := str(event.get("cue", ""))
		if fog.is_visible(cell) and cue in ["pit-fall", "jaws-snap"]:
			motion.spring(_surface(point), cue == "pit-fall")
			continue
		if not fog.is_visible(cell) or cue not in Impact.CUES:
			continue
		var burst := Impact.new()
		burst.position = _ground(point) + Vector3(0.06, 0.49 if cue.begins_with("stone") else 0.39, 0.23)
		_effects.add_child(burst)
		burst.burst(cue, serial, _quality == "low", _ground)
		if cue not in ["wood-chop", "stone-hit"]:
			continue
		var record: Dictionary = _resources.get(cell, {})
		if record.is_empty() or not record.available:
			continue
		var previous: Tween = record.get("shake")
		if previous != null:
			previous.kill()
		var node: Node3D = record.node
		var hitter := _nearest_swinger(point)
		var push := Vector2.RIGHT if hitter == Vector2.INF else (point - hitter).normalized()
		var shake := node.create_tween()
		shake.tween_method(_rock_resource.bind(node, Vector3(push.y, 0.0, -push.x)), 0.0, 1.0, 0.75)
		record.shake = shake

# A struck trunk rocks away from the blow and settles.
func _rock_resource(progress: float, node: Node3D, axis: Vector3) -> void:
	var yaw := _heading_for(Vector2i(Vector2(node.position.x, node.position.z).round()))
	var swing := sin(progress * 19.0) * 0.085 * pow(1.0 - progress, 2.0)
	node.basis = Basis(axis.normalized() if axis.length_squared() > 0.01 else Vector3.RIGHT, swing) * Basis(Vector3.UP, yaw).scaled_local(node.scale)

func _nearest_swinger(point: Vector2) -> Vector2:
	var best := 9.0
	var found := Vector2.INF
	for entity: Dictionary in _entities.values():
		if entity.group in ["players", "npcs"]:
			var distance := point.distance_squared_to(entity.target)
			if distance > 0.01 and distance < best:
				best = distance
				found = entity.target
	return found

func _site_title(spec: String) -> String:
	return "%s · %s" % [Sites.MARKERS[spec], Sites.TITLES[spec][0 if _language == "ru" else 1]]

## Put the defended edge away from the settlement. An installed stair
## always takes priority so its landing opens onto the walkway.
func _outer_edge(holder: Node3D, cell: Vector2i, owner := "", stairs := Vector2i.ZERO) -> int:
	var across := Vector2(holder.basis.z.x, holder.basis.z.z).round()
	var inside := across.dot(Vector2(stairs))
	if inside == 0.0 and stairs != Vector2i.ZERO:
		# Stairs at the very end of a run land on the left of its centre.
		inside = across.dot(Vector2(-stairs.y, stairs.x))
	if inside == 0.0:
		var home: Dictionary = _frame.get("settlements", {}).get(owner, _frame.get("own_settlement", {}))
		if not home.is_empty():
			inside = across.dot(_point(home) - Vector2(cell))
	return 1 if inside < 0.0 else -1

## Use the actual inclined deck instead of interpolating the terrain below it.
func _deck_y(at: Vector2, height: float) -> float:
	var wall: Dictionary = _entities.get("buildings:" + str(_occupied.get(Vector2i(at.round()), "")), {})
	if wall.get("spec", "") in ["stone_wall", "palisade", "gate"]:
		var holder: Node3D = wall.node
		var offset := Vector3(at.x, holder.position.y, at.y) - holder.position
		var local := holder.basis.inverse() * offset
		if wall.spec == "gate":
			var deck: Node3D = wall.visual.get_node("Visual")
			return holder.position.y + height + deck.position.y + deck.basis.x.y * local.x
		return holder.position.y + height + wall.visual.surface_offset(local)
	return _ground(at).y + height

func _fence_connections(cell: Vector2i) -> Array[Vector2i]:
	return Placement.fence_connections(cell, _frame.get("buildings", {}), _occupied)

## Lays a standing section again only when the ground, the neighbours or the section itself have changed.
func _settle_fence(entity: Dictionary, cell: Vector2i, connections: Array[Vector2i]) -> void:
	var lengths: Array[int] = []
	for direction: Vector2i in World.DIRECTIONS:
		lengths.append(_fence_length(cell + direction * (1 + entity.gate_span / 2), direction))
	var stamp := [_terrain.fence_ground(cell), entity.node.rotation.y, connections, lengths]
	if entity.get("fence_stamp") != stamp:
		entity.fence_stamp = stamp
		entity.fence_ends = _lay_fence(entity.visual, entity.node, cell, connections, entity.gate_span)

## Leans a section so that its ends meet the neighbours, and returns its lowest and highest end over the holder.
func _lay_fence(section: Node3D, holder: Node3D, cell: Vector2i, connections: Array[Vector2i], span := 1) -> Vector2:
	var center := Vector2(cell)
	var base := holder.position.y
	var line := FenceLine.new(_terrain, base)
	if section.has_method("has_junction") and section.has_junction():
		var middle := line.corner(center, connections) - base
		var edges: Dictionary[Vector2i, float] = {}
		for direction in connections:
			edges[direction] = _fence_joint(line, cell, direction, 1) - base
		section.follow_ground_at_corner(middle, edges)
		return Vector2(minf(middle, edges.values().min()), maxf(middle, edges.values().max()))
	var along := Vector2i.RIGHT if absf(holder.rotation.y) < 1.0 else Vector2i.UP
	var left := _fence_joint(line, cell, -along, span) - base
	var right := _fence_joint(line, cell, along, span) - base
	section.follow_ground(left, right)
	return Vector2(minf(left, right), maxf(left, right))

func _fence_joint(line: FenceLine, cell: Vector2i, direction: Vector2i, span: int) -> float:
	var edge := Vector2(cell) + Vector2(direction) * span * 0.5
	return line.joint(edge, Vector2(direction), span, _fence_length(cell + direction * (1 + span / 2), direction))

## Cells that the piece of fence in this cell takes along the direction. Only a wide gate takes more than one.
func _fence_length(cell: Vector2i, direction: Vector2i) -> int:
	var building: Dictionary = _frame.get("buildings", {}).get(_occupied.get(cell, ""), {})
	return Placement.gate_span(building) if building.get("gate_axis") == ("x" if direction.x != 0 else "z") else 1

static func _fence_yaw(connections: Array[Vector2i], turns: int) -> float:
	if connections.is_empty():
		return PI * 0.5 if turns % 2 == 0 else 0.0
	# Junction arms use world directions and the holder stays aligned to X.
	return 0.0 if Vector2i.LEFT in connections or Vector2i.RIGHT in connections else PI * 0.5

func _camp_fire_position(target: Vector2, record: Dictionary) -> Vector2:
	if record.has("fire_position"):
		return record.fire_position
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

func _ground_hit_distance(ray: Array[Vector3]) -> float:
	var hit: Variant = _terrain.intersect_ray(ray[0], ray[1])
	return ray[0].distance_squared_to(hit) if hit is Vector3 else INF

func _resource_hit_distance(ray: Array[Vector3], cell: Vector2i, source: String) -> float:
	var width := 0.84 if source == "wood" else 0.75
	var height := 2.8 if source == "wood" else 0.95
	return _hit_distance(ray, _ground(Vector2(cell)), Vector3(width, height, width))

func _resource_blocks_ray(ray: Array[Vector3], cursor: Vector2, distance: float) -> bool:
	for cell: Vector2i in _resources:
		if Vector2(cell).distance_squared_to(cursor) > 49.0:
			continue
		var record: Dictionary = _resources[cell]
		if record.available and _resource_hit_distance(ray, cell, record.source) < distance:
			return true
	return false

func _hit_distance(ray: Array[Vector3], base: Vector3, extent: Vector3) -> float:
	return _bounds_distance(ray, _pick_bounds(base, extent))

func _bounds_distance(ray: Array[Vector3], box: AABB) -> float:
	var point: Variant = box.intersects_ray(ray[0], ray[1])
	return ray[0].distance_squared_to(point) if point is Vector3 else INF

## A fence on a slope reaches from its lower end to the top of the higher one.
func _entity_bounds(entity: Dictionary) -> AABB:
	var base: Vector3 = entity.node.global_position
	if entity.group != "buildings" or entity.spec not in ["palisade", "stone_wall", "gate"]:
		return _pick_bounds(base, entity.extent)
	var ends: Vector2 = entity.get("fence_ends", Vector2.ZERO)
	return _pick_bounds(base + Vector3.UP * ends.x, _fence_pick_extent(entity) + Vector3.UP * (ends.y - ends.x))

func _pick_bounds(base: Vector3, extent: Vector3) -> AABB:
	return AABB(base - Vector3(extent.x * 0.5, 0.04, extent.z * 0.5), extent + Vector3.UP * 0.04)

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
	var shape := PlaneMesh.new()
	shape.size = size
	shape.center_offset.y = height
	return _flat_marker(shape, color)

func _flat_marker(mesh: Mesh, color: Color) -> MeshInstance3D:
	var marker := MeshInstance3D.new()
	marker.mesh = mesh
	marker.material_override = _flat_material(color)
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return marker

func _surface_tile(point: Vector2, size: float, color: Color, lift: float) -> MeshInstance3D:
	const DIVISIONS := 4
	var mesh := ImmediateMesh.new()
	var tile := _flat_marker(mesh, color)
	tile.position = _ground(point)
	var vertices := PackedVector3Array()
	for y in range(DIVISIONS + 1):
		for x in range(DIVISIONS + 1):
			var sample := point + (Vector2(x, y) / DIVISIONS - Vector2(0.5, 0.5)) * size
			vertices.append(_ground(sample) - tile.position + Vector3.UP * lift)
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in DIVISIONS:
		for x in DIVISIONS:
			var a := y * (DIVISIONS + 1) + x
			var b := a + DIVISIONS + 1
			for index: int in [a, a + 1, b, a + 1, b + 1, b]:
				mesh.surface_add_vertex(vertices[index])
	mesh.surface_end()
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
	var factor := 1.95 if source == "wood" else (1.12 if source in ["stone", "iron_ore"] else 0.74)
	return Vector2.ONE * factor

static func _heading_for(cell: Vector2i) -> float:
	return float(posmod(hash(cell), 1000)) * TAU / 1000.0

## Where things stand: on the land, on the floor of an open pit or on a bridge.
func _ground(point: Vector2) -> Vector3:
	var floor_there := _floor(point)
	floor_there.y = maxf(floor_there.y, _bridge_height(point))
	return floor_there

## The same without the bridges.
func _floor(point: Vector2) -> Vector3:
	return Vector3(point.x, _terrain.height_at(point) - _terrain.depth_at(point), point.y)

## Whether this hero is under a deck at the place where the picture shows him, which is not quite where the host has him.
func _is_below_deck(entity: Dictionary, point: Vector2) -> bool:
	if entity.group != "players":
		return false
	var cell := Vector2i(point.round())
	var told: Array = entity.get("told_below", [cell, false])
	entity.below = told[1] if told[0] == cell else _world.is_below_deck(entity.get("below_cell", cell), cell, entity.get("below", told[1]))
	entity.below_cell = cell
	return entity.below

func _surface(point: Vector2) -> Vector3:
	return Vector3(point.x, _terrain.height_at(point), point.y)

static func _point(record: Dictionary) -> Vector2:
	return Vector2(float(record.get("x", 0.0)), float(record.get("y", 0.0)))

static func _building_height(kind: String, size: Vector2i) -> float:
	var full := float(BUILDING_HEIGHTS.get(kind, 0.0))
	if full == 0.0 or Placement.is_fence(kind):
		return full
	var design: Vector2i = Economy.BUILDINGS[kind].footprint
	var height := full * clampf(float(mini(size.x, size.y)) / mini(design.x, design.y), LOWEST_SHARE, 1.0)
	return maxf(height, LOWEST_TOWER) if kind == "watchtower" else height

static func _largest_model(kind: String, spec: String) -> float:
	if spec == "site":
		return SITE_MODEL
	return LARGEST_MODEL if BUILDING_HEIGHTS.has(kind) else 1.0

static func _foundation(anchor: Vector2, footprint: Vector2i) -> Vector2:
	return anchor + (Vector2(footprint) - Vector2.ONE) * 0.5
