extends Node3D
## Compares the look of the game with the experimental one on a ready village.
## Graphics_Test_Lighting.tscn switches the light, Graphics_Test_Buildings.tscn the materials and
## Graphics_Test_Terrain.tscn the ground. Earlier stages stay on while a later one is compared.
## Run a scene (F6 in the editor) or write pictures:
## godot --path . --resolution 1280x720 res://GraphicsOverhaul/DemoScenes/Graphics_Test_Lighting.tscn -- --out=/folder [--only=day,night] [--state=before,after] [--quality=high] [--turn=180] [--time]

const Sim = preload("res://scripts/simulation.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Royal = preload("res://art/royal/royal.gd")
const Village = preload("res://tests/winter_worlds.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const LightingOverhaul = preload("res://GraphicsOverhaul/Lighting/lighting_overhaul.gd")
const MaterialOverhaul = preload("res://GraphicsOverhaul/Materials/material_overhaul.gd")
const GroundOverhaul = preload("res://GraphicsOverhaul/Terrain/ground_overhaul.gd")
const ReliefOverhaul = preload("res://GraphicsOverhaul/Terrain/relief_overhaul.gd")
const VegetationOverhaul = preload("res://GraphicsOverhaul/Vegetation/vegetation_overhaul.gd")
const PeopleOverhaul = preload("res://GraphicsOverhaul/People/people_overhaul.gd")
const VillageOverhaul = preload("res://GraphicsOverhaul/Village/village_overhaul.gd")
const AirOverhaul = preload("res://GraphicsOverhaul/Air/air_overhaul.gd")
const DAY := Calendar.DAY_SECONDS
const TOKEN := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
## Caption, second of the calendar, height of the picture in cells, building in its middle, steps on the screen from there.
const MOMENTS := {
	"dawn": ["Рассвет", DAY * 2.0 + 452.0, 13.0, "house"],
	"day": ["День", DAY * 2.0 + 12.0, 13.0, "house"],
	"close": ["Вблизи", DAY * 2.0 + 12.0, 6.5, "house"],
	"walls": ["Стены", DAY * 2.0 + 12.0, 3.6, "settlement_center"],
	"rain": ["Дождь", DAY * 2.0 + 118.0, 13.0, "house"],
	"storm": ["Гроза", DAY * 2.0 + 170.0, 13.0, "house"],
	"blizzard": ["Метель", DAY * 7.0 + 170.0, 13.0, "house"],
	"forest": ["Лес", DAY * 2.0 + 12.0, 9.0, "house", Vector2(-9.0, 7.0)],
	"rays": ["Лучи", DAY * 2.0 + 452.0, 9.0, "house", Vector2(-9.0, 7.0)],
	"trees": ["Деревья", DAY * 2.0 + 12.0, 5.0, "house", Vector2(-9.0, 7.0)],
	"autumn": ["Осень", DAY * 5.0 + 12.0, 13.0, "house", Vector2(-5.0, 4.0)],
	"people": ["Жители", DAY * 2.0 + 12.0, 3.4, "house", Vector2(-1.2, 1.6)],
	"yard": ["Двор", DAY * 2.0 + 12.0, 5.0, "house"],
	"land": ["Окрестности", DAY * 2.0 + 452.0, 24.0, "house"],
	"shore": ["Берег", DAY * 2.0 + 12.0, 6.0, "house", Vector2(1.0, 6.0)],
	"mud": ["Лужи", DAY * 2.0 + 150.0, 6.5, "campfire"],
	"night": ["Ночь", DAY * 2.0 + 290.0, 13.0, "house"],
	"winter": ["Зима", DAY * 7.0 + 12.0, 13.0, "house"],
}
const QUALITIES := ["high", "medium", "low"]
const WARM_UP := 12
const TIMED_FRAMES := 60

## What the switch changes: "light", "materials", "ground", "plants", "people", "village", "relief" or "air".
@export var subject := "light"

var view: Node3D
var lighting: Node
var materials: Node
var ground: Node
var vegetation: Node
var people: Node
var village: Node
var relief: Node
var air: Node
var _frame: Dictionary
var _quality := "high"
var _status: Label
var _switch_button: Button

func _ready() -> void:
	var sim := Sim.new()
	DirAccess.make_dir_recursive_absolute("user://graphics_overhaul")
	# Nothing is saved: the file never appears, and the worlds of the player stay untouched.
	sim.open(Worlds.SEED, "user://graphics_overhaul/demo_village.json")
	var hero: String = sim.login(1, TOKEN, "Мирон")
	Village.settle(sim, hero, 0.0, {"log": 6})
	sim.refresh_spatial()
	_frame = sim.snapshot(hero)
	view = load("res://World3D.tscn").instantiate()
	add_child(view)
	view.setup(sim.world)
	view.set_display_preferences(_quality, false, "E")
	lighting = LightingOverhaul.attach(view)
	if subject != "light":
		materials = MaterialOverhaul.attach(view)
	if subject in ["ground", "plants", "people", "village", "relief", "air"]:
		ground = GroundOverhaul.attach(view)
	if subject in ["plants", "people", "village", "relief", "air"]:
		vegetation = VegetationOverhaul.attach(view)
	if subject in ["people", "village", "relief", "air"]:
		people = PeopleOverhaul.attach(view)
	if subject in ["village", "relief", "air"]:
		village = VillageOverhaul.attach(view)
	if subject in ["relief", "air"]:
		relief = ReliefOverhaul.attach(view)
	if subject == "air":
		air = AirOverhaul.attach(view)
	var options := _options()
	if options.has("out"):
		_shoot.call_deferred(options)
		return
	_add_controls()
	show_moment("day")

func show_moment(id: String) -> void:
	var moment: Array = MOMENTS[id]
	_frame.calendar_time = moment[1]
	var middle := Vector2.ZERO
	for building: Dictionary in _frame.buildings.values():
		if building.type == moment[3]:
			middle = Vector2(building.x, building.y)
	view.reset_zoom()
	view.zoom_by(view._zoom / float(moment[2]))
	view.camera.size = view._zoom
	if moment.size() > 4:
		middle += view.screen_direction_to_map(moment[4]) * moment[4].length()
	view.snap_focus(middle)
	view.set_snapshot(_frame.duplicate(true), "")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			view.zoom_by(1.1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			view.zoom_by(1.0 / 1.1)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
		view.turn_by(-event.relative.x * 0.006)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		_switch()

func _process(_delta: float) -> void:
	if _status != null:
		var gpu := RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
		_status.text = "%d FPS   видеокарта %.1f мс" % [Engine.get_frames_per_second(), gpu]

func _switch() -> void:
	var tested := _tested()
	if tested != null:
		tested.enabled = not tested.enabled
		view.set_snapshot(_frame.duplicate(true), "")
	_name_switch()

func _name_switch() -> void:
	var tested := _tested()
	var caption: String = {"light": "Свет", "materials": "Материалы", "ground": "Земля", "plants": "Лес и трава", "people": "Жители", "village": "Дворы", "relief": "Рельеф", "air": "Цвет и воздух"}[subject]
	_switch_button.text = " Нужен Forward+ " if tested == null \
		else " %s: %s (пробел) " % [caption, "новое" if tested.enabled else "как в игре"]

func _tested() -> Node:
	return {"light": lighting, "materials": materials, "ground": ground, "plants": vegetation, "people": people, "village": village, "relief": relief, "air": air}[subject]

func _add_controls() -> void:
	_status = Label.new()
	_switch_button = Button.new()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	layer.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_bottom = -22.0
	panel.offset_top = -22.0
	panel.theme = Royal.theme()
	panel.add_theme_stylebox_override("panel", Royal.card(Vector4(15, 12, 15, 12)))
	var row := HBoxContainer.new()
	panel.add_child(row)
	_add_button(row, _switch_button, _switch)
	_name_switch()
	for id: String in MOMENTS:
		var button := Button.new()
		button.text = " %s " % MOMENTS[id][0]
		_add_button(row, button, show_moment.bind(id))
	var detail := Button.new()
	detail.text = " Качество: high "
	_add_button(row, detail, func() -> void:
		_quality = QUALITIES[(QUALITIES.find(_quality) + 1) % QUALITIES.size()]
		view.set_display_preferences(_quality, false, "E")
		detail.text = " Качество: %s " % _quality)
	row.add_child(_status)

func _add_button(row: Control, button: Button, action: Callable) -> void:
	button.custom_minimum_size.y = 38.0
	button.focus_mode = Control.FOCUS_NONE
	Royal.button(button)
	button.pressed.connect(action)
	row.add_child(button)

func _options() -> Dictionary:
	var result := {}
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		result[parts[0]] = parts[1] if parts.size() > 1 else ""
	return result

func _shoot(options: Dictionary) -> void:
	var out: String = options.out
	DirAccess.make_dir_recursive_absolute(out)
	_quality = options.get("quality", "high")
	view.set_display_preferences(_quality, false, "E")
	if _tested() == null:
		printerr("GRAPHICS_TEST_FAILED needs Forward+")
		get_tree().quit(1)
		return
	var only: PackedStringArray = options.get("only", ",".join(PackedStringArray(MOMENTS.keys()))).split(",")
	view._yaw = deg_to_rad(float(options.get("turn", "0")))
	view._turn = view._yaw
	for id in only:
		show_moment(id)
		for state: String in options.get("state", "before,after").split(","):
			_tested().enabled = state == "after"
			view.set_snapshot(_frame.duplicate(true), "")
			for _index in WARM_UP:
				await get_tree().process_frame
			if options.has("time"):
				await _measure(id, state)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("%s_%s_%s.png" % [id, state, _quality]))
	print("GRAPHICS_TEST_OK ", out)
	get_tree().quit(0)

func _measure(id: String, state: String) -> void:
	var viewport := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	var gpu := 0.0
	for _index in TIMED_FRAMES:
		await get_tree().process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
	print("time %s %s %s gpu %.2f ms" % [_quality, id, state, gpu / TIMED_FRAMES])
