extends SubViewport
## A tiny picture that nobody sees. What is put before its camera makes the graphics driver build the same shaders
## that the world needs, with the light, the sky and the picture settings of the world.

const WorldScene = preload("res://World3D.tscn")
const Models = preload("res://scripts/world_models_3d.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const Clans = preload("res://scripts/clans.gd")
const ForwardLook = preload("res://scripts/forward_look_3d.gd")
const GraphicsDetail = preload("res://scripts/graphics_detail.gd")
const Terrain = preload("res://scripts/world_terrain_3d.gd")
const SKY_SHADER = preload("res://GraphicsOverhaul/Environment/overhaul_sky.gdshader")
const SHADERS := [Terrain.TERRAIN_SHADER, Terrain.WATER_SHADER, Terrain.GRASS_SHADER,
	preload("res://art/nature/rain.gdshader"), preload("res://art/nature/rain_splash.gdshader"),
	preload("res://art/nature/smoke.gdshader"), preload("res://art/nature/flame.gdshader"),
	preload("res://art/nature/flood.gdshader"), preload("res://art/nature/whiteout.gdshader"),
	preload("res://art/nature/snow_track.gdshader"), preload("res://art/nature/snow_drift.gdshader"),
	preload("res://art/nature/birds.gdshader"), preload("res://art/nature/spirit.gdshader"),
	preload("res://art/nature/wolf_eyes.gdshader"), preload("res://art/ash/boss_mark.gdshader"),
	preload("res://GraphicsOverhaul/Air/sunbeams.gdshader")]
const SIDE := 96
const BUILDINGS := ["house", "town_hall"]

var _models := Models.new()
var _floor: ArrayMesh
var _rig: Node3D
var _look: ForwardLook
# A shader leaves the graphics card with its last material.
var _materials: Array[Material] = []

func setup(settings: Dictionary, share: float) -> void:
	name = "WarmupStage"
	size = Vector2i(SIDE, SIDE)
	own_world_3d = true
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	gui_disable_input = true
	var world := WorldScene.instantiate()
	var environment: Environment
	for part: String in ["WorldEnvironment", "Sun", "Fill", "Camera3D"]:
		var node := world.get_node(part)
		world.remove_child(node)
		node.owner = null
		add_child(node)
		if node is WorldEnvironment:
			environment = node.environment
		elif node is Camera3D:
			node.position = Vector3(0.0, 20.0, 20.0)
			node.rotation = Vector3(-PI / 4.0, 0.0, 0.0)
			node.current = true
	world.free()
	var sky := Sky.new()
	var paint := ShaderMaterial.new()
	paint.shader = SKY_SHADER
	sky.sky_material = paint
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	var quality: String = settings.effects
	var detail := GraphicsDetail.of(settings, quality)
	get_node("Sun").shadow_enabled = detail.shadows != "off"
	if ForwardLook.active():
		_look = ForwardLook.new()
		var holder := Node3D.new()
		add_child(holder)
		_look.setup(holder, environment, get_node("Sun"), get_node("Fill"))
		_look.apply(self, quality, true, detail, share)
	_models.set_low_detail(quality == "low")

## Stops drawing. What stands here keeps its shaders on the graphics card until the world is there.
func rest() -> void:
	render_target_update_mode = SubViewport.UPDATE_DISABLED

## Steps that show the land, the weather and the buildings.
func scenery() -> Array[Callable]:
	var steps: Array[Callable] = []
	for shader: Shader in SHADERS:
		steps.append(_show_shader.bind(shader))
	for kind: String in BUILDINGS:
		steps.append(_show_model.bind(kind))
	return steps

## Steps that show everything that grows or lies on the land.
func nature() -> Array[Callable]:
	var steps: Array[Callable] = []
	for family: String in Models.VARIANTS:
		for asset: String in Models.VARIANTS[family]:
			steps.append(_show_model.bind(asset))
	for asset: String in Models.RESOURCES.values() + Models.UNDERGROWTH:
		if not Models.VARIANTS.has(asset):
			steps.append(_show_model.bind(asset))
	return steps

func show_fighter(body: String) -> void:
	var clan: String = Clans.FIGHTERS.keys()[0]
	for livery: String in ["", clan]:
		var figure := _models.instantiate_model("rival", true)
		add_child(figure)
		Avatar.apply(figure, {}, "", body, true, false, livery)

## The bones that all people share.
func skeleton() -> Skeleton3D:
	if _rig == null:
		_rig = _models.instantiate_model("player", true)
		add_child(_rig)
	return _rig.find_children("*", "Skeleton3D", true, false)[0]

func _show_model(asset: String) -> void:
	var model := _models.instantiate_model(asset)
	if model != null:
		add_child(model)

func _show_shader(shader: Shader) -> void:
	var material := ShaderMaterial.new()
	material.shader = shader
	_materials.append(material)
	var tile := MeshInstance3D.new()
	tile.mesh = _tile()
	tile.material_override = material
	add_child(tile)

## A flat piece of land with the same kinds of data as the ground of the world.
func _tile() -> ArrayMesh:
	if _floor == null:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-2, 0, -2), Vector3(2, 0, -2), Vector3(-2, 0, 2), Vector3(2, 0, 2)])
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
		arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
		arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE])
		arrays[Mesh.ARRAY_TEX_UV2] = arrays[Mesh.ARRAY_TEX_UV]
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 2, 1, 3])
		_floor = ArrayMesh.new()
		_floor.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _floor
