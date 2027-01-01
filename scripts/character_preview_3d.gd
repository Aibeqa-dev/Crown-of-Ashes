extends SubViewportContainer

const CLEAR_FLAME = preload("res://art/nature/flame_clear.gdshader")
const FIELDS = preload("res://art/valley_fields.png")
const ForwardLook = preload("res://scripts/forward_look_3d.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const Motion = preload("res://scripts/asset_motion_3d.gd")

# The hero editor shows the hero between these two views: where it looks and from how far.
const BODY_VIEW := Vector2(0.80, 4.95)
const FACE_VIEW := Vector2(1.42, 1.55)
const TURN_PER_PIXEL := 0.011
const ZOOM_STEP := 0.2
const FIRST_TURN := 0.32
## The hero is drawn with more pixels than the picture has, which also smooths the cut-out hair.
const FINER := 1.5
const MOST_PIXELS_PER_UNIT := 3.0

static var _founder_scene: PackedScene

## Set before the node enters the tree: the hero can be turned with the mouse and seen from up close.
var studio := false

var _appearance: Dictionary = {}
var _clothing := ""
var _held_item := ""
var _undressed := false
var _gear: Dictionary = {}
var _avatar: Node3D
var _camera: Camera3D
var _viewport: SubViewport
var _picture: TextureRect
var _turn := FIRST_TURN
var _zoom := 0.0
var _shown_turn := FIRST_TURN
var _shown_zoom := 0.0

func _ready() -> void:
	name = "CharacterPreview3D"
	mouse_filter = Control.MOUSE_FILTER_STOP if studio else Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(160, 220)
	var viewport := SubViewport.new()
	viewport.name = "CharacterViewport"
	viewport.size = Vector2i(162, 225)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.gui_disable_input = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.scaling_3d_scale = FINER
	_viewport = viewport
	# A viewport right below this container would get the size of the interface, which a large window then enlarges.
	var holder := Node.new()
	holder.add_child(viewport)
	add_child(holder)
	_picture = TextureRect.new()
	_picture.texture = viewport.get_texture()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	resized.connect(_fit_picture)
	get_window().size_changed.connect(_fit_picture, CONNECT_DEFERRED)
	_fit_picture()

	var scene := Node3D.new()
	viewport.add_child(scene)
	var backdrop := WorldEnvironment.new()
	var lighting := Environment.new()
	lighting.background_mode = Environment.BG_CLEAR_COLOR
	lighting.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	lighting.ambient_light_color = Color("f0e9da")
	lighting.ambient_light_energy = 0.50
	if ForwardLook.active():
		lighting.ambient_light_energy = 0.22
		lighting.tonemap_mode = Environment.TONE_MAPPER_ACES
		lighting.tonemap_white = 6.0
	backdrop.environment = lighting
	scene.add_child(backdrop)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-43, -33, 0)
	key.light_color = Color("fff1da")
	key.light_energy = 0.96
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 9.0
	scene.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-27, 142, 0)
	fill.light_color = Color("ffd9a1")
	fill.light_energy = 0.64
	scene.add_child(fill)

	var pedestal := MeshInstance3D.new()
	var stage := CylinderMesh.new()
	stage.top_radius = 0.56
	stage.bottom_radius = 0.59
	stage.height = 0.09
	stage.radial_segments = 48
	var surface := StandardMaterial3D.new()
	surface.albedo_color = Color("554938")
	surface.roughness = 0.94
	stage.material = surface
	pedestal.mesh = stage
	pedestal.position.y = -0.04
	scene.add_child(pedestal)

	_camera = Camera3D.new()
	_camera.near = 0.06
	_camera.far = 16.0
	scene.add_child(_camera)
	if studio:
		_light_studio(scene, key, fill)
	else:
		_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		_camera.keep_aspect = Camera3D.KEEP_HEIGHT
		_camera.size = 2.30
		_camera.position = Vector3(1.26, 1.78, 5.8)
		_camera.look_at(Vector3(0, 0.87, 0))
	_camera.make_current()

	if _founder_scene == null:
		_founder_scene = load(Motion.model_path("player", true)) as PackedScene
	if _founder_scene != null:
		_avatar = _founder_scene.instantiate() as Node3D
		scene.add_child(_avatar)
		_apply_equipment()
		var player := Motion.player_for(_avatar)
		Motion.play(player, &"Idle", true)
		player.animation_finished.connect(func(_clip: StringName) -> void: Motion.play(player, &"Idle", true, 0.35))
	set_process(studio)
	if studio:
		_place_camera()

