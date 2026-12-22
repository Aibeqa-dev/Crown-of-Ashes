extends RefCounted
## Common palette, glyphs and frames for Crown of Ashes.
const INK := Color("181a19")
const SURFACE := Color("2c2d29")
const EDGE := Color("71634c")
const GOLD := Color("e4c087")
const BONE := Color("f4ebd9")
const DIM := Color("c6c4b8")
const ACTIVE := Color("514333")
const FACE = preload("res://art/royal/Merriweather_700Bold.ttf")

static func flat(fill: Color, edge: Color, width: int, margins := Vector4.ZERO, radius := 5) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(width)
	s.set_corner_radius_all(mini(radius, 2))
	pad(s, margins)
	return s

static func pad(s: StyleBox, margins: Vector4) -> void:
	s.content_margin_left = margins.x
	s.content_margin_top = margins.y
	s.content_margin_right = margins.z
	s.content_margin_bottom = margins.w

static func card(margins: Vector4) -> StyleBoxTexture:
	var box := frame("iron", margins)
	box.set_texture_margin_all(25)
	box.set_expand_margin_all(5)
	return box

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

static func frame(id: String, margins: Vector4) -> StyleBoxTexture:
	var f := StyleBoxTexture.new()
	f.texture = icon(id)
	f.set_texture_margin_all(18)
	pad(f, margins)
	return f

static func button(b: Button, primary := false, large := false) -> void:
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var p := Vector4(23,7,23,7) if large else Vector4(11,4,11,4)
	var states := ["normal", "hover", "pressed", "hover_pressed"]
	for i in 4:
		var box := frame("oath" if primary else "steel",p)
		box.modulate_color = [Color.WHITE,Color(1.34,1.29,1.19),Color(.82,.76,.71),Color(1.12,1.05,.93)][i]
		b.add_theme_stylebox_override(states[i], box)
		b.add_theme_color_override("font_color" if i==0 else "font_"+states[i]+"_color", BONE if i==0 or primary else GOLD)
	b.add_theme_color_override("font_focus_color",BONE)
	b.add_theme_color_override("font_disabled_color",Color("a7a499"))
	b.add_theme_stylebox_override("focus",flat(Color.TRANSPARENT,GOLD,1))
	b.add_theme_stylebox_override("disabled",flat(Color("202120"),Color("47443c"),1,p))
	if large:
		b.add_theme_font_override("font",FACE)
		b.add_theme_font_size_override("font_size",20)
		b.add_theme_constant_override("h_separation",18)

static func theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 15
	for kind in ["Button","Label","LineEdit","OptionButton","CheckButton","PopupMenu","TooltipLabel"]:
		t.set_color("font_color",kind,BONE)
	for kind in ["Button","LineEdit","OptionButton"]:
		t.set_stylebox("normal",kind,flat(SURFACE,EDGE,1,Vector4(10,6,10,6)))
		t.set_stylebox("focus",kind,flat(Color.TRANSPARENT,GOLD,1))
		t.set_stylebox("hover",kind,flat(ACTIVE,GOLD,1,Vector4(10,6,10,6)))
		t.set_stylebox("pressed",kind,flat(ACTIVE,GOLD,1,Vector4(10,6,10,6)))
	t.set_stylebox("focus","LineEdit",flat(INK,GOLD,1,Vector4(10,6,10,6)))
	t.set_color("caret_color","LineEdit",GOLD)
	for kind in ["TooltipPanel","PopupMenu","PanelContainer"]:
		t.set_stylebox("panel",kind,card(Vector4(10,7,10,7)))
	t.set_stylebox("hover","PopupMenu",flat(ACTIVE,GOLD,1))
	for kind in ["HSeparator","VSeparator"]:
		var line := StyleBoxLine.new()
		line.color = EDGE
		line.vertical = kind == "VSeparator"
		t.set_stylebox("separator", kind, line)
	for kind in ["Button","OptionButton","CheckButton","CheckBox","LineEdit","ItemList","PopupMenu","SpinBox"]:
		t.set_color("font_disabled_color",kind,Color("aaa69a"))
		t.set_color("font_hover_color",kind,GOLD)
		t.set_color("font_pressed_color",kind,BONE)
		t.set_color("font_focus_color",kind,BONE)
		t.set_color("font_selected_color",kind,BONE)
		t.set_color("font_hover_pressed_color",kind,GOLD)
		t.set_color("selection_color",kind,Color("775333"))
	t.set_stylebox("normal","LineEdit",flat(Color("111312"),EDGE,1,Vector4(9,5,9,5)))
	t.set_color("font_placeholder_color","LineEdit",DIM)
	t.set_stylebox("disabled","Button", flat(Color("212321"),Color("49463d"),1,Vector4(8,4,8,4)))
	t.set_stylebox("panel","ItemList",flat(Color("101312"),EDGE,1,Vector4(6,6,6,6)))
	for state in ["selected","selected_focus","hovered","hovered_selected","hovered_selected_focus"]:
		t.set_stylebox(state,"ItemList",flat(ACTIVE,GOLD,1))
	for kind in ["HScrollBar","VScrollBar"]:
		t.set_stylebox("scroll",kind,flat(Color("111312"),EDGE,0,Vector4(4,4,4,4)))
		for state in ["grabber","grabber_highlight","grabber_pressed"]:
			t.set_stylebox(state,kind,flat(EDGE if state=="grabber" else GOLD,EDGE,0,Vector4(4,4,4,4)))
	t.set_stylebox("background","ProgressBar",flat(INK,EDGE,1))
	t.set_stylebox("fill","ProgressBar",flat(Color("9c7641"),GOLD,1))
	t.set_color("font_color","ProgressBar",BONE)
	return t
