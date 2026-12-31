extends RefCounted
## Common palette, glyphs and frames for Crown of Ashes. Every window takes its look from here.

const SoftBox = preload("res://art/royal/soft_box.gd")
const FadeLine = preload("res://art/royal/fade_line.gd")
const INK := Color("1b1715")
const SURFACE := Color("352d27")
const EDGE := Color("7d6748")
const GOLD := Color("ecc88c")
const BONE := Color("f7efdf")
const DIM := Color("cdc4b4")
const ACTIVE := Color("5a4530")
const WELL := Color("120f0ed9")
const FADED := Color("a59c8f")
const FACE = preload("res://art/royal/Merriweather_700Bold.ttf")

const PANEL_RADIUS := 20.0
const CARD_RADIUS := 13
const BUTTON_RADIUS := 11.0
const SLOT_RADIUS := 11
const CHIP_RADIUS := 7

## Upper colour, lower colour, rim and light on the upper edge of a button in each state.
const TONES := {
	"plain": [Color("453a31"), Color("2f2721"), Color("8c734f8c"), 0.16],
	"plain_hover": [Color("5e4d3b"), Color("41342a"), Color("ecc88ccc"), 0.26],
	"plain_down": [Color("2b2420"), Color("382e26"), Color("ecc88c99"), 0.0],
	"ember": [Color("bf5a3d"), Color("85301f"), Color("f0b98199"), 0.38],
	"ember_hover": [Color("d66d4b"), Color("9d3b27"), Color("ffd9a5e0"), 0.5],
	"ember_down": [Color("7c2c1d"), Color("973a27"), Color("f0b98199"), 0.0],
	"gold": [Color("8a6531"), Color("5e4220"), Color("f3cf92cc"), 0.4],
	"quiet": [Color.TRANSPARENT, Color.TRANSPARENT, Color("ecc88c01"), 0.0],
	"quiet_hover": [Color("ecc88c2e"), Color("ecc88c14"), Color("ecc88c40"), 0.0],
	"off": [Color("2b2622b8"), Color("241f1cb8"), Color("6b5d4a4d"), 0.0],
}

static func flat(fill: Color, edge: Color, width: int, margins := Vector4.ZERO, radius := CARD_RADIUS) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.corner_detail = 10
	pad(s, margins)
	return s

static func pad(s: StyleBox, margins: Vector4) -> void:
	s.content_margin_left = margins.x
	s.content_margin_top = margins.y
	s.content_margin_right = margins.z
	s.content_margin_bottom = margins.w

## The body of a window or of a plate on the screen.
static func card(margins: Vector4, radius := PANEL_RADIUS) -> StyleBox:
	var box := SoftBox.new()
	box.radius = radius
	box.top = Color("342b25f5")
	box.bottom = Color("1a1614f7")
	box.rim = Color("c39f6985")
	box.shine = 0.2
	box.shadow = 14
	pad(box, margins)
	return box

## Keeps a window that stands on its own, outside any container, exactly as large as its content needs.
## Godot resizes a window only when its smallest size differs from the last one it saw while the window was visible.
## A window closed with a short content and opened with a long one keeps the short frame, and the rest hangs below it.
static func keep_fit(pane: Container) -> void:
	pane.pre_sort_children.connect(_fit.bind(pane))

static func _fit(pane: Container) -> void:
	var room := pane.get_parent_area_size()
	var wanted := Vector2(
		(pane.anchor_right - pane.anchor_left) * room.x + pane.offset_right - pane.offset_left,
		(pane.anchor_bottom - pane.anchor_top) * room.y + pane.offset_bottom - pane.offset_top)
	if pane.size.is_equal_approx(wanted.max(pane.get_combined_minimum_size())):
		return
	# Only a changed offset makes the engine measure the window again.
	var bottom := pane.offset_bottom
	pane.offset_bottom = bottom + 1.0
	pane.offset_bottom = bottom

## A row or a card inside a window.
static func inset(margins: Vector4, edge := Color("8c734f5c"), radius := CARD_RADIUS) -> StyleBox:
	var box := SoftBox.new()
	box.radius = radius
	box.top = Color("4539308c")
	box.bottom = Color("382e2780")
	box.rim = edge
	pad(box, margins)
	return box

