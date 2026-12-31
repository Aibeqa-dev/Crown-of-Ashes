extends Button
## A saved world in the menu: the season, the title and how far it has come. The large red one continues the last game.

const Royal = preload("res://art/royal/royal.gd")

var _season: TextureRect
var _kicker: Label
var _title: Label
var _facts: Label
var _time: Label
var _bright := false

func setup(bright: bool) -> void:
	_bright = bright
	custom_minimum_size.y = 113 if bright else 78
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var row := Royal.row(18)
	add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 20
	row.offset_right = -20
	_season = Royal.image("game", Vector2(38, 38))
	row.add_child(_season)
	var words := Royal.column(3)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	if bright:
		_kicker = _line(words, 23, Color("fff6df"), true)
	_title = _line(words, 17 if bright else 20, Color("ffe3bd") if bright else Royal.BONE, not bright)
	_facts = _line(words, 15, Color("ffdcc0") if bright else Royal.DIM)
	_time = Royal.label("", 14, Royal.DIM)
	_time.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_time)
	mark(false)

func _line(parent: Control, extent: int, tint: Color, display := false) -> Label:
	var made := Royal.label("", extent, tint, display)
	made.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(made)
	return made

func present(kicker: String, title: String, facts: String, time: String, season: String) -> void:
	if _bright:
		_kicker.text = kicker
	_title.text = title
	_facts.text = facts
	_time.text = time
	_time.visible = not time.is_empty()
	_season.texture = Royal.icon("season_" + season if not season.is_empty() else "game")

## The chosen card of a list has a golden rim.
func mark(chosen: bool) -> void:
	if _bright:
		Royal.faces(self, "ember", Vector4.ZERO, 14.0)
		return
	Royal.faces(self, "plain", Vector4.ZERO, 14.0)
	var rest := Royal.inset(Vector4.ZERO, Royal.GOLD if chosen else Color("8c734f5c"), 14)
	add_theme_stylebox_override("normal", rest)
