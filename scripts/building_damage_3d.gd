extends Node3D
## Shows what blows and fire take from buildings: a number flies up, and a bar tells how much strength is left.
## Only snapshots are compared here, so the server and the network know nothing about it.

const Economy = preload("res://scripts/economy_catalog.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const SHOWN_SECONDS := 5.0
const RUIN_SECONDS := 2.5
const FLIGHT_SECONDS := 1.3
const START_HEIGHT := 1.2
const FLIGHT_HEIGHT := 1.0
## Several raiders beat on one building at once, and fire eats it bit by bit: their numbers are added up.
const NUMBER_PAUSE := 0.4
const TRICKLE_PAUSE := 1.5
const TRICKLE := 2.0
## A building loses this much by itself every day, see simulation.gd. Nobody has to be warned of that.
const DAILY_WEAR := 2.0
const BAR_SIZE := Vector2i(84, 11)
const PIXEL := 0.00095
const LIFT := 0.45
const PRIORITY := 20
const USUAL_ZOOM := 19.2
const WHOLE := Color("e9c46a")
const WORN := Color("ee8a3c")
const FAILING := Color("e0452f")
const LOSS := Color("ff6a4d")

var _strength: Dictionary[String, float] = {}
var _sprung: Dictionary[String, bool] = {}
var _marks: Dictionary[String, Dictionary] = {}
var _numbers: Array[Dictionary] = []
var _textures: Dictionary[int, ImageTexture] = {}
var _day := -1
var _zoom := USUAL_ZOOM
var _reduced := false
var _language := "ru"

func preferences(reduced: bool, language: String) -> void:
	_reduced = reduced
	_language = language

func count() -> int:
	return _marks.size()

## A building leaves the frame both when it falls and when the hero walks away, so only a near one counts as fallen.
func observe(frame: Dictionary, entities: Dictionary, focus: Vector2, reach: float) -> void:
	var day := floori(float(frame.get("calendar_time", 0.0)) / Calendar.DAY_SECONDS)
	var wear := DAILY_WEAR * maxi(0, day - _day) if _day >= 0 else 0.0
	_day = day
	var buildings: Dictionary = frame.get("buildings", {})
	var strength: Dictionary[String, float] = {}
	var sprung: Dictionary[String, bool] = {}
	for id: String in buildings:
		var entity: Dictionary = entities.get("buildings:" + id, {})
		if entity.is_empty():
			continue
		var building: Dictionary = buildings[id]
		var hp := float(building.get("hp", 0.0))
		strength[id] = hp
		if building.has("sprung"):
			sprung[id] = true
			# A trap that has just worked is spent, not beaten.
			if not _sprung.has(id):
				continue
		var lost := float(_strength.get(id, hp)) - hp - wear
		if lost > 0.01:
			_hurt(id, lost)
		if _marks.has(id):
			var mark := _marks[id]
			mark.place = entity.node.position + Vector3.UP * (entity.extent.y + LIFT)
			mark.hp = hp
			mark.full = _full(building)
			_draw_bar(mark)
	for id: String in _marks.keys():
		if strength.has(id) or _marks[id].fallen:
			continue
		var place: Vector3 = _marks[id].place
		if not buildings.has(id) and Vector2(place.x, place.z).distance_to(focus) < reach:
			_fall(id)
		else:
			_drop(id)
	_strength = strength
	_sprung = sprung

func advance(delta: float, zoom: float) -> void:
	_zoom = zoom
	for index in range(_numbers.size() - 1, -1, -1):
		var number := _numbers[index]
		number.age += delta
		var label: Label3D = number.label
		if number.age >= FLIGHT_SECONDS:
			label.queue_free()
			_numbers.remove_at(index)
			continue
		var way: float = number.age / FLIGHT_SECONDS
		var height := START_HEIGHT if _reduced else START_HEIGHT + FLIGHT_HEIGHT * (1.0 - (1.0 - way) * (1.0 - way))
		label.position = number.from + Vector3.UP * height * zoom / USUAL_ZOOM
		label.pixel_size = zoom * PIXEL
		label.modulate.a = clampf((1.0 - way) * 2.5, 0.0, 1.0)
		label.outline_modulate.a = label.modulate.a
	for id: String in _marks.keys():
		var mark := _marks[id]
		mark.left -= delta
		mark.pause -= delta
		if mark.owed >= 0.5 and mark.pause <= (0.0 if mark.owed >= TRICKLE else NUMBER_PAUSE - TRICKLE_PAUSE):
			_fly(mark)
		if mark.left <= 0.0:
			_drop(id)
			continue
		mark.bar.position = mark.place
		mark.bar.pixel_size = zoom * PIXEL
		mark.value.pixel_size = zoom * PIXEL
		mark.bar.modulate.a = clampf(mark.left / 0.5, 0.0, 1.0)
		mark.value.modulate.a = mark.bar.modulate.a
		mark.value.outline_modulate.a = mark.bar.modulate.a

func _hurt(id: String, lost: float) -> void:
	if not _marks.has(id):
		var bar := Sprite3D.new()
		bar.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		bar.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		bar.no_depth_test = true
		# Above the flames and smoke of the same building.
		bar.render_priority = PRIORITY
		add_child(bar)
		var value := _label(23, Color("fff2d1"))
		value.offset.y = 18.0
		bar.add_child(value)
		_marks[id] = {"bar": bar, "value": value, "place": Vector3.ZERO, "hp": 0.0, "full": 1.0,
			"owed": 0.0, "pause": 0.0, "left": SHOWN_SECONDS, "fallen": false}
	_marks[id].owed += lost
	_marks[id].left = SHOWN_SECONDS

func _fall(id: String) -> void:
	var mark := _marks[id]
	mark.owed += mark.hp
	mark.hp = 0.0
	mark.fallen = true
	mark.left = RUIN_SECONDS
	_draw_bar(mark)
	mark.value.text = "Разрушено" if _language == "ru" else "Destroyed"
	mark.value.modulate = LOSS
	_fly(mark)

func _drop(id: String) -> void:
	_marks[id].bar.queue_free()
	_marks.erase(id)

func _fly(mark: Dictionary) -> void:
	var label := _label(34, LOSS)
	label.text = "−%d" % roundi(mark.owed)
	label.render_priority = PRIORITY + 4
	label.outline_render_priority = PRIORITY + 3
	label.pixel_size = _zoom * PIXEL
	add_child(label)
	# Neighbouring numbers of one building do not cover each other.
	var side := 0.28 * (_numbers.size() % 3 - 1)
	var from: Vector3 = mark.place + Vector3(side, 0.0, -side)
	label.position = from + Vector3.UP * START_HEIGHT * _zoom / USUAL_ZOOM
	_numbers.append({"label": label, "age": 0.0, "from": from})
	mark.owed = 0.0
	mark.pause = NUMBER_PAUSE

func _draw_bar(mark: Dictionary) -> void:
	var share := clampf(mark.hp / mark.full, 0.0, 1.0)
	var room := BAR_SIZE.x - 4
	var fill := 0 if mark.hp <= 0.0 else clampi(roundi(room * share), 1, room)
	if not _textures.has(fill):
		var image := Image.create_empty(BAR_SIZE.x, BAR_SIZE.y, false, Image.FORMAT_RGBA8)
		image.fill(Color("201915"))
		image.fill_rect(Rect2i(2, 2, room, BAR_SIZE.y - 4), Color("4a3a30"))
		image.fill_rect(Rect2i(2, 2, fill, BAR_SIZE.y - 4), WHOLE if share > 0.6 else WORN if share > 0.3 else FAILING)
		_textures[fill] = ImageTexture.create_from_image(image)
	mark.bar.texture = _textures[fill]
	mark.value.text = "%d / %d" % [ceili(mark.hp), roundi(mark.full)]

func _full(building: Dictionary) -> float:
	var design: Resource = Economy.BUILDINGS.get(building.get("type", ""))
	return maxf(1.0, float(building.get("max_hp", design.hit_points if design != null else 100.0)))

func _label(font_size: int, color: Color) -> Label3D:
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = PRIORITY + 2
	label.outline_render_priority = PRIORITY + 1
	label.font_size = font_size
	label.outline_size = 7
	label.modulate = color
	return label