static func tone(id: String, margins: Vector4, radius := BUTTON_RADIUS) -> StyleBox:
	var look: Array = TONES[id]
	var box := SoftBox.new()
	box.radius = radius
	box.top = look[0]
	box.bottom = look[1]
	box.rim = look[2]
	box.shine = look[3]
	pad(box, margins)
	return box

## A cell for an item: "" at rest, "hover" under the pointer, "held" in the hands, "picked" in a list.
static func cell(state := "") -> StyleBoxFlat:
	match state:
		"hover": return flat(Color("4a3c2ee0"), GOLD, 1, Vector4.ZERO, SLOT_RADIUS)
		"held": return flat(Color("7a3a28e6"), Color("f0b981"), 2, Vector4.ZERO, SLOT_RADIUS)
		"picked": return flat(Color("6a5130d9"), GOLD, 2, Vector4.ZERO, SLOT_RADIUS)
	return flat(WELL, Color("8c734f59"), 1, Vector4.ZERO, SLOT_RADIUS)

static func list_row(fill: Color, edge: Color) -> StyleBoxFlat:
	var row := flat(fill, edge, 1, Vector4.ZERO, 9)
	row.expand_margin_left = 9
	row.expand_margin_right = 9
	return row

## A thin scroll bar that keeps a gap to the content beside it.
static func scroll_part(fill: Color, vertical: bool) -> StyleBoxFlat:
	var part := flat(fill, Color.TRANSPARENT, 0, Vector4(9, 3, 3, 3) if vertical else Vector4(3, 9, 3, 3), 3)
	if vertical:
		part.expand_margin_left = -6
	else:
		part.expand_margin_top = -6
	return part

static func bar(progress: ProgressBar, tint: Color) -> void:
	var fill := SoftBox.new()
	fill.radius = 99.0
	fill.top = tint.lightened(0.22)
	fill.bottom = tint.darkened(0.14)
	progress.show_percentage = false
	progress.add_theme_stylebox_override("background", flat(WELL, Color("8c734f40"), 1, Vector4.ZERO, 99))
	progress.add_theme_stylebox_override("fill", fill)

static func relief(id: String) -> Texture2D:
	var path := "res://art/royal/relief/" + id + ".png"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null

static func icon(id: String) -> Texture2D:
	return load("res://art/royal/" + id + ".svg") as Texture2D

static func image(id: String, extent: Vector2) -> TextureRect:
	var picture := TextureRect.new()
	var thumbnail := relief(id) if id in ["stone", "wood", "log", "firewood"] else null
	picture.texture = thumbnail if thumbnail != null else icon(id)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = extent
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture

static func symbol(b: Button, id: String, extent := 21) -> void:
	b.icon = icon(id)
	b.add_theme_color_override("icon_normal_color", Color("eadcc2"))
	b.add_theme_constant_override("icon_max_width", extent)
	b.add_theme_constant_override("h_separation", 8)

static func button(b: Button, primary := false, large := false) -> void:
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var margins := Vector4(23,7,23,7) if large else Vector4(13,4,13,4)
	faces(b, "ember" if primary else "plain", margins, 16.0 if large else BUTTON_RADIUS)
	if large:
		b.add_theme_font_override("font",FACE)
		b.add_theme_font_size_override("font_size",20)
		b.add_theme_constant_override("h_separation",18)

static func faces(b: Button, family: String, margins: Vector4, radius := BUTTON_RADIUS) -> void:
	var bright := Color("fff6df")
	var hover := tone(family + "_hover", margins, radius)
	var down := tone("ember_down" if family == "ember" else "plain_down", margins, radius)
	b.add_theme_stylebox_override("normal", tone(family, margins, radius))
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", down)
	b.add_theme_stylebox_override("hover_pressed", hover)
	b.add_theme_stylebox_override("disabled", tone("off", margins, radius))
	b.add_theme_stylebox_override("focus", flat(Color.TRANSPARENT, GOLD, 1, Vector4.ZERO, roundi(radius)))
	b.add_theme_color_override("font_color", BONE)
	for state in ["hover", "pressed", "hover_pressed", "focus"]:
		b.add_theme_color_override("font_%s_color" % state, bright)
	b.add_theme_color_override("font_disabled_color", FADED)

