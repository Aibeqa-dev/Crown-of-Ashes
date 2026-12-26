extends Node
## Experimental ground for World3D: every layer has its own shine, rain turns earth into mud and fills puddles.
## It only swaps the shader of the ground material, so the land, the fog of war and the paths stay as they are.
## Removing the node brings the shader of the game back. The game does not use it yet.
##
## var ground := GroundOverhaul.attach(view)

const GroundOverhaul = preload("res://GraphicsOverhaul/Terrain/ground_overhaul.gd")
const GROUND_SHADER = preload("res://GraphicsOverhaul/Terrain/overhaul_ground.gdshader")
const Calendar = preload("res://scripts/game_calendar.gd")
## Seconds of the weather of a day. Puddles fill after the first drops and dry long after the last ones.
const FILLING := Vector2(80.0, 125.0)
const DRYING := Vector2(225.0, 330.0)

var enabled := true:
	set(value):
		if enabled == value:
			return
		enabled = value
		if _material != null:
			_material.shader = GROUND_SHADER if enabled else _own_shader

var _view: Node3D
var _material: ShaderMaterial
var _own_shader: Shader
var _seed := 0
var _soaked := -1.0
var _sky := Vector3.INF

static func attach(view: Node3D) -> Node:
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		return null
	var node := GroundOverhaul.new()
	node.name = "GroundOverhaul"
	node.process_priority = view.process_priority + 80
	node._view = view
	node._material = view._terrain._ground_material
	node._own_shader = node._material.shader
	node._seed = view.weather._seed
	node._material.shader = GROUND_SHADER
	view.add_child(node)
	return node

## Water in the ground depends on the clock alone, so every player sees the same puddles.
static func soaked(clock: float, world_seed: int) -> float:
	if Calendar.is_winter(clock):
		return 0.0
	var phase := Calendar.weather_phase(clock, world_seed)
	return smoothstep(FILLING.x, FILLING.y, phase) * (1.0 - smoothstep(DRYING.x, DRYING.y, phase))

func _exit_tree() -> void:
	if enabled and _material != null:
		_material.shader = _own_shader

func _process(_delta: float) -> void:
	if not enabled:
		return
	var level := soaked(_view._calendar, _seed)
	if absf(level - _soaked) > 0.004:
		_soaked = level
		_material.set_shader_parameter(&"soaked", level)
	var day := clampf((Calendar.daylight(_view._calendar) + 0.35) / 1.1, 0.0, 1.0)
	var sky := Vector3(0.05, 0.07, 0.13).lerp(Vector3(0.17, 0.21, 0.25), smoothstep(0.10, 0.36, day))
	if not sky.is_equal_approx(_sky):
		_sky = sky
		_material.set_shader_parameter(&"sky_tone", sky)
