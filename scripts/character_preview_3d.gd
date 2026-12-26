extends SubViewportContainer

const ForwardLook = preload("res://scripts/forward_look_3d.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const Motion = preload("res://scripts/asset_motion_3d.gd")

static var _founder_scene: PackedScene

var _appearance: Dictionary = {}
var _clothing := ""
var _held_item := ""
var _undressed := false
var _gear: Dictionary = {}
var _avatar: Node3D

func _ready() -> void:
	name = "CharacterPreview3D"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	stretch = true
	custom_minimum_size = Vector2(160, 220)
	var viewport := SubViewport.new()
	viewport.name = "CharacterViewport"
	viewport.size = Vector2i(162, 225)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.gui_disable_input = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport)

	var studio := Node3D.new()
	viewport.add_child(studio)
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
	studio.add_child(backdrop)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-43, -33, 0)
	key.light_color = Color("fff1da")
	key.light_energy = 0.96
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 9.0
	studio.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-27, 142, 0)
	fill.light_color = Color("ffd9a1")
	fill.light_energy = 0.64
	studio.add_child(fill)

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
	studio.add_child(pedestal)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = 2.30
	camera.near = 0.06
	camera.far = 16.0
	camera.position = Vector3(1.26, 1.78, 5.8)
	studio.add_child(camera)
	camera.look_at(Vector3(0, 0.87, 0))
	camera.make_current()

	if _founder_scene == null:
		_founder_scene = load(Motion.model_path("player", true)) as PackedScene
	if _founder_scene != null:
		_avatar = _founder_scene.instantiate() as Node3D
		studio.add_child(_avatar)
		_apply_equipment()
		Motion.play(Motion.player_for(_avatar), &"Idle", true)

## The hero fills the picture, for a narrow place between two columns.
func come_closer() -> void:
	var camera := find_children("*", "Camera3D", true, false)[0] as Camera3D
	camera.size = 2.02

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
		Avatar.set_held_item(_avatar, _held_item)