## The round button that closes a window.
static func close(b: Button) -> void:
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.text = ""
	b.icon = icon("close")
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", 16)
	b.custom_minimum_size = Vector2(36, 36)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	faces(b, "plain", Vector4(9, 9, 9, 9), 18.0)

static func theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 15
	for kind in ["Button","Label","LineEdit","OptionButton","CheckButton","PopupMenu","TooltipLabel"]:
		t.set_color("font_color",kind,BONE)
	var room := Vector4(12,6,12,6)
	for kind in ["Button","OptionButton"]:
		t.set_stylebox("normal",kind,tone("plain",room))
		t.set_stylebox("hover",kind,tone("plain_hover",room))
		t.set_stylebox("pressed",kind,tone("plain_down",room))
		t.set_stylebox("hover_pressed",kind,tone("plain_hover",room))
		t.set_stylebox("disabled",kind,tone("off",room))
		t.set_stylebox("focus",kind,flat(Color.TRANSPARENT,GOLD,1,Vector4.ZERO,roundi(BUTTON_RADIUS)))
	t.set_icon("arrow","OptionButton",icon("chevron"))
	t.set_constant("arrow_margin","OptionButton",10)
	for state in ["normal","hover","pressed","hover_pressed","disabled"]:
		t.set_stylebox(state,"CheckButton",inset(room))
	t.set_stylebox("focus","CheckButton",flat(Color.TRANSPARENT,GOLD,1))
	for state in ["","_disabled"]:
		t.set_icon("checked"+state,"CheckButton",icon("switch_on"))
		t.set_icon("unchecked"+state,"CheckButton",icon("switch_off"))
	t.set_color("caret_color","LineEdit",GOLD)
	for kind in ["TooltipPanel","PopupMenu","PanelContainer"]:
		var plate := card(Vector4(12,8,12,8),CARD_RADIUS)
		plate.shadow = 0
		t.set_stylebox("panel",kind,plate)
	t.set_stylebox("hover","PopupMenu",flat(ACTIVE,Color("ecc88c80"),1,Vector4.ZERO,8))
	t.set_constant("v_separation","PopupMenu",9)
	for kind in ["HSeparator","VSeparator"]:
		var line := FadeLine.new()
		line.tint = Color("a58a6099")
		line.vertical = kind == "VSeparator"
		t.set_stylebox("separator", kind, line)
	for kind in ["Button","OptionButton","CheckButton","CheckBox","LineEdit","ItemList","PopupMenu","SpinBox"]:
		t.set_color("font_disabled_color",kind,FADED)
		t.set_color("font_hover_color",kind,GOLD)
		t.set_color("font_pressed_color",kind,BONE)
		t.set_color("font_focus_color",kind,BONE)
		t.set_color("font_selected_color",kind,BONE)
		t.set_color("font_hover_pressed_color",kind,GOLD)
		t.set_color("selection_color",kind,Color("8a5a38"))
	t.set_stylebox("normal","LineEdit",flat(WELL,Color("8c734f80"),1,room,roundi(BUTTON_RADIUS)))
	t.set_stylebox("focus","LineEdit",flat(Color.TRANSPARENT,GOLD,1,room,roundi(BUTTON_RADIUS)))
	t.set_stylebox("read_only","LineEdit",flat(Color("120f0e80"),Color("8c734f40"),1,room,roundi(BUTTON_RADIUS)))
	t.set_color("font_placeholder_color","LineEdit",FADED)
	t.set_stylebox("panel","ItemList",flat(WELL,Color("8c734f66"),1,Vector4(16,9,16,9)))
	t.set_stylebox("focus","ItemList",flat(Color.TRANSPARENT,Color.TRANSPARENT,0))
	t.set_color("font_color","ItemList",DIM)
	t.set_color("guide_color","ItemList",Color.TRANSPARENT)
	t.set_constant("v_separation","ItemList",10)
	for state in ["selected","selected_focus","hovered_selected","hovered_selected_focus"]:
		t.set_stylebox(state,"ItemList",list_row(ACTIVE,Color("ecc88c99")))
	t.set_stylebox("hovered","ItemList",list_row(Color("ecc88c1f"),Color.TRANSPARENT))
	for kind in ["HScrollBar","VScrollBar"]:
		t.set_stylebox("scroll",kind,scroll_part(Color("120f0e80"),kind=="VScrollBar"))
		t.set_stylebox("grabber",kind,scroll_part(Color("8c734fcc"),kind=="VScrollBar"))
		for state in ["grabber_highlight","grabber_pressed"]:
			t.set_stylebox(state,kind,scroll_part(GOLD,kind=="VScrollBar"))
	# Godot uses the track style's minimum height to draw both parts of the slider.
	t.set_stylebox("slider","HSlider",flat(WELL,Color("8c734f66"),1,Vector4(0,4,0,4),4))
	t.set_stylebox("grabber_area","HSlider",flat(Color("c89a58"),Color.TRANSPARENT,0,Vector4.ZERO,4))
	t.set_stylebox("grabber_area_highlight","HSlider",flat(GOLD,Color.TRANSPARENT,0,Vector4.ZERO,4))
	for state in ["grabber","grabber_highlight","grabber_disabled"]:
		t.set_icon(state,"HSlider",icon("knob"))
	t.set_stylebox("background","ProgressBar",flat(WELL,Color("8c734f40"),1,Vector4.ZERO,99))
	t.set_stylebox("fill","ProgressBar",flat(Color("c08a43"),Color.TRANSPARENT,0,Vector4.ZERO,99))
	t.set_color("font_color","ProgressBar",BONE)
	var dialog := card(Vector4(20,16,20,16),16.0)
	dialog.shadow = 0
	t.set_stylebox("panel","AcceptDialog",dialog)
	var border := flat(INK,Color("c39f6985"),1,Vector4.ZERO,16)
	border.expand_margin_top = 34
	t.set_stylebox("embedded_border","Window",border)
	t.set_stylebox("embedded_unfocused_border","Window",border)
	t.set_color("title_color","Window",BONE)
	return t

