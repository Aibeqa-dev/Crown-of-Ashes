extends Control
## What a new player sees first: darkness, the question about the training, then eyes that open slowly,
## while the hero gets up from the ground and the camera backs away.

signal answered(wants_training: bool)
signal wake_requested
signal finished

const Royal = preload("res://art/royal/royal.gd")
const Frame = preload("res://scripts/launch_menu.gd")
const Drifts = preload("res://scripts/snow_drifts.gd")
# Moments of the opening eyes and how far they are open. The hero blinks twice.
const BLINKS: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.55, 0.24), Vector2(0.85, 0.03), Vector2(1.45, 0.55), Vector2(1.70, 0.12), Vector2(2.60, 1.5)]
const EYES_SECONDS := 2.6
const WAKE_AT := 1.9
# A host that never answers must not leave the player in the dark.
const PATIENCE := 12.0
const CLOSE_UP := 1.7
const STANDING := 3.8
const EYES := """shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float open = 0.0;
void fragment() {
	float side = abs(UV.x - 0.5) * 2.0;
	float gap = max(open * (1.0 - 0.42 * side * side), 0.0001) * 0.5;
	float lid = smoothstep(gap * 0.72, gap * 1.12, abs(UV.y - 0.5));
	float haze = clamp(1.3 - open, 0.0, 1.0);
	vec3 seen = textureLod(screen, SCREEN_UV, haze * 4.5).rgb;
	COLOR = vec4(mix(seen, vec3(0.012, 0.010, 0.009), max(lid, 1.0 - smoothstep(0.0, 0.12, open))), 1.0);
}
"""

var language := "ru"
var active := false
var reduced_motion := false
# Set by the game: the pose of the own hero in the last snapshot.
var stage := ""
var question: Control
var accept_button: Button
var decline_button: Button

var _eyes: ColorRect
var _title: Label
var _note: Label
var _asking := false
var _opened := 0.0
var _waited := 0.0
var _rising := -1.0
var _asked_to_wake := false

func setup(selected_language: String) -> void:
	name = "PrologueUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Royal.theme()
	mouse_filter = MOUSE_FILTER_STOP
	_eyes = ColorRect.new()
	_eyes.mouse_filter = MOUSE_FILTER_IGNORE
	var look := ShaderMaterial.new()
	look.shader = Shader.new()
	look.shader.code = EYES
	_eyes.material = look
	add_child(_eyes)
	_eyes.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	question = CenterContainer.new()
	question.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(question)
	question.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.custom_minimum_size.x = 580.0
	card.add_theme_stylebox_override("panel", Royal.card(Vector4(40, 28, 40, 34)))
	question.add_child(card)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	card.add_child(content)
	content.add_child(Royal.image("insignia", Vector2(320, 56)))
	_title = Frame.label("", 27, Royal.BONE)
	_title.add_theme_font_override("font", Royal.FACE)
	_note = Frame.label("", 16, Royal.DIM)
	for line: Label in [_title, _note]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(line)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	content.add_child(row)
	accept_button = Frame.primary_button(54)
	decline_button = Frame.button("", 54)
	for choice: Button in [accept_button, decline_button]:
		Royal.button(choice, choice == accept_button, true)
		choice.add_theme_font_size_override("font_size", 18)
		choice.size_flags_horizontal = SIZE_EXPAND_FILL
		choice.pressed.connect(_answer.bind(choice == accept_button))
		row.add_child(choice)
	set_language(selected_language)
	hide()

func _ready() -> void:
	set_process(active)

func set_language(selected_language: String) -> void:
	language = selected_language
	var ru := language == "ru"
	_title.text = "Желаете ли Вы пройти обучение?" if ru else "Would you like to take the training?"
	_note.text = "Игра покажет, что делать: одно задание за другим. Начать обучение можно и позже, в меню игры (Esc)." if ru \
		else "The game will show what to do, one task at a time. You can also start it later from the game menu (Esc)."
	accept_button.text = "Да, показать" if ru else "Yes, show me"
	decline_button.text = "Нет, разберусь" if ru else "No, I will manage"

## Closes the eyes. Without the question the hero wakes up at once.
func begin(ask: bool) -> void:
	active = true
	_asking = ask
	_opened = 0.0
	_waited = 0.0
	_rising = -1.0
	_asked_to_wake = false
	stage = ""
	question.visible = ask
	_show_eyes(0.0)
	show()
	set_process(true)
	if ask:
		accept_button.grab_focus.call_deferred()

## Black until the first snapshot tells whether the hero is asleep, so that the world does not flash up before the question.
func cover() -> void:
	question.hide()
	_show_eyes(0.0)
	show()

func cancel() -> void:
	active = false
	hide()
	set_process(false)

## The hero stands, or the camera is still close to the ground.
func hides_the_game() -> bool:
	return active

## How much of the world the camera takes in while the hero gets up.
func zoom() -> float:
	return lerpf(CLOSE_UP, STANDING, smoothstep(0.35, 1.0, maxf(0.0, _rising) / Drifts.WAKE_SECONDS))

func _answer(wants_training: bool) -> void:
	if not _asking:
		return
	_asking = false
	question.hide()
	get_viewport().gui_release_focus()
	answered.emit(wants_training)

func _process(delta: float) -> void:
	if _asking:
		return
	_waited += delta
	# The eyes open when the host has laid the hero down.
	if stage.is_empty() and _rising < 0.0 and _waited < PATIENCE:
		return
	_opened += delta
	_show_eyes(_opened)
	if _opened >= WAKE_AT and not _asked_to_wake:
		_asked_to_wake = true
		wake_requested.emit()
	if stage == Drifts.WAKE:
		_rising = maxf(_rising, 0.0)
	elif stage.is_empty() and _rising < 0.0:
		_rising = Drifts.WAKE_SECONDS
	if _rising >= 0.0:
		_rising += delta
	if _opened >= EYES_SECONDS and (_waited >= PATIENCE or (_rising > 0.0 and stage != Drifts.WAKE)):
		cancel()
		finished.emit()

func _show_eyes(time: float) -> void:
	var open := 1.5 * smoothstep(0.0, EYES_SECONDS, time)
	if not reduced_motion:
		for index in BLINKS.size() - 1:
			if time >= BLINKS[index].x:
				open = lerpf(BLINKS[index].y, BLINKS[index + 1].y, smoothstep(BLINKS[index].x, BLINKS[index + 1].x, time))
	_eyes.visible = open < 1.49
	(_eyes.material as ShaderMaterial).set_shader_parameter("open", open)
