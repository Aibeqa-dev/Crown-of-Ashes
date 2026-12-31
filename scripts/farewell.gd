extends Control
## A short farewell after a raid that took somebody's life: the world goes dark, the camera comes to the fresh grave
## and the screen names the dead. The game goes on meanwhile, so any danger to the hero ends it at once.

signal began
signal ended

const Royal = preload("res://art/royal/royal.gd")
const Tempers = preload("res://scripts/tempers.gd")
## Names of men that end like names of women.
const MEN := ["Савва", "Никита", "Илья", "Лука", "Фома", "Кузьма", "Данила", "Добрыня", "Гаврила", "Фока"]
const WOMEN := ["Гульжан"]
const MOST_NAMES := 4
# The last blow is still being heard, and the wounded get up.
const PAUSE := 2.5
# A hero who is busy for longer than this has missed the farewell.
const PATIENCE := 25.0
## Moments of the scene in seconds: the world has gone dark, the grave is seen, the words appear, they fade, the end.
const DARK := 1.0
const SEEN := 2.6
const WORDS := 3.4
const FADE := 11.0
const DARK_AGAIN := 12.6
const END := 13.6
# A blow of the fight may still come from the mouse, so the first moments cannot be skipped.
const SKIP_FROM := 2.0
const FAR := 7.5
const NEAR := 4.2
const BAR := 0.11
const MOOD := """shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float grief = 0.0;
uniform float dark = 0.0;
void fragment() {
	vec3 seen = textureLod(screen, SCREEN_UV, 0.0).rgb;
	float grey = dot(seen, vec3(0.299, 0.587, 0.114));
	// Only the grave in the light of its candles keeps its colour.
	float warm = smoothstep(0.12, 0.45, seen.r - seen.b) * (1.0 - smoothstep(0.10, 0.24, length(UV - vec2(0.5, 0.52))));
	seen = mix(seen, mix(vec3(grey), seen, mix(0.42, 1.0, warm)) * mix(vec3(0.92, 0.95, 1.04), vec3(1.0), warm), grief);
	float edge = smoothstep(0.32, 0.86, length((UV - vec2(0.5, 0.42)) * vec2(1.15, 1.0)));
	float words = smoothstep(0.5, 0.86, UV.y) * 0.72;
	seen *= 1.0 - grief * max(edge * 0.82, words);
	COLOR = vec4(mix(seen, vec3(0.012, 0.010, 0.009), dark), 1.0);
}
"""

var active := false
## Tells whether the hero has nothing more urgent on the screen.
var is_free: Callable
## Name and place of everybody whom the raid took.
var lost: Array = []

var _waits := false
var _waited := 0.0
var _time := 0.0
var _mood := ShaderMaterial.new()
var _bars: Array[ColorRect] = []
var _words: VBoxContainer
var _opening: Label
var _names: Label
var _rule: ColorRect
var _wish: Label
var _hint: Label

func setup() -> void:
	name = "Farewell"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_mood.shader = Shader.new()
	_mood.shader.code = MOOD
	var veil := ColorRect.new()
	veil.material = _mood
	_fill(veil)
	for _side in 2:
		var bar := ColorRect.new()
		bar.color = Color("030303")
		_fill(bar)
		_bars.append(bar)
	_words = Royal.column(8)
	_words.alignment = BoxContainer.ALIGNMENT_END
	_fill(_words)
	_words.anchor_bottom = 1.0 - BAR
	_words.offset_bottom = -22.0
	_opening = _line(21, Royal.DIM)
	_names = _line(58, Royal.BONE)
	_names.add_theme_font_override("font", Royal.FACE)
	_names.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.7))
	_names.add_theme_constant_override("shadow_offset_y", 3)
	_rule = ColorRect.new()
	_rule.color = Color(Royal.GOLD, 0.7)
	_rule.custom_minimum_size = Vector2(150, 1)
	_rule.size_flags_horizontal = SIZE_SHRINK_CENTER
	_rule.mouse_filter = MOUSE_FILTER_IGNORE
	_words.add_child(_rule)
	_wish = _line(18, Royal.GOLD)
	_hint = Royal.label("", 14, Color(Royal.DIM, 0.6))
	add_child(_hint)
	_hint.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT, PRESET_MODE_MINSIZE, 24)
	_hint.grow_horizontal = GROW_DIRECTION_BEGIN
	_hint.grow_vertical = GROW_DIRECTION_BEGIN
	cancel()

