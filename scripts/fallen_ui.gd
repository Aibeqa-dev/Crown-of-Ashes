extends Control
## What a player sees when heroes fall: the own countdown, and a mark over every fallen friend,
## or wounded defender, which stays at the edge of the screen while the friend is out of view.

const Royal = preload("res://art/royal/royal.gd")
const Fallen = preload("res://scripts/fallen_heroes.gd")
const GIVE_UP_SECONDS := 1.5
# Marks of distant friends stay on an oval that keeps clear of the panels and the small map.
const EDGE_GAP := Vector2(230, 140)
const MARK_LIFT := 30.0
const RING := 23.0
const PLATE := Vector2(430, 84)
const DANGER := Color("e5563c")
const HELP := Color("8fc46a")

signal gave_up

var language := "ru"
var own_id := ""
var give_up_key := "E"
# Returns the place of a fallen hero on the map as a point above the ground.
var place_of: Callable
var camera: Camera3D
var records := {}
var own_place := Vector2.ZERO

var _shade: TextureRect
var _held := 0.0
var _armed := false

func setup(selected_language: String) -> void:
	name = "FallenUI"
	language = selected_language
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var red := Gradient.new()
	red.offsets = PackedFloat32Array([0.45, 1.0])
	red.colors = PackedColorArray([Color("5e0d0800"), Color("5e0d08c8")])
	var round_shade := GradientTexture2D.new()
	round_shade.gradient = red
	round_shade.fill = GradientTexture2D.FILL_RADIAL
	round_shade.fill_from = Vector2(0.5, 0.5)
	round_shade.fill_to = Vector2(1.0, 1.0)
	_shade = TextureRect.new()
	_shade.texture = round_shade
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.show_behind_parent = true
	_shade.hide()
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func refresh(fallen: Dictionary, id: String, own_point: Vector2) -> void:
	if not fallen.has(id):
		_held = 0.0
		_armed = false
	records = fallen.duplicate(true)
	own_id = id
	own_place = own_point
	visible = not records.is_empty()
	_shade.visible = records.has(id)

func is_down() -> bool:
	return records.has(own_id)

## A key that was already down at the moment of the fall does not count.
func hold_give_up(pressed: bool, delta: float) -> void:
	if not is_down():
		return
	if not pressed:
		_armed = true
		_held = 0.0
	elif _armed:
		_held += delta
		if _held >= GIVE_UP_SECONDS:
			_armed = false
			_held = 0.0
			gave_up.emit()

func _process(delta: float) -> void:
	if not visible:
		return
	# Between two snapshots the numbers go on by themselves.
	for record: Dictionary in records.values():
		if record.helped:
			record.lifted = minf(1.0, float(record.lifted) + delta / Fallen.LIFT_SECONDS)
		else:
			record.left = maxf(0.0, float(record.left) - delta * (Fallen.CARRIED_BLEEDING if record.get("carried", false) else 1.0))
	queue_redraw()

func _draw() -> void:
	for id: String in records:
		if id == own_id:
			_draw_own(records[id])
		elif is_instance_valid(camera) and place_of.is_valid():
			_draw_friend(id, records[id])

func _draw_own(record: Dictionary) -> void:
	var box := Rect2(Vector2(size.x * 0.5 - PLATE.x * 0.5, size.y * 0.5 + 88.0), PLATE)
	draw_style_box(Royal.flat(Color("241512f0"), Color("d4795cb0"), 1, Vector4.ZERO, Royal.CARD_RADIUS), box)
	_draw_ring(box.position + Vector2(44, PLATE.y * 0.5), record)
	var left := box.position.x + 84.0
	var wide := PLATE.x - 98.0
	var title := _t("Вас поднимают", "You are being helped up") if record.helped else _t("Вы ранены", "You are down")
	if record.get("carried", false):
		title = _t("Вас несут на руках", "A friend carries you")
	draw_string(Royal.FACE, Vector2(left, box.position.y + 33.0), title, HORIZONTAL_ALIGNMENT_LEFT, wide, 21, Color("ffd0b5"))
	var advice := _t("Держитесь. Удерживайте %s, чтобы сдаться", "Hold on. Hold %s to give up") % give_up_key
	draw_string(get_theme_default_font(), Vector2(left, box.position.y + 60.0), advice, HORIZONTAL_ALIGNMENT_LEFT, wide, 15, Royal.DIM)
	if _held > 0.0:
		draw_rect(Rect2(left, box.position.y + 68.0, wide * _held / GIVE_UP_SECONDS, 3.0), DANGER)

func _draw_friend(id: String, record: Dictionary) -> void:
	var place: Vector3 = place_of.call(id, record)
	var at := camera.unproject_position(place) + Vector2.UP * MARK_LIFT
	var middle := size * 0.5
	var share := ((at - middle) / (middle - EDGE_GAP)).length()
	if share > 1.0:
		var way := (at - middle).normalized()
		at = middle + (at - middle) / share
		var side := way.orthogonal()
		draw_colored_polygon(PackedVector2Array([at + way * (RING + 17.0), at + way * (RING + 5.0) + side * 9.0, at + way * (RING + 5.0) - side * 9.0]), DANGER)
		# A friend in view has a nameplate of their own.
		var caption := _t("%s · %d м", "%s · %d m") % [record.name, roundi(own_place.distance_to(Vector2(record.x, record.y)))]
		var font := get_theme_default_font()
		var line := at + Vector2(-110, RING + 21.0)
		draw_string_outline(font, line, caption, HORIZONTAL_ALIGNMENT_CENTER, 220, 16, 6, Royal.INK)
		draw_string(font, line, caption, HORIZONTAL_ALIGNMENT_CENTER, 220, 16, Color("ffd0b5"))
	_draw_ring(at, record)

func _draw_ring(at: Vector2, record: Dictionary) -> void:
	var tint := HELP if record.helped else DANGER
	var share := float(record.lifted) if record.helped else float(record.left) / float(record.get("wait", Fallen.BLEED_SECONDS))
	draw_circle(at, RING + 4.0, Color("1b1715e6"))
	draw_arc(at, RING, 0.0, TAU, 48, Color("ffffff2a"), 5.0, true)
	if share > 0.0:
		draw_arc(at, RING, -PI * 0.5, -PI * 0.5 + TAU * share, 48, tint, 5.0, true)
	var text := "+" if record.helped else str(ceili(float(record.left)))
	draw_string(get_theme_default_font(), at + Vector2(-RING, 8.0), text, HORIZONTAL_ALIGNMENT_CENTER, RING * 2.0, 22, Royal.BONE)

func _t(russian: String, english: String) -> String:
	return russian if language == "ru" else english
