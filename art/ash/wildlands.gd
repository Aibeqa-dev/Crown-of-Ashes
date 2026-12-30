extends Node3D

const World = preload("res://scripts/world_system.gd")
const WorldScene = preload("res://World3D.tscn")
const Settings = preload("res://scripts/settings_system.gd")
const Royal = preload("res://art/royal/royal.gd")

const Calendar = preload("res://scripts/game_calendar.gd")
const SEED := 1848
const TIMES := [38.0, 93.0, 129.0, Calendar.YEAR_SECONDS - Calendar.SEASON_SECONDS + 349.0]
const LABELS := ["Ясно", "Дождь", "Гроза", "Снег", "Удар киркой", "Рубка", "Локация"]
const PLACES := ["ruins", "old_camp"]
const Library = preload("res://scripts/sound_library.gd")

var view := WorldScene.instantiate()
var mode := 0
var site := 0
var _elapsed := 0.0
var _serial := 0
var _swinging := false
var _frame := {
	"players": {"hero": {"x": 1.25, "y": 1.0, "held_item": "pickaxe", "facing_x": 1.0}},
	"sites": {"preview": {"kind": "ruins", "x": 0.0, "y": -1.35, "opened": false}},
	"game_time": 0.0,
}
var _sound := AudioStreamPlayer.new()
var _buttons: Array[Button] = []

func _ready() -> void:
	var settings := Settings.new()
	add_child(settings)
	settings.load_settings()
	add_child(view)
	view.setup(World.new(SEED))
	view.set_display_preferences(settings.values.effects, settings.values.reduce_motion, "E")
	view.zoom_by(3.0)
	view.snap_focus(Vector2.ZERO)
	_sync_preview()
	_add_controls()
	add_child(_sound)
	_sound.bus = &"SFX"
	_sound.volume_db = -7.0
	select(0)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode >= KEY_1 and event.keycode <= KEY_7:
		select(event.keycode - KEY_1)
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	_elapsed += delta
	_frame.game_time += delta
	view._calendar = _preview_time()

func select(index: int) -> void:
	if index < 0 or index >= LABELS.size():
		return
	if index < TIMES.size():
		mode = index
		_elapsed = 0.0
		view.weather.restart_thunder()
		view._calendar = _preview_time()
		for i in TIMES.size():
			_buttons[i].set_pressed_no_signal(i == mode)
	elif index == 6:
		site = (site + 1) % PLACES.size()
		_frame.sites.preview.kind = PLACES[site]
		_sync_preview()
	elif not _swinging:
		_strike(index == 4)

func _add_controls() -> void:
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
	for i in LABELS.size():
		var button := Button.new()
		button.text = " %d  %s " % [i + 1, LABELS[i]]
		button.custom_minimum_size.y = 38.0
		Royal.button(button)
		button.add_theme_stylebox_override("pressed", Royal.tone("ember", Vector4(10, 5, 10, 5)))
		button.toggle_mode = i < TIMES.size()
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(select.bind(i))
		row.add_child(button)
		_buttons.append(button)

func _preview_time() -> float:
	var day := floori(TIMES[mode] / Calendar.DAY_SECONDS)
	return TIMES[mode] + fposmod(_elapsed, 22.0) + view.weather.phase_shift(day)

func _sync_preview() -> void:
	var snapshot := _frame.duplicate(true)
	snapshot.calendar_time = _preview_time()
	view.set_snapshot(snapshot, "hero")

func _strike(stone: bool) -> void:
	_swinging = true
	var target := Vector2(World.START_STONE[0] if stone else World.START_WOOD[0])
	var facing := 1.0 if stone else -1.0
	var actor: Dictionary = _frame.players.hero
	actor.x = target.x - facing * 0.73
	actor.y = target.y
	actor.facing_x = facing
	actor.held_item = "pickaxe" if stone else "axe"
	actor.swing = true
	_sync_preview()
	var hero: Dictionary = view._entities["players:hero"]
	var node: Node3D = hero.node
	node.position = Vector3(actor.x, 0.0, actor.y)
	hero.travel_length = 0.0
	hero.move_hold = 0.0
	await get_tree().create_timer(0.31).timeout
	_serial += 1
	actor.swing = false
	var cue := "stone-hit" if stone else "wood-chop"
	_frame.sound_events = [{"id": _serial, "cue": cue, "position": target}]
	_sync_preview()
	_frame.erase("sound_events")
	if DisplayServer.get_name() != "headless":
		_sound.stream = Library.cue(cue)
		_sound.play()
	await get_tree().create_timer(0.43).timeout
	_swinging = false
