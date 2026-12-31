extends Node3D
## Standalone model viewer. No network connection and no user data writes.
const View = preload("res://scripts/world_view_3d.gd")
const Models = preload("res://scripts/world_models_3d.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Motion = preload("res://scripts/asset_motion_3d.gd")
const PEOPLE := {
	"worker":"Житель", "lumberjack":"Лесоруб", "builder":"Строитель", "guard":"Стражник",
	"miner":"Шахтёр", "hunter":"Охотник", "farmer":"Земледелец", "smith":"Кузнец",
	"cook":"Повар", "medic":"Знахарь", "merchant":"Торговец", "fisher":"Рыбак",
	"commander":"Предводитель", "rival":"Разбойник", "sentry":"Часовой", "enforcer":"Громила",
	"swordsman":"Мечник", "archer":"Лучник", "captive":"Пленник", "elshibek":"Елшибек",
	"asylbek":"Асылбек", "gulzhan":"Гульжан"
}
const EXTRAS := {"gate_wide":"Широкие ворота", "gate":"Узкие ворота", "site":"Стройплощадка", "captive_cage":"Клетка"}
var models := Models.new()
var items := {}
var pivot := Node3D.new()
var camera := Camera3D.new()
const Royal = preload("res://art/royal/royal.gd")
var menu := OptionButton.new()
var clip := OptionButton.new()
var caption := Label.new()
var compare := CheckButton.new()
var index := 0
var yaw := 0.46
var pitch := 0.35
var aim := 0.83
var motion: AnimationPlayer

func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("1a2023")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d5e3f0")
	env.ambient_light_energy = 0.55
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	for spec in [[Vector3(-48, -35, 0), Color("ffe1bc"), 1.05], [Vector3(-26, 145, 0),Color("d6edff"),0.78]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = spec[0]
		light.light_color = spec[1]
		light.light_energy = spec[2]
		light.shadow_enabled = spec[2] > 1.0
		light.directional_shadow_max_distance = 15
		add_child(light)
	var floor_node := MeshInstance3D.new()
	var base := CylinderMesh.new()
	base.top_radius = 2.46
	base.bottom_radius = 2.54
	base.height = 0.085
	base.radial_segments = 96
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("464c49")
	base.material = material
	floor_node.mesh = base
	floor_node.position.y = -0.043
	add_child(floor_node)
	add_child(pivot)
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.make_current()
	for k: String in Economy.BUILDINGS:
		items[k] = Economy.BUILDINGS[k].name_ru
	items.merge(EXTRAS)
	for g: String in ["m","f"]:
		for j in 5:
			items["hero_" + g + str(j)] = ("Герой" if g == "m" else "Героиня") + "  ·  " + str(j+1)
	# smith is the ID of both a building and a profession.
	for k: String in PEOPLE:
		items["actor_" + k] = PEOPLE[k]
	items.merge({"pig":"Свинья", "chicken":"Курица", "wolf":"Волк", "deer":"Олень", "bear":"Медведь"})
	var ui := CanvasLayer.new()
	add_child(ui)
	var bar := HBoxContainer.new()
	var panel := PanelContainer.new()
	ui.add_child(panel)
	panel.theme = Royal.theme()
	panel.position = Vector2(22,20)
	panel.add_theme_stylebox_override("panel", Royal.card(Vector4(15,12,15,12)))
	panel.add_child(bar)
	bar.add_theme_constant_override("separation",10)
	var prev := Button.new()
	prev.text = "  ‹  "
	prev.pressed.connect(func(): show_item(index-1))
	bar.add_child(prev)
	for title: String in items.values(): menu.add_item(title)
	menu.item_selected.connect(show_item)
	menu.custom_minimum_size = Vector2(255,44)
	bar.add_child(menu)
	var next := Button.new()
	next.text = "  ›  "
	next.pressed.connect(func(): show_item(index+1))
	bar.add_child(next)
	compare.text = "Герой для масштаба"
	compare.button_pressed = true
	compare.toggled.connect(func(_on: bool): show_item(index))
	bar.add_child(compare)
	clip.item_selected.connect(_play)
	bar.add_child(clip)
	ui.add_child(caption)
	caption.add_theme_font_override("font",Royal.FACE)
	caption.add_theme_color_override("font_color",Royal.BONE)
	caption.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	caption.position = Vector2(24,-51)
	caption.add_theme_font_size_override("font_size",18)
	show_item(items.keys().find("tavern"))

func show_item(i: int) -> void:
	for obj in pivot.get_children():
		pivot.remove_child(obj)
		obj.queue_free()
	index = posmod(i,items.size())
	menu.select(index)
	var k := str(items.keys()[index])
	var human := k.begins_with("hero_") or k.begins_with("actor_")
	var id := k.trim_prefix("actor_") if human else str(Models.BUILDINGS.get(k,k))
	var target := float(View.BUILDING_HEIGHTS.get(k, View.FENCE_HEIGHT if k in ["gate_wide","gate"] else 0.0))
	var size := Vector2(3,1.26) if k == "gate_wide" else Vector2.ONE
	if k in Economy.BUILDINGS:
		size = Vector2(Economy.BUILDINGS[k].footprint) * (1.0 if k.ends_with("_fence") else 0.97)
	var model: Node3D
	if id in Models.ANIMAL_SCALE:
		model = models.animal_model(id)
		model.scale = Vector3.ONE * Models.ANIMAL_SCALE[id]
	elif human:
		model = _human(id)
	else:
		model = models.instantiate_model(id)
		models.fit_model(model,size,target,false,View._largest_model(k,id))
	pivot.add_child(model)
	motion = Motion.player_for(model)
	clip.clear()
	if motion:
		for key in motion.get_animation_list():
			if key != "RESET":
				clip.add_item(key)
		for n in clip.item_count:
			if clip.get_item_text(n) == "Idle": clip.select(n)
		if clip.item_count: _play(clip.selected)
	clip.visible = clip.item_count > 1
	compare.visible = not human
	if not human and compare.button_pressed:
		var reference := _human("hero_m0")
		reference.position = Vector3(size.x*.5+.235,0,.205)
		pivot.add_child(reference)
		Motion.play(Motion.player_for(reference),&"Idle",true)
	aim = 0.45 if human or target == 0.0 else 0.83
	pitch = 0.12 if human else 0.31
	camera.size = 1.32 if human else (2.98 if target > 0.0 else 2.11)
	caption.text = ("%02d / %02d     " % [index+1,items.size()]) + ("Высота 2×     " if target > 0.0 else "") + "←  →   Выбор     •     ЛКМ   Вращение     •     Колесо   Масштаб"
	_update_camera()

func _human(id: String) -> Node3D:
	var person := (load(Avatar.ART % id) as PackedScene).instantiate() as Node3D
	person.scale = Avatar.visual_scale()
	return person

func _play(i: int) -> void:
	if is_instance_valid(motion) and i >= 0:
		Motion.play(motion, StringName(clip.get_item_text(i)),true,0.08,1.0,true)

func _update_camera() -> void:
	camera.position = Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*7.0 + Vector3.UP*aim
	camera.look_at(Vector3.UP*aim)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		yaw -= event.relative.x*.009
		pitch = clampf(pitch+event.relative.y*.008,0.015,1.39)
		_update_camera()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP: camera.size = maxf(.36,camera.size/1.12)
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN: camera.size = minf(6.0,camera.size*1.12)
	elif event is InputEventKey and event.pressed:
		if event.keycode == KEY_RIGHT: show_item(index+1)
		if event.keycode == KEY_LEFT: show_item(index-1)