## Gives the picture as many pixels as it takes on the screen.
func _fit_picture() -> void:
	var share := clampf(float(get_window().size.y) / maxf(get_viewport_rect().size.y, 1.0), 1.0, MOST_PIXELS_PER_UNIT)
	_picture.size = size
	_viewport.size = Vector2i((size * share).round()).max(Vector2i(2, 2))

# Light from a fire on one side and from the evening sky behind, so that the edge of the hero stands out.
func _light_studio(scene: Node3D, key: DirectionalLight3D, fill: DirectionalLight3D) -> void:
	_camera.fov = 24.0
	key.rotation_degrees = Vector3(-34, -38, 0)
	key.light_energy = 1.25
	fill.rotation_degrees = Vector3(-18, 158, 0)
	fill.light_color = Color("a9c4ea")
	fill.light_energy = 0.7
	var glow := OmniLight3D.new()
	glow.position = Vector3(1.5, 1.1, 1.5)
	glow.light_color = Color("ff9a4d")
	glow.light_energy = 0.55
	glow.omni_range = 4.0
	scene.add_child(glow)

func _gui_input(event: InputEvent) -> void:
	if not studio:
		return
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_turn += event.relative.x * TURN_PER_PIXEL
		accept_event()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			set_zoom(_zoom + ZOOM_STEP)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			set_zoom(_zoom - ZOOM_STEP)
			accept_event()

func _process(delta: float) -> void:
	var pace := 1.0 - exp(-9.0 * delta)
	_shown_turn = lerpf(_shown_turn, _turn, pace)
	_shown_zoom = lerpf(_shown_zoom, _zoom, pace)
	_place_camera()

func _place_camera() -> void:
	var tall := 1.0
	if is_instance_valid(_avatar):
		_avatar.rotation.y = _shown_turn
		tall = _avatar.scale.y
	# The way to the face is even to the eye when the distance shrinks by an equal factor.
	var distance := BODY_VIEW.y * pow(FACE_VIEW.y / BODY_VIEW.y, _shown_zoom)
	var share := (BODY_VIEW.y - distance) / (BODY_VIEW.y - FACE_VIEW.y)
	var height := lerpf(BODY_VIEW.x, FACE_VIEW.x * tall, share)
	_camera.position = Vector3(0.0, height + distance * 0.07, distance)
	_camera.look_at(Vector3(0.0, height, 0.0))

## From 0, the whole hero, to 1, the face.
func set_zoom(value: float) -> void:
	_zoom = clampf(value, 0.0, 1.0)

func zoom() -> float:
	return _zoom

func face_forward() -> void:
	_turn = FIRST_TURN + roundf((_turn - FIRST_TURN) / TAU) * TAU

## Plays one clip and goes back to rest.
func gesture(clip: StringName) -> void:
	if is_instance_valid(_avatar):
		Motion.play(Motion.player_for(_avatar), clip, false, 0.2, 1.0, true)

## The hero fills the picture, for a narrow place between two columns.
func come_closer() -> void:
	_camera.size = 2.02

func set_appearance(look: Dictionary) -> void:
	set_equipment(look, "", "")

func set_equipment(look: Dictionary, clothing: String, held_item: String, undressed := false, gear := {}) -> void:
	if _appearance == look and _clothing == clothing and _held_item == held_item and _undressed == undressed and _gear == gear:
		return
	_appearance = look.duplicate()
	_clothing = clothing
	_held_item = held_item
	_undressed = undressed
	_gear = gear.duplicate()
	_apply_equipment()

func _apply_equipment() -> void:
	if is_instance_valid(_avatar):
		# The close-up uses the imported rig at full standing height.
		_avatar.scale = Avatar.visual_scale(_appearance) / Avatar.HEIGHT_SCALE
		Avatar.apply(_avatar, _appearance, _clothing, "", false, _undressed, "", _gear)
		var hand := Avatar.held_node(_avatar)
		if hand != null and hand.own_flame == null:
			hand.own_flame = ShaderMaterial.new()
			hand.own_flame.shader = CLEAR_FLAME
			hand.own_flame.set_shader_parameter(&"fields", FIELDS)
		Avatar.set_held_item(_avatar, _held_item)