## The parts that every window is built from.
static func label(text: String, size: int, tint: Color, display := false) -> Label:
	var made := Label.new()
	made.text = text
	made.add_theme_font_size_override("font_size", size)
	made.add_theme_color_override("font_color", tint)
	if display:
		made.add_theme_font_override("font", FACE)
	return made

static func wrapped(text: String, size: int, tint: Color) -> Label:
	var made := label(text, size, tint)
	made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return made

## Over the world a row and a column let the mouse through to it. Inside a window they may pass it on instead.
static func row(gap: int, filter := Control.MOUSE_FILTER_IGNORE) -> HBoxContainer:
	var made := HBoxContainer.new()
	made.mouse_filter = filter
	made.add_theme_constant_override("separation", gap)
	return made

static func column(gap: int, filter := Control.MOUSE_FILTER_IGNORE) -> VBoxContainer:
	var made := VBoxContainer.new()
	made.mouse_filter = filter
	made.add_theme_constant_override("separation", gap)
	return made

static func plate(style: StyleBox) -> PanelContainer:
	var made := PanelContainer.new()
	made.add_theme_stylebox_override("panel", style)
	return made

## Fills the screen with a window that darkens the game and takes the mouse. What goes into the result stands in the middle.
static func cover(window: Control, tint: Color) -> CenterContainer:
	window.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	window.mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = tint
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return center

## Holds a control at a point of the window's edge or middle, and `box` is counted from there.
static func pin(window: Control, control: Control, anchor: Vector2, box: Rect2) -> void:
	window.add_child(control)
	control.anchor_left = anchor.x
	control.anchor_right = anchor.x
	control.anchor_top = anchor.y
	control.anchor_bottom = anchor.y
	control.offset_left = box.position.x
	control.offset_top = box.position.y
	control.offset_right = box.end.x
	control.offset_bottom = box.end.y
	if control is PanelContainer:
		keep_fit(control)
