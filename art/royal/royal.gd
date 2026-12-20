extends RefCounted
## Common palette, glyphs and frames for Crown of Ashes.
const INK := Color("0d252e")
const SURFACE := Color("1b404a")
const EDGE := Color("507577")
const GOLD := Color("ffd087")
const BONE := Color("fff1d5")
const DIM := Color("b3ced0")
const ACTIVE := Color("21595d")
const FACE = preload("res://art/royal/Merriweather_700Bold.ttf")

static func flat(fill: Color, edge: Color, width: int, margins := Vector4.ZERO, radius := 5) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	pad(s, margins)
	return s

static func pad(s: StyleBox, margins: Vector4) -> void:
	s.content_margin_left = margins.x
	s.content_margin_top = margins.y
	s.content_margin_right = margins.z
	s.content_margin_bottom = margins.w

static func card(margins: Vector4) -> StyleBoxFlat:
	var s := flat(INK, Color("bd945b"), 1, margins, 8)
	s.set_border_width(SIDE_TOP, 3)
	s.shadow_size = 9
	s.shadow_offset = Vector2(0,4)
	s.shadow_color = Color("030f1abb")
	return s

static func icon(id: String) -> Texture2D:
	return load("res://art/royal/" + id + ".svg") as Texture2D

static func image(id: String, extent: Vector2) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = icon(id)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = extent
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture

static func symbol(b: Button, id: String, extent := 21) -> void:
	b.icon = icon(id)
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
	var p := Vector4(23,7,23,7) if large else Vector4(12,4,12,4)
	var states := ["normal", "hover", "pressed", "hover_pressed"]
	for i in 4:
		var box: StyleBox
		if large or primary:
			box = frame((["amber","lit","down","down"] if primary else ["deep","sea","dark","sea"])[i], p)
		else:
			box = flat([SURFACE,ACTIVE,Color("11343b"),ACTIVE][i], EDGE if i==0 else GOLD,1,p)
		b.add_theme_stylebox_override(states[i], box)
		b.add_theme_color_override("font_color" if i==0 else "font_"+states[i]+"_color", Color("332111") if primary else (BONE if i==0 else GOLD))
	b.add_theme_color_override("font_focus_color", Color("332111") if primary else GOLD)
	b.add_theme_color_override("font_disabled_color",Color("91a8a9"))
	b.add_theme_stylebox_override("focus",flat(Color.TRANSPARENT,Color("ffedac"),2,Vector4.ZERO,9))
	b.add_theme_stylebox_override("disabled",flat(Color("102931"),Color("37535b"),1,p))
	if large:
		b.add_theme_font_override("font",FACE)
		b.add_theme_font_size_override("font_size",21)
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
	t.set_stylebox("focus","LineEdit",flat(SURFACE,GOLD,1,Vector4(10,6,10,6)))
	t.set_color("caret_color","LineEdit",GOLD)
	for kind in ["TooltipPanel","PopupMenu","PanelContainer"]:
		t.set_stylebox("panel",kind,card(Vector4(10,7,10,7)))
	t.set_stylebox("hover","PopupMenu",flat(ACTIVE,GOLD,1))
	for kind in ["HSeparator","VSeparator"]:
		var line := StyleBoxLine.new()
		line.color = EDGE
		line.vertical = kind == "VSeparator"
		t.set_stylebox("separator", kind, line)
	return t