func _fill(part: Control) -> void:
	part.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(part)
	part.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func _line(height: int, tint: Color) -> Label:
	var line := Royal.label("", height, tint)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_words.add_child(line)
	return line

## Asks for the scene. It starts when the hero is free to watch it.
func remember(dead: Array, language: String) -> void:
	if dead.is_empty() or active:
		return
	lost = dead.duplicate(true)
	_write(language)
	_waits = true
	_waited = 0.0
	set_process(true)

## Back to the game at once, without the end of the scene.
func cancel() -> void:
	_waits = false
	hide()
	set_process(false)
	if active:
		active = false
		ended.emit()

func skip() -> void:
	if _time >= SKIP_FROM and _time < FADE:
		_time = FADE

## Where the camera looks at this moment: x and y of the place and the size of the picture. INF leaves it with the hero.
func gaze() -> Vector3:
	if _time < DARK:
		return Vector3.INF
	var share := smoothstep(DARK, END, _time)
	var from := Vector2(lost[0].x, lost[0].y)
	var to := Vector2(lost[-1].x, lost[-1].y)
	var place := from.lerp(to, share)
	return Vector3(place.x, place.y, lerpf(FAR, NEAR, share))

func _process(delta: float) -> void:
	if _waits:
		_waited += delta
		if _waited > PATIENCE:
			cancel()
		elif _waited >= PAUSE and is_free.call():
			_waits = false
			active = true
			_time = 0.0
			_show(0.0)
			show()
			began.emit()
		return
	_time += delta
	if _time >= END:
		cancel()
		return
	_show(_time)

func _show(time: float) -> void:
	var dark := smoothstep(0.0, DARK, time) - smoothstep(DARK + 0.4, SEEN, time) + smoothstep(FADE + 0.4, DARK_AGAIN, time)
	_mood.set_shader_parameter("dark", clampf(dark, 0.0, 1.0))
	_mood.set_shader_parameter("grief", 1.0 if time >= DARK else 0.0)
	var closed := smoothstep(0.0, DARK, time) * BAR
	_bars[0].anchor_bottom = closed
	_bars[1].anchor_top = 1.0 - closed
	var spoken := 1.0 - smoothstep(FADE, FADE + 0.9, time)
	_opening.modulate.a = smoothstep(WORDS, WORDS + 1.2, time)
	_names.modulate.a = smoothstep(WORDS + 0.9, WORDS + 2.4, time)
	_rule.modulate.a = _names.modulate.a
	_wish.modulate.a = smoothstep(WORDS + 2.6, WORDS + 3.8, time)
	_words.modulate.a = spoken
	_hint.modulate.a = smoothstep(SKIP_FROM, SKIP_FROM + 1.0, time) * spoken

func _write(language: String) -> void:
	var ru := language == "ru"
	var names := PackedStringArray()
	for dead: Dictionary in lost.slice(0, MOST_NAMES):
		names.append(str(dead.name))
	_names.text = ", ".join(names)
	_names.add_theme_font_size_override("font_size", 58 if names.size() < 3 else 40)
	if lost.size() > MOST_NAMES:
		_names.text += (" и ещё %d" if ru else " and %d more") % (lost.size() - MOST_NAMES)
	if not ru:
		_opening.text = "Today this world was left by"
		_wish.text = "May the earth rest lightly on them"
	elif lost.size() > 1:
		_opening.text = "Сегодня из мира ушли"
		_wish.text = "Пусть земля им будет пухом"
	else:
		var woman := is_woman(names[0])
		_opening.text = "Сегодня из мира ушла" if woman else "Сегодня из мира ушёл"
		_wish.text = "Пусть земля ей будет пухом" if woman else "Пусть земля ему будет пухом"
	if lost.size() == 1:
		var epitaph := Tempers.epitaph(lost[0].get("temper", ""), language)
		if not epitaph.is_empty():
			_wish.text = "%s. %s" % [epitaph, _wish.text]
	_hint.text = "Пробел: пропустить" if ru else "Space: skip"

static func is_woman(person: String) -> bool:
	return person in WOMEN or (person.ends_with("а") or person.ends_with("я")) and person not in MEN
