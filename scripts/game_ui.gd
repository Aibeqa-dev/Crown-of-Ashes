extends Control

const RaidScenarios = preload("res://scripts/raid_scenarios.gd")

signal ui_action(action: String, value: String)

const Models = preload("res://scripts/world_models_3d.gd")
const Royal = preload("res://art/royal/royal.gd")
const INK := Royal.INK
const SURFACE := Royal.SURFACE
const EDGE := Royal.EDGE
const GOLD := Royal.GOLD
const BONE := Royal.BONE
const DIM := Royal.DIM
const DEFAULT_SIZE := 16
const Economy = preload("res://scripts/economy_catalog.gd")
const InventoryUI = preload("res://scripts/inventory_ui.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Simulation = preload("res://scripts/simulation.gd")
const Clans = preload("res://scripts/clans.gd")
const Heroes = preload("res://scripts/heroes.gd")
const SkillBar = preload("res://scripts/skill_bar.gd")
const SeasonUI = preload("res://scripts/season_ui.gd")
const WindUI = preload("res://scripts/wind_ui.gd")
const Bosses = preload("res://scripts/raid_bosses.gd")
const Engines = preload("res://scripts/siege_engines.gd")
const World = preload("res://scripts/world_system.gd")
const Fog = preload("res://scripts/fog_of_war_manager.gd")
const Sites = preload("res://scripts/expedition_sites.gd")
const RiverSites = preload("res://scripts/river_sites.gd")
const Places = preload("res://scripts/rare_places.gd")
const Village = preload("res://scripts/lost_village.gd")
const MapEvents = preload("res://scripts/map_events.gd")
const MAP_FOG_SHADER = preload("res://art/map_fog.gdshader")
const MAP_LAND_SHADER = preload("res://art/map_land.gdshader")
const Chart = preload("res://scripts/map_chart.gd")
## The tabs of the construction catalog in their order: Russian name, English name, picture.
const BUILD_CATEGORIES := {
	"homes": ["Жильё", "Homes", "house"], "hearth": ["Огонь и вода", "Fire and water", "campfire"],
	"walls": ["Забор и охрана", "Fence and lookout", "palisade"], "defense": ["Ловушки", "Traps", "spike_pit"],
	"production": ["Мастерские", "Workshops", "smithy"], "farming": ["Еда", "Food", "field"],
	"social": ["Для всей деревни", "For the whole village", "warehouse"],
}
const NEED_ALERTS := [
	["hunger", "hunger_damage", ["Вы голодны · Поешьте", "You are hungry · Eat something"],
		["Голод отнимает здоровье · Поешьте", "Hunger is draining health · Eat something"]],
	["cold", "cold_damage", ["Вам холодно · Подойдите к огню", "You are cold · Get to a fire"],
		["Холод отнимает здоровье · Подойдите к огню", "Cold is draining health · Get to a fire"]],
	["hygiene", "hygiene_damage", ["Низкая гигиена · Помойтесь или искупайтесь", "Low hygiene · Wash or bathe"],
		["Гигиена на нуле, здоровье падает · Помойтесь или искупайтесь", "Zero hygiene is draining health · Wash or bathe"]],
	["low_morale", "", ["Низкая мораль · Вы чаще промахиваетесь", "Low morale · You are more likely to miss"], []],
]
const WEATHER_NAMES := {
	"clear": ["Ясно", "Clear"], "rain": ["Дождь", "Rain"], "storm": ["Гроза", "Storm"],
	"snow": ["Снег", "Snow"], "blizzard": ["Метель", "Blizzard"],
}
const NEED_LOW_COLOR := Color("ff9a80")
const NEED_DAMAGE_COLOR := Color("ffd0b5")
const PANEL_HOTBAR_CLEARANCE := 120.0
const STARTER_TIP_HEIGHT := 77.0
## How long the experience bar stays after a gain, in seconds.
const XP_SHOWN := 3.0
const BUTTON_MARGINS := Vector4(13, 4, 13, 4)

## Cuts the map to a circle on the screen corner or to rounded corners in the map window, and draws the rim over it.
class MapLens extends Control

const RaidScenarios = preload("res://scripts/raid_scenarios.gd"):
	const RIM := Color("c39f69")
	var round := false
	var map: TerrainMap
	var rim := Control.new()

	func setup(chart: TerrainMap, is_round: bool) -> void:
		map = chart
		round = is_round
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var glass := Control.new()
		glass.name = "Glass"
		glass.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
		glass.draw.connect(func() -> void: glass.draw_colored_polygon(_shape(1.0), Color.WHITE))
		for layer: Control in [glass, rim]:
			layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(layer)
			layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		rim.draw.connect(_draw_rim)
		map.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glass.add_child(map)
		map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		map.board_changed.connect(func() -> void:
			glass.queue_redraw()
			rim.queue_redraw())

	func _has_point(point: Vector2) -> bool:
		return point.distance_to(size * 0.5) <= size.x * 0.5 if round else Rect2(Vector2.ZERO, size).has_point(point)

	func _shape(inset: float) -> PackedVector2Array:
		var area := map.board_rect if map.board_rect.has_area() else Rect2(Vector2.ZERO, size)
		area = area.grow(-inset)
		return Royal.SoftBox.outline(area, area.size.x * 0.5 if round else 14.0)

	func _draw_rim() -> void:
		var edge := _shape(1.5)
		edge.append(edge[0])
		if not round:
			rim.draw_polyline(edge, Color(RIM, 0.75), 1.5, true)
			return
		rim.draw_polyline(edge, Color("1b1715"), 7.0, true)
		rim.draw_polyline(edge, RIM, 2.5, true)
		var top := Vector2(size.x * 0.5, map.board_rect.position.y + 1.0)
		rim.draw_colored_polygon(PackedVector2Array([top + Vector2(-8, 3), top + Vector2(0, -9), top + Vector2(8, 3), top + Vector2(0, 0)]), Color("ecc88c"))

class TerrainMap extends Control

const RaidScenarios = preload("res://scripts/raid_scenarios.gd"):
	signal board_changed
	const MAX_ZOOM := 8.0
	const CLICK_ZOOM := 1.8
	const WHEEL_ZOOM := 1.25
	## A press that moves less than this is a click, not a drag.
	const DRAG_START := 5.0
	const LAND := {
		"plain": Color("93905f"), "forest": Color("435a3c"), "hill": Color("9c8359"),
		"mountain": Color("777970"), "river": Color("436c70"), "water": Color("355762"),
		"swamp": Color("5d7057"),
	}
	var world: RefCounted
	var center := Vector2i.ZERO
	# Where the camera looks, or zero to leave the mark out.
	var heading := Vector2.ZERO
	var known: Dictionary = {}
	var warnings: Dictionary = {}
	var camps: Dictionary = {}
	var engines: Array = []
	var river := {}
	var raid_way := {}
	var raid_fronts: Array = []
	var sites: Dictionary = {}
	var resident_positions: Dictionary = {}
	var identity := ""
	var radius := 26
	var show_world := false
	var zoom := 1.0
	# The tile in the middle of the window, in fractions of a tile.
	var focus := Vector2.ZERO
	## The detailed ground. Without it the map paints one plain colour per tile.
	var chart: Chart
	var chart_revision := -1
	var friends: Dictionary = {}
	var places: Dictionary = {}
	var village: Dictionary = {}
	var language := "ru"
	var fallen: Array = []
	## Open events with the time they still wait, as it is written on the map.
	var events: Dictionary = {}
	var ground: ColorRect
	var ground_material: ShaderMaterial
	var people: Control
	var _map_zero := Vector2.ZERO
	var _tile_size := 0.0
	var _pressed_at := Vector2.INF
	var _dragged := false
	var overview_texture: ImageTexture
	var overview_area := Rect2i()
	var board_rect := Rect2()
	var fog: Fog
	var fog_revision := -1
	var fog_overlay: TextureRect
	var fog_material: ShaderMaterial

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		ground = ColorRect.new()
		ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ground.show_behind_parent = true
		ground_material = ShaderMaterial.new()
		ground_material.shader = MAP_LAND_SHADER
		ground.material = ground_material
		add_child(ground)
		ground.hide()
		fog_overlay = TextureRect.new()
		fog_overlay.name = "FogOfWar"
		fog_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fog_overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fog_overlay.stretch_mode = TextureRect.STRETCH_SCALE
		fog_material = ShaderMaterial.new()
		fog_material.shader = MAP_FOG_SHADER
		fog_material.set_shader_parameter("regional",show_world)
		fog_overlay.material = fog_material
		add_child(fog_overlay)
		fog_overlay.hide()
		# Friends stay visible on ground that nobody has explored.
		people = Control.new()
		people.mouse_filter = Control.MOUSE_FILTER_IGNORE
		people.draw.connect(_draw_people)
		add_child(people)
		people.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func reset_zoom() -> void:
		zoom = 1.0
		_pressed_at = Vector2.INF
		queue_redraw()

	## Zooms so that the tile under the point stays in place.
	func zoom_at(point: Vector2, factor: float) -> void:
		if _tile_size <= 0.0:
			return
		var next := clampf(zoom * factor, 1.0, MAX_ZOOM)
		var from_middle := point - board_rect.get_center()
		focus += from_middle / _tile_size
		_tile_size *= next / zoom
		focus -= from_middle / _tile_size
		zoom = next
		queue_redraw()

	func zoom_step(factor: float) -> void:
		zoom_at(board_rect.get_center(), factor)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			if not _pressed_at.is_finite():
				return
			_dragged = _dragged or event.position.distance_to(_pressed_at) >= DRAG_START
			if _dragged and _tile_size > 0.0:
				focus -= (event.position - _pressed_at) / _tile_size
				_pressed_at = event.position
				queue_redraw()
			accept_event()
		elif event is InputEventMouseButton:
			accept_event()
			if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
				if _pressed_at.is_finite() and not _dragged:
					zoom_at(event.position, CLICK_ZOOM)
				_pressed_at = Vector2.INF
			elif not event.pressed or not board_rect.has_point(event.position):
				return
			elif event.button_index == MOUSE_BUTTON_LEFT:
				_pressed_at = event.position
				_dragged = false
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				zoom_at(event.position, 1.0 / CLICK_ZOOM)
			elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
				zoom_at(event.position, WHEEL_ZOOM)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				zoom_at(event.position, 1.0 / WHEEL_ZOOM)

	func update_map(source: RefCounted, frame: Dictionary, own_id: String, visibility: Fog = null) -> void:
		var player: Dictionary = frame.get("players", {}).get(own_id, {})
		var next_center := Vector2i(roundi(float(player.get("x", 0))), roundi(float(player.get("y", 0))))
		var next_known: Dictionary = frame.get("known_settlements", {})
		var settlement_owner: String = frame.get("settlement_owner", own_id)
		var next_warnings: Dictionary = frame.get("map_marks", {})
		var next_camps: Dictionary = frame.get("camps", {})
		var next_sites: Dictionary = frame.get("sites", {})
		# Only a change of the drawn state counts, not the rising water of a dam.
		var next_river := {}
		for id: String in frame.get("river", {}):
			next_river[id] = frame.river[id].get("state", "broken" if frame.river[id].get("broken", false) else "whole")
		var next_way: Dictionary = frame.get("raid", {}).get("way", {}) if frame.get("raid", {}).get("state", "") in ["scheduled", "active"] else {}
		var next_fronts: Array = frame.get("raid", {}).get("fronts", []) if frame.get("raid", {}).get("state") == "active" else []
		var next_engines: Array = frame.get("raid", {}).get("engines", [])
		var next_resident_positions := {}
		if show_world:
			var residents: Dictionary = frame.get("residents", {})
			for id: String in residents:
				next_resident_positions[id] = Placement.point(residents[id])
		if not frame.has("map_marks"):
			for id: String in frame.get("buildings", {}):
				var building: Dictionary = frame.buildings[id]
				if building.get("type") == "warning_sign" and float(building.get("progress", 0.0)) >= 100.0 and building.get("marked", true):
					next_warnings[id] = building
		var next_fog_revision := visibility.revision if visibility != null else -1
		var next_friends: Dictionary = frame.get("friends", {})
		var next_fallen: Array = frame.get("fallen", {}).keys()
		var next_places: Dictionary = frame.get("places", {})
		var next_village: Dictionary = frame.get("village", {})
		if friends != next_friends or fallen != next_fallen or places != next_places or village != next_village:
			places = next_places
			village = next_village
			friends = next_friends
			fallen = next_fallen
			people.queue_redraw()
		var next_events := _open_events(frame)
		if events != next_events:
			events = next_events
			people.queue_redraw()
		var next_chart_revision := chart.revision if chart != null else -1
		if world == source and center == next_center and known == next_known and warnings == next_warnings \
				and camps == next_camps and sites == next_sites and engines == next_engines and resident_positions == next_resident_positions \
				and identity == settlement_owner and river == next_river and raid_way == next_way and raid_fronts == next_fronts \
				and fog == visibility and fog_revision == next_fog_revision and chart_revision == next_chart_revision:
			return
		if world != source:
			overview_texture = null
		world = source
		center = next_center
		known = next_known
		warnings = next_warnings
		camps = next_camps
		engines = next_engines
		river = next_river
		raid_way = next_way
		raid_fronts = next_fronts
		sites = next_sites
		resident_positions = next_resident_positions
		identity = settlement_owner
		fog = visibility
		fog_revision = next_fog_revision
		chart_revision = next_chart_revision
		queue_redraw()

	func _draw() -> void:
		if world == null or size.x < 2.0 or size.y < 2.0:
			return
		var count := radius * 2 + 1
		var area := Rect2i(center - Vector2i(radius, radius), Vector2i(count, count))
		var bounds: Rect2i = world.map_bounds() if show_world else Rect2i()
		var finite := bounds.has_area()
		if finite:
			area = bounds
		var cell_size := minf(size.x / area.size.x, size.y / area.size.y)
		var board := Vector2(area.size) * cell_size
		var origin := (size - board) * 0.5
		if board_rect != Rect2(origin, board):
			board_rect = Rect2(origin, board)
			board_changed.emit()
		cell_size *= zoom
		_tile_size = cell_size
		var half_view := board / cell_size * 0.5
		focus = focus.clamp(Vector2(area.position) + half_view, Vector2(area.end) - half_view)
		# The whole map at this zoom. The window shows the part of it inside the board.
		var sheet := Rect2(board_rect.get_center() - (focus - Vector2(area.position)) * cell_size, Vector2(area.size) * cell_size)
		var map_zero := sheet.position + (Vector2.ONE * 0.5 - Vector2(area.position)) * cell_size
		_map_zero = map_zero
		var charted: bool = chart != null and chart.is_ready() and world.map_bounds() == chart.area
		ground.visible = charted
		if charted:
			ground.position = board_rect.position
			ground.size = board_rect.size
			ground_material.set_shader_parameter("tiles", chart.tiles)
			ground_material.set_shader_parameter("heights", chart.heights)
			ground_material.set_shader_parameter("origin", Vector2(area.position - chart.area.position) + (board_rect.position - sheet.position) / cell_size)
			ground_material.set_shader_parameter("extent", board / cell_size)
			_draw_buildings()
		elif overview_texture == null or overview_area != area:
			var terrain_image := Image.create_empty(area.size.x, area.size.y, false, Image.FORMAT_RGB8)
			var survey: bool = finite and world.layout_revision == World.LARGE_LAYOUT
			for y in range(area.size.y):
				for x in range(area.size.x):
					terrain_image.set_pixel(x, y, tile_color(area.position + Vector2i(x, y), survey))
			if overview_texture != null and overview_texture.get_size() == Vector2(area.size):
				overview_texture.update(terrain_image)
			else:
				overview_texture = ImageTexture.create_from_image(terrain_image)
			overview_area = area
		if not charted:
			draw_texture_rect(overview_texture, sheet, false)
		for id in known:
			var settlement: Dictionary = known[id]
			var marker := map_zero + Placement.point(settlement) * cell_size
			if not board_rect.has_point(marker):
				continue
			var tint := Color("f6d291") if id == identity else Color("dd946e")
			draw_circle(marker, 5.5, Color("252820"))
			draw_circle(marker, 3.3, tint)
		for position: Vector2 in resident_positions.values():
			var marker := (map_zero + position * cell_size).round()
			if board_rect.has_point(marker):
				draw_rect(Rect2(marker - Vector2(4, 4), Vector2(8, 8)), Color("252820"))
				draw_rect(Rect2(marker - Vector2(2.5, 2.5), Vector2(5, 5)), Color("9de0dc"))
		for warning: Dictionary in warnings.values():
			var marker := map_zero + Placement.point(warning) * cell_size
			if not board_rect.has_point(marker):
				continue
			draw_colored_polygon(PackedVector2Array([marker + Vector2(0, -7), marker + Vector2(-6, 4), marker + Vector2(6, 4)]), Color("ed9d72"))
			draw_line(marker + Vector2(0, -3), marker + Vector2(0, 1), Color("4a302a"), 1.4)
		for site: Dictionary in sites.values():
			var marker := (map_zero + Placement.point(site) * cell_size).round()
			var letter: String = Sites.MARKERS.get(site.get("kind"), "")
			if letter.is_empty() or not board_rect.has_point(marker):
				continue
			var tint := Color("a3a79d") if site.get("opened", false) else Color("ffdc91")
			draw_circle(marker, 6.5, Color("262322"))
			draw_string(ThemeDB.fallback_font, marker + Vector2(-5, 3.7), letter, HORIZONTAL_ALIGNMENT_CENTER, 10, 10, tint)
		for camp: Dictionary in camps.values():
			# Rare places and caravans have marks of their own above the fog.
			if camp.has("place") or camp.has("village") or camp.has("carts"):
				continue
			var marker := (map_zero + Placement.point(camp) * cell_size).round()
			if not board_rect.has_point(marker):
				continue
			if int(camp.get("captives", 0)) <= 0:
				var cross := Color("a3a79d") if camp.get("opened", false) else (Color("e18d74") if int(camp.get("remaining", 0)) > 0 else Color("f6d291"))
				draw_circle(marker, 6.5, Color("2c211c"))
				draw_line(marker + Vector2(-3.5, -3.5), marker + Vector2(3.5, 3.5), cross, 2.0, true)
				draw_line(marker + Vector2(3.5, -3.5), marker + Vector2(-3.5, 3.5), cross, 2.0, true)
				continue
			var outline := PackedVector2Array([marker + Vector2.UP * 7.0, marker + Vector2.RIGHT * 7.0,
				marker + Vector2.DOWN * 7.0, marker + Vector2.LEFT * 7.0])
			var tint := Color("e18d74") if int(camp.get("remaining", 0)) > 0 else Color("f6d291")
			draw_colored_polygon(outline, Color("2c211c"))
			draw_polyline(PackedVector2Array([outline[0], outline[1], outline[2], outline[3], outline[0]]), tint, 1.5, true)
			draw_line(marker + Vector2(-1.5, -2.0), marker + Vector2(-1.5, 2.0), tint)
			draw_line(marker + Vector2(1.5, -2.0), marker + Vector2(1.5, 2.0), tint)
		_draw_river(map_zero, cell_size)
		for engine: Dictionary in engines:
			var marker := (map_zero + Placement.point(engine) * cell_size).round()
			if not board_rect.has_point(marker):
				continue
			draw_rect(Rect2(marker - Vector2(6, 6), Vector2(12, 12)), Color("3a1410"))
			draw_rect(Rect2(marker - Vector2(6, 6), Vector2(12, 12)), Color("ff7a4d"), false, 1.5)
			# A log for the ram, a stone for the catapult.
			if engine.variant == "ram":
				draw_line(marker + Vector2(-4, 0), marker + Vector2(4, 0), Color("ffcf9a"), 3.0)
			else:
				draw_circle(marker, 2.8, Color("ffcf9a"))
		people.queue_redraw()
		_draw_fog(area, sheet)

	func _draw_river(map_zero: Vector2, cell_size: float) -> void:
		var plan := RiverSites.plan(world)
		for id: String in river:
			if not plan.has(id):
				continue
			var site: Dictionary = plan[id]
			var marker := (map_zero + Vector2(site.near + site.far) * 0.5 * cell_size).round()
			var along := Vector2(site.along)
			var aside := along.orthogonal()
			if site.kind == RiverSites.DAM:
				var ford: Dictionary = plan[site.ford]
				var ripple := (map_zero + Vector2(ford.near + ford.far) * 0.5 * cell_size).round()
				if board_rect.has_point(ripple):
					var way := Vector2(ford.along)
					for step: float in [-1.0, 0.0, 1.0]:
						draw_circle(ripple + way * step * 5.0, 2.6, Color("16222c"))
						draw_circle(ripple + way * step * 5.0, 1.6, Color("d9ecf2"))
				if not board_rect.has_point(marker):
					continue
				var tint: Color = {"ruin": Color("a3a79d"), "filling": Color("79c7ff"), "ready": Color("ffdc91"), "flood": Color("ff8a70")}.get(river[id], Color("a3a79d"))
				draw_line(marker - along * 7.0, marker + along * 7.0, Color("16222c"), 7.0)
				draw_line(marker - along * 5.5, marker + along * 5.5, tint, 3.6)
				continue
			if not board_rect.has_point(marker):
				continue
			var whole: bool = river[id] == "whole"
			for side: float in [-1.0, 1.0]:
				var offset := aside * side * 2.6
				draw_line(marker - along * 7.0 + offset, marker + along * 7.0 + offset, Color("16222c"), 4.0)
				if whole:
					draw_line(marker - along * 6.0 + offset, marker + along * 6.0 + offset, Color("e2c08c"), 2.0)
				else:
					for end: float in [-1.0, 1.0]:
						draw_line(marker + along * 6.0 * end + offset, marker + along * 3.0 * end + offset, Color("ff8a70"), 2.0)

	## An arrow at the place where the raiders come over the river. Everybody has heard of it, so no fog hides it.
	func _draw_raid_way() -> void:
		var site: Dictionary = RiverSites.plan(world).get(raid_way.get("id", ""), {})
		if site.is_empty():
			return
		var outer := Vector2(raid_way.x, raid_way.y)
		var ahead := (Vector2(site.near + site.far) - outer * 2.0).normalized()
		var tip := _map_zero + (Vector2(site.near + site.far) * 0.5) * _tile_size - ahead * 9.0
		var edge := _edge_point(tip - board_rect.get_center())
		if edge.is_finite():
			return
		_draw_raid_arrow(tip, ahead)

	func _draw_raid_fronts() -> void:
		if raid_fronts.size() < 2:
			return
		for front: Dictionary in raid_fronts:
			var tip := _map_zero + Vector2(float(front.x), float(front.y)) * _tile_size
			if board_rect.has_point(tip):
				_draw_raid_arrow(tip, -Vector2(float(front.dx), float(front.dy)))

	func _draw_raid_arrow(tip: Vector2, ahead: Vector2) -> void:
		var side := ahead.orthogonal()
		var arrow := PackedVector2Array([tip, tip - ahead * 9.0 + side * 8.0, tip - ahead * 9.0 + side * 3.0, tip - ahead * 20.0 + side * 3.0,
			tip - ahead * 20.0 - side * 3.0, tip - ahead * 9.0 - side * 3.0, tip - ahead * 9.0 - side * 8.0])
		people.draw_colored_polygon(arrow, Color("ff6a45"))
		arrow.append(arrow[0])
		people.draw_polyline(arrow, Color("2c100a"), 1.6, true)

	## A rare place is a question mark until somebody has seen it, then a letter, and grey when its treasure is taken.
	func _draw_place(place: Dictionary, font: Font) -> void:
		_draw_seal(place, "?" if str(place.kind).is_empty() else Places.text(place.kind, "letter", language),
			Color("a3a79d") if place.taken else Color("ffd35c"), font)

	## The abandoned village is red while barbarians hold it and green when it is a post of the heroes.
	func _draw_village(font: Font) -> void:
		var tint := Color("ffd35c") if not village.seen else Color("a5e08a") if village.held else Color("f08a70")
		_draw_seal(village, Village.text(Village.LETTER, language) if village.seen else "?", tint, font)

	func _draw_seal(place: Dictionary, letter: String, tint: Color, font: Font) -> void:
		var marker := (_map_zero + Placement.point(place) * _tile_size).round()
		if not board_rect.has_point(marker):
			return
		var rim := PackedVector2Array()
		for corner in 7:
			rim.append(marker + Vector2.UP.rotated(TAU * corner / 6.0) * 10.0)
		people.draw_colored_polygon(rim.slice(0, 6), Color("2a1d12"))
		people.draw_polyline(rim, tint, 1.8, true)
		var width := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		people.draw_string(font, marker + Vector2(-width * 0.5, 4.6), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, tint)

	func _open_events(frame: Dictionary) -> Dictionary:
		var open := {}
		for id: String in frame.get("events", {}):
			var event: Dictionary = frame.events[id]
			if not MapEvents.is_open(event) or not MapEvents.TITLES.has(event.kind):
				continue
			var entry := {"kind": event.kind, "at": Placement.point(event)}
			if show_world:
				var left := maxi(0, ceili(float(event.until) - float(frame.get("game_time", 0.0))))
				@warning_ignore("integer_division")
				entry.title = "%s · %d:%02d" % [MapEvents.title(event.kind, language), left / 60, left % 60]
			open[id] = entry
		return open

	## Everybody knows of an event, so its mark lies above the fog. Out of the window it waits on the rim.
	func _draw_events(font: Font) -> void:
		var middle := board_rect.get_center()
		for event: Dictionary in events.values():
			var marker: Vector2 = _map_zero + event.at * _tile_size
			var edge := _edge_point(marker - middle)
			if edge.is_finite():
				marker = middle + edge
			var ink := Color("2a1712")
			var tint := Color("ffcf5c")
			people.draw_circle(marker, 10.5, ink, true, -1.0, true)
			people.draw_arc(marker, 9.0, 0.0, TAU, 24, tint, 1.8, true)
			match event.kind:
				"caravan":
					people.draw_arc(marker, 4.6, 0.0, TAU, 16, tint, 1.6, true)
					for turn in 3:
						var spoke := Vector2.from_angle(PI * turn / 3.0) * 4.6
						people.draw_line(marker - spoke, marker + spoke, tint, 1.2, true)
				"trader":
					people.draw_line(marker + Vector2(-5, 0), marker + Vector2(5, 0), tint, 3.4)
					people.draw_line(marker + Vector2(0, -5), marker + Vector2(0, 5), tint, 3.4)
				"wolves":
					people.draw_circle(marker + Vector2(0, 2.4), 2.9, tint, true, -1.0, true)
					for toe: Vector2 in [Vector2(-4.2, -0.8), Vector2(-1.6, -3.9), Vector2(1.6, -3.9), Vector2(4.2, -0.8)]:
						people.draw_circle(marker + toe, 1.5, tint, true, -1.0, true)
			if event.has("title"):
				_write_beside(font, marker, event.title, tint.lightened(0.35))

	func _write_beside(font: Font, marker: Vector2, title: String, tint: Color) -> void:
		var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var place := marker + Vector2(-width * 0.5, -14.0)
		if place.y < board_rect.position.y + 16.0:
			place.y = marker.y + 25.0
		place.x = clampf(place.x, board_rect.position.x + 6.0, maxf(board_rect.position.x + 6.0, board_rect.end.x - width - 6.0))
		people.draw_string_outline(font, place, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, Color("16222c"))
		people.draw_string(font, place, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tint)

	## Events, friends and the hero are drawn above the fog.
	func _draw_people() -> void:
		if world == null or _tile_size <= 0.0:
			return
		_draw_raid_way()
		_draw_raid_fronts()
		var font := get_theme_default_font()
		_draw_events(font)
		var middle := board_rect.get_center()
		for place: Dictionary in places.values():
			_draw_place(place, font)
		if not village.is_empty():
			_draw_village(font)
		for id: String in friends:
			var friend: Dictionary = friends[id]
			var marker := _map_zero + Placement.point(friend) * _tile_size
			var tint := Color("ff8a70") if id in fallen else Color("79c7ff")
			var edge := _edge_point(marker - middle)
			if edge.is_finite():
				# Out of the window: an arrow on the rim shows the way.
				marker = middle + edge
				var forward := edge.normalized()
				var side := forward.orthogonal() * 7.0
				var arrow := PackedVector2Array([marker + forward * 9.0, marker - forward * 8.0 + side, marker - forward * 5.0, marker - forward * 8.0 - side])
				people.draw_colored_polygon(arrow, tint)
				arrow.append(arrow[0])
				people.draw_polyline(arrow, Color("16222c"), 1.6, true)
				marker -= forward * 11.0
			else:
				people.draw_circle(marker, 6.5, Color("16222c"), true, -1.0, true)
				people.draw_circle(marker, 4.8, tint, true, -1.0, true)
				people.draw_circle(marker, 1.7, Color("16222c"), true, -1.0, true)
			if show_world:
				var title := str(friend.get("name", ""))
				var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
				var place := marker + Vector2(-width * 0.5, -11.0)
				if place.y < board_rect.position.y + 16.0:
					place.y = marker.y + 22.0
				place.x = clampf(place.x, board_rect.position.x + 6.0, maxf(board_rect.position.x + 6.0, board_rect.end.x - width - 6.0))
				people.draw_string_outline(font, place, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, Color("16222c"))
				people.draw_string(font, place, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tint.lightened(0.35))
		var avatar := _map_zero + Vector2(center) * _tile_size
		if not board_rect.has_point(avatar):
			return
		if not heading.is_zero_approx():
			var side := heading.orthogonal()
			var tip := PackedVector2Array([avatar + heading * 17.0, avatar + heading * 8.0 + side * 6.0, avatar + heading * 8.0 - side * 6.0])
			people.draw_colored_polygon(tip, Color("faefc8"))
			tip.append(tip[0])
			people.draw_polyline(tip, Color("282a1d"), 1.4, true)
		people.draw_arc(avatar, 7.0, 0.0, TAU, 16, Color("282a1d"), 2.4, true)
		people.draw_arc(avatar, 5.6, 0.0, TAU, 16, Color("faefc8"), 1.8, true)

	## Where the rim is met on the way to a mark outside of the window, or infinity for a mark inside.
	func _edge_point(offset: Vector2) -> Vector2:
		var half := board_rect.size * 0.5 - Vector2.ONE * 14.0
		if not show_world:
			return offset.limit_length(half.x) if offset.length() > half.x else Vector2.INF
		var beyond := maxf(absf(offset.x) / half.x, absf(offset.y) / half.y)
		return offset / beyond if beyond > 1.0 else Vector2.INF

	func _draw_buildings() -> void:
		var fences := {}
		for record: Dictionary in chart.buildings.values():
			if Placement.is_fence(record.type):
				for cell: Vector2i in record.cells:
					fences[cell] = record
		var width := maxf(1.5, _tile_size * 0.22)
		for cell: Vector2i in fences:
			var record: Dictionary = fences[cell]
			var post := _map_zero + Vector2(cell) * _tile_size
			if not board_rect.grow(_tile_size).has_point(post):
				continue
			var tint := Color("8b8d88") if record.type == "stone_fence" else Color("6b4a2f")
			if not record.gate.is_empty():
				tint = Color("d9a860")
			if not record.done:
				tint.a = 0.5
			for way: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
				if fences.has(cell + way):
					draw_line(post, post + Vector2(way) * _tile_size, tint, width)
			draw_rect(Rect2(post - Vector2.ONE * width * 0.6, Vector2.ONE * width * 1.2), tint)
		for record: Dictionary in chart.buildings.values():
			if not Placement.is_open_sided(record.type):
				_draw_house(record)

	func _draw_house(record: Dictionary) -> void:
		var plot := Rect2(_map_zero + record.plot.position * _tile_size, record.plot.size * _tile_size).grow(-_tile_size * 0.06)
		if not board_rect.intersects(plot):
			return
		var ink := Color("241c14")
		if not record.done:
			draw_rect(plot, Color("d8bf8a", 0.35))
			draw_rect(plot, ink, false, 1.0)
			return
		var middle := plot.get_center()
		var reach := minf(plot.size.x, plot.size.y) * 0.5
		match record.type:
			"garden":
				draw_rect(plot, Color("6a4b2d"))
				for row in range(1, 6, 2):
					var height := plot.position.y + plot.size.y * row / 6.0
					draw_line(Vector2(plot.position.x, height), Vector2(plot.end.x, height), Color("93a950"), maxf(1.0, plot.size.y * 0.12))
				draw_rect(plot, ink, false, 1.0)
				return
			"pen":
				draw_rect(plot, Color("a58a56"))
				draw_rect(plot, Color("5a3e27"), false, maxf(1.0, _tile_size * 0.12))
				return
			"campfire", "bonfire", "floor_torch":
				draw_circle(middle, maxf(1.6, reach * 0.8), ink, true, -1.0, true)
				draw_circle(middle, maxf(1.0, reach * 0.5), Color("ff9d3f"), true, -1.0, true)
				return
			"well":
				draw_circle(middle, maxf(1.8, reach * 0.9), Color("b5b1a6"), true, -1.0, true)
				draw_circle(middle, maxf(1.0, reach * 0.55), Color("3d6d80"), true, -1.0, true)
				return
			"warning_sign":
				return
		var roof: Color = {"settlement_center": Color("c9a24c"), "church": Color("c9a24c"), "player_house": Color("b5543c"), "house": Color("a5573f"),
			"shelter": Color("a5573f"), "warehouse": Color("8a6a43"), "watchtower": Color("6f7278")}.get(record.type, Color("85644a"))
		draw_rect(Rect2(plot.position + Vector2.ONE * _tile_size * 0.16, plot.size), Color(ink, 0.35))
		var upper := plot
		if plot.size.x >= plot.size.y:
			upper.size.y *= 0.5
		else:
			upper.size.x *= 0.5
		draw_rect(plot, roof.darkened(0.22))
		draw_rect(upper, roof.lightened(0.10))
		draw_rect(plot, ink, false, 1.0)

	func _draw_fog(area: Rect2i, board: Rect2) -> void:
		fog_overlay.visible = fog != null and fog.texture != null
		if not fog_overlay.visible:
			return
		fog_overlay.position = board.position
		fog_overlay.size = board.size
		fog_overlay.texture = fog.texture
		fog_material.set_shader_parameter("board_origin", Vector2(area.position))
		fog_material.set_shader_parameter("board_size", Vector2(area.size))
		fog_material.set_shader_parameter("fog_origin", Vector2(fog.bounds.position))
		fog_material.set_shader_parameter("fog_size", Vector2(fog.bounds.size))

	func tile_color(tile: Vector2i, survey := false) -> Color:
		var terrain: String = World.TERRAIN_NAMES[world.map_tile(tile)] if survey else world.terrain(tile)
		var tint: Color = LAND.get(terrain, Color("515747"))
		return tint.darkened(0.10) if posmod(tile.x * 13 + tile.y * 7, 5) == 0 else tint

var language := "ru"
var display_font := Royal.FACE
var resource_plate: PanelContainer
var vitals: VBoxContainer
var need_values: Dictionary[String, Label] = {}
var weather_plate: PanelContainer
var wind_plate: WindUI
var weather_icon: TextureRect
var weather_value: Label
var warmth_value: Label
var weather_kind := "clear"
var minimap_frame: PanelContainer
var panel_views: Dictionary = {}
var active_panel := ""
var health_bar: ProgressBar
var stamina_bar: ProgressBar
var needs_alerts_dock: VBoxContainer
var needs_alerts: VBoxContainer
var needs_alerts_plate: PanelContainer
var timber: Label
var stone: Label
var world_time: Label
var season_plate: SeasonUI
var settlement_winter: Label
var raid_badge: PanelContainer
var raid_count: Label
var raid_alarm: PanelContainer
var raid_alarm_time: Label
var boss_plates: Array[Dictionary] = []
var coords: Label
var settled_name: Label
var settlement_stock: Label
var settlement_status: Label
var settlement_controls: VBoxContainer
var founding_hint: Label
var founding_cost: Label
var placement_hint: Label
var build_buttons: Dictionary = {}
var demolish_option: Button
var build_rows: Dictionary = {}
var build_category_sections: Dictionary = {}
var build_tabs: Dictionary = {}
var build_tab := "homes"
var build_scroll: ScrollContainer
var build_costs: Dictionary = {}
var preview_info: PanelContainer
var preview_title: Label
var preview_cost: Label
var preview_status: Label
var found_option: Button
var rescue_option: Button
var clan_option: Button
var gain_fade: Tween
var xp_bar: ProgressBar
var skill_bar: SkillBar
var seen_xp := -1
var ledger_option: Button
var stock_picker: OptionButton
var stock_amount: Label
var stock_values: Dictionary = {}
var nearby_storage_id := ""
var open_storage_button: Button
var interaction_panel: VBoxContainer
var interaction_title: Label
var interaction_status: Label
var interaction_actions: VBoxContainer
var interaction_stock: VBoxContainer
var interaction_keys: Array = []
var bindings := {}
var map_summary: Label
var mini_map: TerrainMap
var main_map: TerrainMap
var map_source: RefCounted
var map_frame: Dictionary = {}
var map_player := ""
var map_fog: Fog
var map_chart := Chart.new()
var tip_heading: Label
var starter_tip: PanelContainer
var starter_label: Label
var starter_hint := ""
var interaction_hint := ""
var toast: PanelContainer
var toast_label: Label
var toast_remaining := 0.0

func setup(selected_language: String) -> void:
	language = selected_language
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Royal.theme()
	set_process(false)
	_build_header()
	_build_vitals()
	_build_weather()
	_build_minimap()
	_build_needs_alerts()
	_build_panels()
	_build_preview_info()
	starter_tip = _plate(INK, EDGE, Vector4(16, 11, 16, 12))
	_pin(starter_tip, 0, 0, Rect2(20, 86, 360, STARTER_TIP_HEIGHT))
	var quest := _row(13)
	starter_tip.add_child(quest)
	quest.add_child(Royal.image("standard",Vector2(42,57)))
	var task := _column(2)
	task.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quest.add_child(task)
	tip_heading = _label("",15,GOLD,true)
	task.add_child(tip_heading)
	starter_label = _label("", 15, BONE)
	starter_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	task.add_child(starter_label)
	starter_tip.hide()
	toast = _plate(INK, EDGE, Vector4(18, 9, 18, 9))
	toast.z_index = 10
	_pin(toast, 0.5, 1.0, Rect2(-254, -184, 508, 49))
	toast_label = _label("", 15, BONE)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast.add_child(toast_label)
	toast.hide()
	preview_info.visibility_changed.connect(_layout_notice)
	resized.connect(_layout_panels)
	_layout_panels()

func refresh(frame: Dictionary, own_id: String) -> void:
	var player: Dictionary = frame.get("players", {}).get(own_id, {})
	var pocket: Dictionary = frame.get("inventory", {})
	var available_materials: Dictionary = frame.get("available_materials", pocket)
	var stock: Dictionary = frame.get("stock", {})
	var settlement: Dictionary = frame.get("own_settlement", {})
	var has_settlement := not settlement.is_empty()
	var rebuild_required := bool(frame.get("center_rebuild_required", false))
	var rebuild_placed := bool(frame.get("center_rebuild_placed", false))
	var rebuild_hint := _rebuild_hint(rebuild_placed) if rebuild_required else ""
	var center_placed := rebuild_placed if rebuild_required \
		else has_settlement or int(frame.get("build_counts", {}).get("settlement_center", 0)) > 0
	var center_ready := bool(frame.get("completed", {}).get("settlement_center", false)) if frame.has("completed") else has_settlement
	center_ready = center_ready and not rebuild_required
	var wood_count := int(pocket.get("wood", 0))
	var stone_count := int(pocket.get("stone", 0))
	var population := int(frame.get("population", 0))
	timber.text = "%s  %d" % [_t("Древесина", "Timber"), wood_count]
	var logs := int(pocket.get("log", 0))
	if logs > 0:
		timber.text += " · %s %d" % [_t("Брёвна", "Logs"), logs]
	stone.text = "%s  %d" % [_t("Камень", "Stone"), stone_count]
	health_bar.max_value = float(player.get("max_health", 100))
	health_bar.value = float(player.get("health", 100))
	stamina_bar.value = float(player.get("stamina", 100))
	_refresh_hero(player, frame)
	var calendar_time := float(frame.get("calendar_time", frame.get("game_time", 0.0)))
	_refresh_condition(player, calendar_time)
	_refresh_needs_alerts(frame.get("needs", {}))
	var game_minutes := Calendar.minutes(calendar_time)
	var day_minutes := posmod(game_minutes, Calendar.MINUTES_PER_DAY)
	var clock_label := "%02d:%02d" % [floori(day_minutes / 60.0), day_minutes % 60]
	world_time.text = _t("День %d  ·  %s", "Day %d  ·  %s") % [floori(float(game_minutes) / Calendar.MINUTES_PER_DAY) + 1, clock_label]
	season_plate.refresh(frame)
	_refresh_winter_stores(frame, calendar_time)
	var raid: Dictionary = frame.get("raid", {})
	var clan := str(frame.get("clan", {}).get("id", ""))
	clan_option.text = _t("Выбрать клан", "Choose a clan") if clan.is_empty() else _t("Клан: %s", "Clan: %s") % Clans.title(clan, language)
	clan_option.icon = Royal.icon("banner") if clan.is_empty() else Royal.icon("clan_" + str(Clans.CLANS[clan].crest))
	_refresh_bosses(raid)
	_refresh_raid(raid)
	coords.text = "%d, %d" % [roundi(float(player.get("x", 0))), roundi(float(player.get("y", 0)))]
	var default_name := _t("Восстановление вечевого двора", "Rebuilding the council yard") if rebuild_required else _t("Поселение не основано", "No settlement founded")
	settled_name.text = str(settlement.get("name", default_name))
	settlement_status.text = _t("Жители %d · Доставлено %d\nСанитария %d%%", "Residents %d · Delivered %d\nSanitation %d%%") % [population, int(frame.get("delivered", 0)), roundi(float(settlement.get("sanitation", 75.0)))]
	settlement_stock.text = _t("Амбар   %d древесины  /  %d камня", "Storehouse   %d timber  /  %d stone") % [int(stock.get("wood", 0)), int(stock.get("stone", 0))]
	found_option.visible = not center_placed
	found_option.text = _t("Заложить новый двор", "Place a new council yard") if rebuild_required else _t("Разместить вечевой двор", "Place the council yard")
	founding_hint.visible = not center_ready
	if rebuild_required:
		founding_hint.text = rebuild_hint
	elif center_placed:
		founding_hint.text = _t("Подойдите ко входу и достройте вечевой двор.", "Approach the entrance and finish the council yard.")
	else:
		founding_hint.text = _t("Разместите вечевой двор на свободном участке.", "Place the council yard on an open footprint.")
	founding_cost.visible = not center_placed
	if not center_placed:
		var center_cost := cost_text(Economy.BUILDINGS.settlement_center.cost(), available_materials, "\n")
		founding_cost.text = _t("Вечевой двор · есть / нужно", "Council yard · have / need") + "\n" + center_cost
		found_option.tooltip_text = center_cost
	settlement_controls.visible = center_ready
	ledger_option.disabled = not bool(frame.get("resident_book", {}).get("available", false))
	found_option.disabled = center_placed or not Placement.progression_code(frame, Economy.BUILDINGS.settlement_center).is_empty()
	_refresh_buildings(frame, available_materials, center_ready, center_placed, rebuild_hint)
	nearby_storage_id = _near_storage(frame, player)
	open_storage_button.visible = not nearby_storage_id.is_empty()
	if open_storage_button.visible:
		open_storage_button.text = _t("Открыть амбар", "Open storehouse") if frame.storages[nearby_storage_id].type == "warehouse" else _t("Открыть свой дом", "Open your house")
	map_summary.text = _t("Позиция  %s  ·  Поселения  %d", "Position  %s  ·  Settlements  %d") % [coords.text, frame.get("known_settlements", {}).size()]

func _refresh_winter_stores(frame: Dictionary, elapsed: float) -> void:
	var winter: Dictionary = frame.get("winter", {})
	settlement_winter.visible = int(winter.get("firewood_need", 0)) > 0
	if settlement_winter.visible:
		var lasting: bool = Calendar.is_winter(elapsed) and not winter.get("mild", false)
		var lead := _t("До весны жителям нужно", "Until spring the residents need") if lasting else _t("На зиму жителям нужно", "For winter the residents need")
		settlement_winter.text = lead + _t("\nДрова %d / %d · Еда %d / %d\nОни берут их из мирского амбара.", "\nFirewood %d / %d · Food %d / %d\nThey take them from the village storehouse.") % [
			int(winter.firewood), int(winter.firewood_need), int(winter.food), int(winter.food_need)]

func _refresh_hero(player: Dictionary, frame: Dictionary) -> void:
	var progress := Heroes.progress(player)
	xp_bar.max_value = maxi(1, progress.y)
	xp_bar.value = progress.x if progress.y > 0 else 1
	skill_bar.refresh(player, frame.get("skill_ready", {}), float(frame.get("game_time", 0.0)), bindings)
	var experience := int(player.get("xp", 0))
	if seen_xp >= 0 and experience > seen_xp:
		xp_bar.modulate.a = 1.0
		if gain_fade != null:
			gain_fade.kill()
		gain_fade = create_tween()
		gain_fade.tween_property(xp_bar, "modulate:a", 0.0, 0.6).set_delay(XP_SHOWN)
	seen_xp = experience

func _refresh_needs_alerts(state: Dictionary) -> void:
	var any_visible := false
	for i in NEED_ALERTS.size():
		var alert: Array = NEED_ALERTS[i]
		var row: Label = needs_alerts.get_child(i)
		var losing_health := bool(state.get(alert[1], false))
		row.visible = losing_health or bool(state.get(alert[0], false))
		if row.visible:
			var text: Array = alert[3] if losing_health else alert[2]
			var caption := _t(text[0], text[1])
			if row.text != caption:
				row.text = caption
				row.add_theme_color_override("font_color", NEED_DAMAGE_COLOR if losing_health else GOLD)
			any_visible = true
	needs_alerts_plate.visible = any_visible

func _rebuild_hint(placed: bool) -> String:
	var reason := _t("Строительство приостановлено. Вечевой двор разрушен.",
		"Construction is paused because the council yard was destroyed.")
	if not placed:
		return reason + "\n" + _t("Разместите новый вечевой двор.", "Place a new council yard.")
	var key := str(bindings.get("interact", "E"))
	return reason + "\n" + _t("Подойдите ко входу на стройплощадку и нажмите %s. Достройте вечевой двор.",
		"Approach the site entrance and press %s. Finish rebuilding the council yard.") % key

func _refresh_buildings(frame: Dictionary, pocket: Dictionary, settled: bool, center_placed: bool, rebuild_hint: String) -> void:
	demolish_option.visible = not frame.get("build_counts", {}).is_empty()
	demolish_option.text = _t("Снести постройку · %s", "Demolish a building · %s") % str(bindings.get("demolish", "X"))
	var open_categories := {}
	for kind: String in build_buttons:
		var definition: Resource = Economy.BUILDINGS[kind]
		var unlocked := Placement.progression_code(frame, definition).is_empty()
		build_rows[kind].visible = unlocked
		var button: Button = build_buttons[kind]
		button.disabled = not unlocked
		if not unlocked:
			continue
		open_categories[definition.category] = true
		var available := _has_cost(pocket, definition.cost())
		button.modulate = Color.WHITE if available else Color("e1ded7")
		var price: Dictionary = definition.cost()
		var details := cost_text(price, pocket)
		button.tooltip_text = details
		var counters: Dictionary = build_costs[kind]
		for item: String in counters:
			var total := int(pocket.get(item,0))
			var required := int(price[item])
			var counter: Label = counters[item]
			var value := "%d / %d" % [total,required]
			if counter.text != value:
				counter.text = value
				counter.add_theme_color_override("font_color",Color("bcda9f") if total >= required else Color("edb299"))
	for category: String in build_tabs:
		var tab: Button = build_tabs[category]
		var tab_name := _t(BUILD_CATEGORIES[category][0], BUILD_CATEGORIES[category][1])
		tab.disabled = not open_categories.has(category)
		tab.tooltip_text = tab_name if not tab.disabled else tab_name + "\n" + _t("Откроется, когда будет достроен вечевой двор.", "Opens when the council yard is finished.")
	if build_tabs[build_tab].disabled and not open_categories.is_empty():
		for category: String in build_tabs:
			if open_categories.has(category):
				build_tab = category
				break
	_show_build_tab()
	# A settled village needs no advice, and its place goes to the buildings.
	placement_hint.visible = not settled or not rebuild_hint.is_empty()
	if not rebuild_hint.is_empty():
		placement_hint.text = rebuild_hint
	elif settled:
		placement_hint.text = ""
	elif center_placed:
		placement_hint.text = _t("Достройте вечевой двор, чтобы открыть дома и другие постройки.", "Finish the council yard to unlock houses and other buildings.")
	else:
		placement_hint.text = _t("Сначала постройте вечевой двор. Под каждой постройкой указано, сколько материалов есть и сколько нужно.", "Build a council yard first. Material counts show what you have and need.")

func open_build_tab(category: String) -> void:
	if category == build_tab or build_tabs[category].disabled:
		_show_build_tab()
		return
	build_tab = category
	build_scroll.scroll_vertical = 0
	_show_build_tab()

## What to press to pick this building: its tab first, then its own button.
func build_control(kind: String) -> Control:
	var category: String = Economy.BUILDINGS[kind].category
	return build_buttons[kind] if category == build_tab else build_tabs[category]

func _show_build_tab() -> void:
	for category: String in build_tabs:
		var chosen := category == build_tab
		var tab: Button = build_tabs[category]
		build_category_sections[category].visible = chosen
		if tab.button_pressed != chosen:
			tab.set_pressed_no_signal(chosen)
		tab.modulate = Color(1, 1, 1, 0.35) if tab.disabled else Color.WHITE
	_fit_build_list()

## The catalog is as tall as the open tab, and scrolls only when the screen is too low for it.
func _fit_build_list() -> void:
	var pane: Control = panel_views["build"]
	var list: Control = build_scroll.get_child(0)
	var frame_height := pane.get_combined_minimum_size().y - build_scroll.custom_minimum_size.y
	var room := size.y - PANEL_HOTBAR_CLEARANCE - pane.offset_top - frame_height
	var wanted := maxf(0.0, minf(list.get_combined_minimum_size().y, room))
	if not is_equal_approx(build_scroll.custom_minimum_size.y, wanted):
		build_scroll.custom_minimum_size.y = wanted

func _turn_build_tab(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return
	var step := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
	var order: Array = build_tabs.keys()
	var index: int = order.find(build_tab) + step
	while index >= 0 and index < order.size():
		if not build_tabs[order[index]].disabled:
			open_build_tab(order[index])
			break
		index += step

func _has_cost(pocket: Dictionary, cost: Dictionary) -> bool:
	for item in cost:
		if int(pocket.get(item, 0)) < int(cost[item]):
			return false
	return true

func cost_text(cost: Dictionary, pocket: Dictionary = {}, separator := " · ") -> String:
	var parts := PackedStringArray()
	for item: String in cost:
		var label := InventoryUI.item_name(item, language)
		parts.append("%s %d / %d" % [label, int(pocket.get(item, 0)), int(cost[item])])
	return separator.join(parts)

func building_name(kind: String) -> String:
	return _building_name(kind)

func _building_name(kind: String) -> String:
	var definition: Resource = Economy.BUILDINGS.get(kind)
	if kind == "ballista_plan":
		return _t("чертёж из Кузни Первой искры", "the drawing from Sparkfall smithy")
	if definition == null:
		return kind
	return _t(definition.name_ru, definition.name_en)

func set_map(world: RefCounted, frame: Dictionary, own_id: String, visibility: Fog = null) -> void:
	map_source = world
	map_frame = frame
	map_player = own_id
	map_fog = visibility
	if world != null:
		map_chart.survey(world)
		map_chart.observe(frame, Placement.point(frame.get("players", {}).get(own_id, {})))
	if mini_map:
		mini_map.update_map(world, frame, own_id, map_fog)
	if main_map and active_panel == "map":
		main_map.update_map(world, frame, own_id, map_fog)

func show_panel(which: String) -> void:
	active_panel = which
	vitals.visible = which not in ["build","settlement","building_use","inventory","storage","resident_book","resident_inventory","clan","hero"]
	skill_bar.visible = vitals.visible
	minimap_frame.visible = which not in ["map","inventory","storage","resident_book","resident_inventory"]
	weather_plate.visible = which not in ["build", "settlement", "building_use"]
	wind_plate.visible = weather_plate.visible
	needs_alerts_dock.visible = which not in ["map", "inventory", "storage", "resident_book", "resident_inventory"]
	starter_tip.visible = active_panel.is_empty() and not starter_label.text.is_empty()
	for key in panel_views:
		var view: Control = panel_views[key]
		view.visible = key == active_panel
	_layout_panels()
	if active_panel == "map" and map_source != null:
		main_map.reset_zoom()
		main_map.update_map(map_source, map_frame, map_player, map_fog)

func set_starter_hint(value: String) -> void:
	starter_hint = value
	_refresh_hint()

func set_interaction_hint(value: String) -> void:
	interaction_hint = value
	_refresh_hint()

## The card of the training stands where the tip usually is, so the tip moves below it.
func set_tip_top(top: float) -> void:
	if is_equal_approx(starter_tip.offset_top, top):
		return
	starter_tip.offset_top = top
	starter_tip.offset_bottom = top + STARTER_TIP_HEIGHT

func _refresh_hint() -> void:
	tip_heading.text = _t("Действие","Action") if not interaction_hint.is_empty() else _t("Первые шаги","First steps")
	var hint := interaction_hint if not interaction_hint.is_empty() else starter_hint
	if starter_label.text != hint:
		starter_label.text = hint
		starter_tip.offset_bottom = starter_tip.offset_top + STARTER_TIP_HEIGHT
	starter_tip.visible = active_panel.is_empty() and not hint.is_empty()

func set_bindings(labels: Dictionary) -> void:
	bindings = labels

func _set_shortcut(button: Button, caption: String, action: String, fallback: String) -> void:
	var key: String = bindings.get(action, fallback)
	button.clip_text = true
	button.text = caption
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var badge := button.get_node_or_null("Shortcut") as Label
	if badge == null:
		badge = _label("",12,GOLD)
		badge.name = "Shortcut"
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.add_theme_stylebox_override("normal",Royal.flat(Color("120f0ec0"),Color("8c734f66"),1,Vector4(3,1,3,1),Royal.CHIP_RADIUS))
		button.add_child(badge)
		badge.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
		badge.offset_left = -41
		badge.offset_right = -10
		badge.offset_top = -11
		badge.offset_bottom = 11
	badge.text = key if key.length() <= 3 else key.left(2) + "…"
	button.tooltip_text = "%s (%s)" % [caption, key]

func notify(message: String) -> void:
	if not toast or message.is_empty():
		return
	toast_label.text = message
	# A longer notice stays longer, so there is time to read it.
	toast_remaining = 3.7 + 0.045 * maxi(0, message.length() - 60)
	toast.show()
	_layout_notice()
	set_process(true)

func _process(delta: float) -> void:
	toast_remaining -= delta
	if toast_remaining <= 0.0:
		toast.hide()
		_layout_notice()
		set_process(false)

func _layout_notice() -> void:
	var beside := false
	var side_right := 0.0
	if active_panel in ["build", "settlement", "building_use"]:
		var side_panel: Control = panel_views[active_panel]
		side_right = side_panel.offset_right + 12.0
		beside = size.x * 0.5 - 254.0 < side_right
	var above := beside or active_panel in ["inventory", "map", "storage", "resident_inventory", "resident_book", "hero"]
	resource_plate.visible = not (above and toast.visible)
	toast.anchor_left = 0.0 if beside else 0.5
	toast.anchor_right = toast.anchor_left
	toast.anchor_top = 0.0 if above else 1.0
	toast.anchor_bottom = toast.anchor_top
	if beside:
		toast.offset_left = side_right
		toast.offset_right = minf(side_right + 508.0, size.x - 306.0)
	else:
		toast.offset_left = -310 if above else -254
		toast.offset_right = -toast.offset_left
	var bottom := preview_info.offset_top - 12.0 if preview_info.visible else -124.0
	toast.offset_top = 10.0 if above else bottom - 66.0
	toast.offset_bottom = 63.0 if above else bottom

func _layout_panels() -> void:
	var bottom := size.y - PANEL_HOTBAR_CLEARANCE
	# The other panels on the left are as tall as their content.
	var chart: Control = panel_views["map"]
	chart.offset_bottom = minf(860.0, bottom)
	_fit_build_list()
	_layout_notice()

func _build_header() -> void:
	resource_plate = _plate(INK, EDGE, Vector4(22, 7, 22, 7))
	_pin(resource_plate, 0.5, 0, Rect2(-234, 20, 468, 54))
	var resources := _row(10)
	resource_plate.add_child(resources)
	resources.add_child(Royal.image("wood", Vector2(34, 34)))
	timber = _label("", 15, BONE,true)
	timber.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resources.add_child(timber)
	var line := VSeparator.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resources.add_child(line)
	resources.add_child(Royal.image("stone", Vector2(34, 34)))
	stone = _label("", 15, BONE,true)
	stone.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resources.add_child(stone)
	raid_badge = _plate(Color("4a2119f0"), Color("d4795c99"), Vector4(14, 5, 14, 5))
	_pin(raid_badge, 0.5, 0, Rect2(-174, 82, 348, 32))
	# Engines make the line longer, so it grows to both sides.
	raid_badge.grow_horizontal = Control.GROW_DIRECTION_BOTH
	raid_count = _label("", 16, Color("ffd0b5"))
	raid_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	raid_badge.add_child(raid_count)
	raid_badge.hide()
	raid_alarm = _plate(Color("5a1a14f2"), Color("f0805c"), Vector4(26, 6, 26, 9))
	_pin(raid_alarm, 0.5, 0, Rect2(-200, 82, 400, 70))
	raid_alarm.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var alarm_lines := VBoxContainer.new()
	alarm_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	alarm_lines.add_theme_constant_override("separation", 0)
	raid_alarm.add_child(alarm_lines)
	var alarm_title := _label(_t("ВАРВАРЫ НА ПОДХОДЕ", "BARBARIANS ARE COMING"), 25, Color("ffd7a8"), true)
	alarm_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	alarm_lines.add_child(alarm_title)
	raid_alarm_time = _label("", 16, Color("ffd0b5"))
	raid_alarm_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	alarm_lines.add_child(raid_alarm_time)
	raid_alarm.hide()
	for index in 2:
		var holder := _plate(Color("2a1613eb"), Color("d4925499"), Vector4(18, 6, 18, 11))
		_pin(holder, 0.5, 0, Rect2(-230, 120 + index * 62, 460, 56))
		var lines := VBoxContainer.new()
		lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.add_theme_constant_override("separation", 5)
		holder.add_child(lines)
		var title := _label("", 18, Color("ffc56b"), true)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lines.add_child(title)
		var health := _bar(Color("c23a24"))
		health.custom_minimum_size.y = 12
		lines.add_child(health)
		holder.hide()
		boss_plates.append({"plate": holder, "title": title, "health": health})

	var clock := _plate(INK, EDGE, Vector4(13, 7, 13, 7))
	_pin(clock, 1, 0, Rect2(-299, 20, 160, 54))
	world_time = _label("", 15, BONE)
	world_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var time_row := _row(7)
	time_row.add_child(Royal.image("clock", Vector2(18, 18)))
	time_row.add_child(world_time)
	clock.add_child(time_row)
	season_plate = SeasonUI.new()
	season_plate.setup(language)
	_pin(season_plate, 1, 0, Rect2(-299, 82, 279, 42))
	var pause := _button(_t("Меню", "Menu"), "pause_menu", "")
	pause.name = "Menu"
	Royal.faces(pause, "plain", Vector4(13, 4, 13, 4), 16.0)
	_set_shortcut(pause, pause.text, "pause", "Esc")
	_pin(pause, 1, 0, Rect2(-127, 20, 107, 54))

## Warmth of the hero, the sky above and the wind, in the upper left corner.
func _build_weather() -> void:
	weather_plate = _plate(INK, EDGE, Vector4(16, 8, 16, 8))
	weather_plate.custom_minimum_size.x = 236
	# The wind moves aside when a long name of the weather makes its neighbour wider.
	var sky := _row(8)
	_pin(sky, 0, 0, Rect2(20, 20, 0, 54))
	sky.add_child(weather_plate)
	var row := _row(7)
	weather_plate.add_child(row)
	row.add_child(Royal.image("warmth", Vector2(22, 22)))
	warmth_value = _label("", 16, BONE)
	row.add_child(warmth_value)
	var gap := Control.new()
	gap.custom_minimum_size.x = 8
	row.add_child(gap)
	weather_icon = Royal.image("weather_clear", Vector2(24, 24))
	row.add_child(weather_icon)
	weather_value = _label("", 16, BONE)
	row.add_child(weather_value)
	wind_plate = WindUI.new()
	wind_plate.setup(language)
	sky.add_child(wind_plate)

func set_weather(kind: String, night: bool) -> void:
	weather_kind = kind
	weather_icon.texture = Royal.icon("weather_night" if night and kind == "clear" else "weather_" + kind)

func _refresh_condition(player: Dictionary, elapsed: float) -> void:
	_show_need(warmth_value, roundi(float(player.get("warmth", 70))), Simulation.LOW_WARMTH)
	_show_need(need_values.hygiene, ceili(float(player.get("hygiene", 90))), Simulation.LOW_HYGIENE)
	_show_need(need_values.food, ceili(float(player.get("satiety", 100.0))), Simulation.LOW_SATIETY)
	_show_need(need_values.morale, roundi(float(player.get("morale", 50))), Simulation.LOW_MORALE)
	var sky: Array = WEATHER_NAMES[weather_kind]
	weather_value.text = "%+d °C  %s" % [roundi(Calendar.air_temperature(elapsed)), _t(sky[0], sky[1])]

func _show_need(label: Label, amount: int, limit: float) -> void:
	label.text = str(amount)
	label.add_theme_color_override("font_color", NEED_LOW_COLOR if amount <= limit else BONE)

## Only bars: health, stamina and, for a moment after a gain, experience above them.
## The needs of the hero stand below as icons with numbers.
func _build_vitals() -> void:
	vitals = _column(7)
	_pin(vitals, 0, 1, Rect2(20, -103, 270, 79))
	skill_bar = SkillBar.new()
	skill_bar.setup()
	_pin(skill_bar, 0, 1, Rect2(20, -177, 184, 56))
	xp_bar = _bar(Color("cf9d43"))
	xp_bar.custom_minimum_size.y = 6
	xp_bar.modulate.a = 0.0
	health_bar = _bar(Color("c9452f"))
	stamina_bar = _bar(Color("7ea35a"))
	for bar: ProgressBar in [xp_bar, health_bar, stamina_bar]:
		vitals.add_child(bar)
	for bar: ProgressBar in [health_bar, stamina_bar]:
		bar.custom_minimum_size.y = 14
	var row := _row(6)
	vitals.add_child(row)
	for id: String in ["hygiene", "food", "morale"]:
		row.add_child(Royal.image(id, Vector2(20, 20)))
		var amount := _label("", 15, BONE)
		amount.custom_minimum_size.x = 44
		amount.add_theme_color_override("font_outline_color", Color("120f0ee0"))
		amount.add_theme_constant_override("outline_size", 5)
		row.add_child(amount)
		need_values[id] = amount

## Marks on the corner map which way the camera looks.
func set_heading(direction: Vector2) -> void:
	if mini_map != null and not mini_map.heading.is_equal_approx(direction):
		mini_map.heading = direction
		mini_map.queue_redraw()

func _build_minimap() -> void:
	minimap_frame = PanelContainer.new()
	minimap_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_frame.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_pin(minimap_frame, 1, 1, Rect2(-228, -260, 208, 236))
	var stack := _column(6)
	minimap_frame.add_child(stack)
	mini_map = TerrainMap.new()
	mini_map.language = language
	mini_map.chart = map_chart
	var lens := MapLens.new()
	lens.custom_minimum_size = Vector2(208, 208)
	lens.setup(mini_map, true)
	# The wheel over the corner map still reaches the camera.
	lens.mouse_filter = Control.MOUSE_FILTER_PASS
	lens.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	lens.tooltip_text = _t("Открыть карту", "Open the map")
	lens.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			lens.accept_event()
			if event.pressed:
				ui_action.emit("panel", "map"))
	stack.add_child(lens)
	coords = _label("", 13, BONE)
	coords.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	coords.add_theme_stylebox_override("normal", Royal.flat(Color("1b1715e6"), Color("c39f6966"), 1, Vector4(11, 1, 11, 1), 11))
	stack.add_child(coords)

func _build_needs_alerts() -> void:
	needs_alerts_dock = _column(0)
	needs_alerts_dock.alignment = BoxContainer.ALIGNMENT_END
	_pin(needs_alerts_dock, 1, 1, Rect2(-242, -486, 222, 220))
	needs_alerts_plate = _plate(INK, EDGE, Vector4(12, 8, 12, 8))
	needs_alerts_dock.add_child(needs_alerts_plate)
	needs_alerts = _column(3)
	needs_alerts_plate.add_child(needs_alerts)
	for _alert in NEED_ALERTS:
		var row := _label("", 14, GOLD)
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		needs_alerts.add_child(row)
		row.hide()
	needs_alerts_plate.hide()

func _build_panels() -> void:
	var building := _menu("build", _t("Строительство", "Construction"), Rect2(20, 40, 413, 0))
	placement_hint = _label("", 14, DIM)
	placement_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	building.add_child(placement_hint)
	demolish_option = _button("", "demolish", "")
	demolish_option.tooltip_text = _t("Наведите мышь на постройку и щёлкните левой кнопкой. Недострой возвращает все материалы, готовая постройка половину.",
		"Point at a building and click. An unfinished site returns all materials, a finished building returns half.")
	building.add_child(demolish_option)
	var tabs := _row(5)
	tabs.mouse_filter = Control.MOUSE_FILTER_STOP
	tabs.gui_input.connect(_turn_build_tab)
	building.add_child(tabs)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	building.add_child(scroll)
	build_scroll = scroll
	var list := _column(7)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	list.minimum_size_changed.connect(_fit_build_list)
	var ordered: Array[String] = ["settlement_center", "house", "player_house", "warehouse"]
	for kind: String in Economy.BUILDINGS:
		if kind not in ordered:
			ordered.append(kind)
	for category: String in BUILD_CATEGORIES:
		var names: Array = BUILD_CATEGORIES[category]
		var tab := _button("", "", "")
		tab.toggle_mode = true
		tab.icon = Royal.relief(names[2])
		tab.expand_icon = true
		tab.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tab.custom_minimum_size = Vector2(0, 48)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Royal.faces(tab, "plain", Vector4(4, 4, 4, 4))
		for state in ["pressed", "hover_pressed"]:
			tab.add_theme_stylebox_override(state, Royal.tone("ember", Vector4(4, 4, 4, 4)))
		tab.pressed.connect(open_build_tab.bind(category))
		tabs.add_child(tab)
		build_tabs[category] = tab
		var section := _column(7)
		list.add_child(section)
		build_category_sections[category] = section
		section.add_child(_label(_t(names[0], names[1]), 17, GOLD, true))
		for kind: String in ordered:
			var definition: Resource = Economy.BUILDINGS[kind]
			if definition.category != category or definition.function_id == "fence_upgrade":
				continue
			var block := _column(2)
			section.add_child(block)
			build_rows[kind] = block
			var option := _button(_building_name(kind), "select_build", kind)
			option.alignment = HORIZONTAL_ALIGNMENT_LEFT
			option.custom_minimum_size.y = 54
			var model: String = Models.BUILDINGS.get(kind,kind)
			option.icon = Royal.relief(model)
			option.add_theme_constant_override("icon_max_width",47)
			option.add_theme_constant_override("h_separation",12)
			block.add_child(option)
			build_buttons[kind] = option
			var price := HFlowContainer.new()
			price.add_theme_constant_override("h_separation",14)
			price.add_theme_constant_override("v_separation",3)
			block.add_child(price)
			build_costs[kind] = {}
			for item: String in definition.cost():
				var pair := _row(6)
				pair.mouse_filter = Control.MOUSE_FILTER_STOP
				pair.tooltip_text = InventoryUI.item_name(item,language)
				var icon := TextureRect.new()
				icon.texture = InventoryUI.item_icon(item)
				icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
				icon.custom_minimum_size = Vector2(25,26)
				icon.modulate = Color(1.32,1.32,1.32)
				pair.add_child(icon)
				var cost := _label("",14,DIM)
				pair.add_child(cost)
				price.add_child(pair)
				build_costs[kind][item] = cost
	var village := _menu("settlement", _t("Поселение", "Settlement"), Rect2(20, 40, 413, 0))
	settled_name = _label(_t("Поселение не основано", "No settlement founded"), 20, GOLD, true)
	settled_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	village.add_child(settled_name)
	clan_option = _button("", "panel", "clan")
	clan_option.add_theme_constant_override("icon_max_width", 20)
	village.add_child(clan_option)
	founding_hint = _label("", 14, DIM)
	founding_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	village.add_child(founding_hint)
	founding_cost = _label("", 15, BONE)
	village.add_child(founding_cost)
	found_option = _button(_t("Разместить вечевой двор", "Place the council yard"), "select_build", "settlement_center")
	Royal.button(found_option, true)
	village.add_child(found_option)
	settlement_controls = _column(10)
	village.add_child(settlement_controls)
	settlement_status = _label("", 15, DIM)
	settlement_controls.add_child(settlement_status)
	rescue_option = _button(_t("Найти пленных на карте", "Find captives on the map"), "panel", "map")
	rescue_option.tooltip_text = _t("Освободите человека в лагере Серых Плащей. Новый пленный появляется раз в 10 дней, для него нужен свободный дом.", "Free the person in a Greycloak camp. A new captive appears every 10 days and needs a spare home.")
	settlement_controls.add_child(rescue_option)
	ledger_option = _button(_t("Открыть книгу поселения", "Open the settlement ledger"), "resident_book", "")
	ledger_option.tooltip_text = _t("Книга находится у алтаря на вечевом дворе.", "The ledger is at the village altar.")
	settlement_controls.add_child(ledger_option)
	settlement_controls.add_child(HSeparator.new())
	settlement_stock = _label("", 15, BONE)
	settlement_controls.add_child(settlement_stock)
	settlement_winter = _label("", 15, BONE)
	settlement_winter.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	settlement_controls.add_child(settlement_winter)
	open_storage_button = _button(_t("Открыть хранилище", "Open storage"), "open_storage", "")
	settlement_controls.add_child(open_storage_button)
	settlement_controls.add_child(_label(_t("Подойдите ко входу в амбар или своего дома.", "Approach the entrance of a storehouse or your house."), 14, DIM))

	interaction_panel = _menu("building_use", _t("Постройка", "Building"), Rect2(20, 40, 413, 0))
	interaction_title = _label("", 21, GOLD, true)
	interaction_panel.add_child(interaction_title)
	interaction_status = _label("", 14, BONE)
	interaction_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	interaction_panel.add_child(interaction_status)
	interaction_actions = _column(7)
	interaction_panel.add_child(interaction_actions)
	interaction_stock = _column(6)
	interaction_panel.add_child(interaction_stock)
	_build_stock_selector(interaction_stock)
	interaction_stock.hide()

	var chart := _menu("map", _t("Карта региона", "Regional map"), Rect2(-450, 82, 900, 778), true)
	var summary_row := _row(6)
	chart.add_child(summary_row)
	map_summary = _label("", 15, DIM)
	map_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary_row.add_child(map_summary)
	for step: Array in [["−", 1.0 / TerrainMap.CLICK_ZOOM, _t("Отдалить", "Zoom out")], ["+", TerrainMap.CLICK_ZOOM, _t("Приблизить", "Zoom in")]]:
		var button := _button(step[0], "", "")
		button.custom_minimum_size = Vector2(40, 30)
		button.tooltip_text = step[2]
		button.pressed.connect(func() -> void: main_map.zoom_step(step[1]))
		summary_row.add_child(button)
	main_map = TerrainMap.new()
	main_map.language = language
	main_map.chart = map_chart
	main_map.radius = 35
	main_map.show_world = true
	main_map.language = language
	var lens := MapLens.new()
	lens.setup(main_map, false)
	main_map.mouse_filter = Control.MOUSE_FILTER_STOP
	lens.custom_minimum_size = Vector2(450, 100)
	lens.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lens.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sheet := _row(14)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chart.add_child(sheet)
	sheet.add_child(lens)
	# The legend stands beside the map, because below it every line would take height from the map.
	var legend := _column(2)
	legend.custom_minimum_size.x = 370
	sheet.add_child(legend)
	for entry: Array in [
		[_t("Круг — вы · Квадрат — житель · Ромб — пленные", "Circle — you · Square — resident · Diamond — captives"), DIM],
		[_t("Голубой круг с именем — друг, красный — друг упал", "Blue circle with a name — friend, red — fallen friend"), DIM],
		[_t("Треугольник — опасность · Рыжие камни — железо", "Triangle — warning · Rusty rocks — iron"), DIM],
		[_t("Крест — лагерь Серых Плащей с сундуком", "Cross — Greycloak camp with a chest"), GOLD],
		[_t("R — Обвалившийся дозор · C — Стоянка углежогов", "R — Ruined lookout · C — Charcoal camp"), GOLD],
		[_t("К — Кузня Первой искры · Ш — Шахта Падшего короля · Д — Двор забытых клятв · М — Медвежий распадок · ? — неизвестно",
			"S — Sparkfall smithy · M — Mine of the Lost King · H — Hall of Broken Oaths · B — Bear hollow · ? — unknown"), GOLD],
		[_t("Серая буква или крест — добыча уже взята", "Grey letter or cross — treasure taken"), GOLD],
		[_t("В красная — Воронья слобода у Серых Плащей, зелёная — ваш Вороний пост", "Red V — Vale of Crows held by Greycloaks, green — your Crow outpost"), GOLD],
		[_t("Колесо — обоз · Плюс — раненый коробейник · Лапа — стая с пустошей", "Wheel — convoy · Plus — wounded peddler · Paw — wasteland pack"), GOLD],
		[_t("Две черты — мост, рыжие — мост сломан · Три точки — брод", "Two lines — bridge, orange — broken bridge · Three dots — ford"), GOLD],
		[_t("Толстая черта — плотина, жёлтая — она полна", "Thick line — dam, yellow — it is full"), GOLD],
		[_t("Красная стрелка — путь Серых Плащей", "Red arrow — where Greycloaks come"), GOLD],
	]:
		var line := _label(entry[0], 13, entry[1])
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		legend.add_child(line)
	chart.add_child(_label(_t("Щелчок или колесо — ближе · Правая кнопка — дальше · Зажмите и ведите — сдвинуть",
		"Click or wheel — closer · Right click — farther · Hold and drag — move"), 14, DIM))

func _build_preview_info() -> void:
	preview_info = _plate(INK, EDGE, Vector4(14, 10, 14, 10))
	preview_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin(preview_info, 0.5, 1.0, Rect2(-278, -245, 556, 110))
	var stack := _column(4)
	preview_info.add_child(stack)
	preview_title = _label("", 20, GOLD, true)
	preview_cost = _label("", 15, BONE)
	preview_status = _label("", 15, BONE)
	for line in [preview_title, preview_cost, preview_status]:
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		stack.add_child(line)
	preview_info.hide()

func show_placement(kind: String, pocket: Dictionary, reason: String, valid: bool, sections := 1) -> void:
	preview_info.visible = not kind.is_empty()
	if kind.is_empty():
		return
	preview_cost.show()
	var definition: Resource = Economy.BUILDINGS[kind]
	var title := _building_name(kind)
	var price: Dictionary = Placement.fence_cost(kind, sections) if sections > 1 else definition.cost()
	var cost := cost_text(price, pocket)
	if sections > 1:
		title += " × %d" % sections
	if title != preview_title.text:
		preview_title.text = title
	if cost != preview_cost.text:
		preview_cost.text = cost
	if reason != preview_status.text:
		preview_status.text = reason
		preview_status.add_theme_color_override("font_color", Color("b4d193") if valid else Color("f2ae93"))

## Shows what a click would take down, and what comes back.
func show_demolition(title: String, returned: Dictionary, status: String, allowed: bool) -> void:
	preview_info.show()
	var parts := PackedStringArray()
	for item: String in returned:
		parts.append("%s %d" % [InventoryUI.item_name(item, language), returned[item]])
	preview_title.text = title
	preview_cost.text = "" if parts.is_empty() else _t("Вернётся: %s", "You get back: %s") % " · ".join(parts)
	preview_cost.visible = not parts.is_empty()
	preview_status.text = status
	preview_status.add_theme_color_override("font_color", BONE if allowed else Color("f2ae93"))

func _near_storage(frame: Dictionary, player: Dictionary) -> String:
	var closest := INF
	var target := ""
	for id: String in frame.get("storages", {}):
		var storage: Dictionary = frame.storages[id]
		if storage.get("type") not in ["warehouse", "player_house"] or float(storage.get("progress", 0.0)) < 100.0 or not storage.get("near", false):
			continue
		var record: Dictionary = frame.get("buildings", {}).get(id, {})
		var distance := Placement.point(player).distance_squared_to(Vector2(Placement.entrance_of(record)))
		if distance < closest:
			closest = distance
			target = id
	return target

func update_interaction(kind: String, detail: String, actions: Array, storage: Variant = null, title := "") -> void:
	interaction_title.text = _building_name(kind) if title.is_empty() else title
	interaction_status.text = detail
	if actions != interaction_keys:
		interaction_keys = actions.duplicate(true)
		for widget in interaction_actions.get_children():
			interaction_actions.remove_child(widget)
			widget.queue_free()
		for action: Array in actions:
			var button := _button(action[0], "building_action", action[1])
			button.disabled = action.size() > 2 and bool(action[2])
			interaction_actions.add_child(button)
	var show_storage := storage is Dictionary
	if show_storage:
		stock_values = storage
		_update_stock_selection()
	interaction_stock.visible = show_storage

func close_interaction() -> void:
	interaction_stock.hide()

func _menu(key: String, title: String, box: Rect2, centered := false) -> VBoxContainer:
	var pane := _plate(INK, EDGE, Vector4(20, 16, 20, 18))
	pane.mouse_filter = Control.MOUSE_FILTER_STOP
	_pin(pane, 0.5 if centered else 0.0, 0.0, box)
	var contents := _column(10)
	pane.add_child(contents)
	var heading := _row(13)
	contents.add_child(heading)
	heading.add_child(Royal.image("build" if key=="building_use" else key,Vector2(25,25)))
	var caption := _label(title, 24, BONE, true)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(caption)
	var close := _button("", "panel", "")
	Royal.close(close)
	heading.add_child(close)
	var divider := HSeparator.new()
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	contents.add_child(divider)
	panel_views[key] = pane
	pane.hide()
	return contents

func _build_stock_selector(parent: VBoxContainer) -> void:
	stock_picker = OptionButton.new()
	stock_picker.custom_minimum_size.y = 32.0
	for kind: String in Items.STORABLE:
		stock_picker.add_item(InventoryUI.item_name(kind, language))
		stock_picker.set_item_metadata(stock_picker.item_count - 1, kind)
	stock_picker.select(0)
	stock_picker.item_selected.connect(func(_index: int) -> void: _update_stock_selection())
	parent.add_child(stock_picker)
	var row := _row(6)
	parent.add_child(row)
	stock_amount = _label("", 15, DIM)
	stock_amount.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(stock_amount)
	for action: String in ["deposit", "withdraw"]:
		var label := _t("Внести", "Deposit") if action == "deposit" else _t("Забрать", "Take")
		var button := _button(label, "", "")
		button.pressed.connect(func() -> void: ui_action.emit(action, _selected_stock_kind()))
		row.add_child(button)

func _selected_stock_kind() -> String:
	return str(stock_picker.get_item_metadata(stock_picker.selected))

func _update_stock_selection() -> void:
	var kind := _selected_stock_kind()
	stock_amount.text = _t("В амбаре  %d", "Stored  %d") % int(stock_values.get(kind, 0))

func _pin(control: Control, horizontal: float, vertical: float, box: Rect2) -> void:
	add_child(control)
	control.anchor_left = horizontal
	control.anchor_right = horizontal
	control.anchor_top = vertical
	control.anchor_bottom = vertical
	control.offset_left = box.position.x
	control.offset_top = box.position.y
	control.offset_right = box.end.x
	control.offset_bottom = box.end.y
	if control is PanelContainer:
		Royal.keep_fit(control)

func _row(gap: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", gap)
	return row

func _column(gap: int) -> VBoxContainer:
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", gap)
	return stack

func _label(value: String, font_size: int, tint: Color, display := false) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	if display:
		label.add_theme_font_override("font", display_font)
	return label

## How many barbarians are left and how whole their engines are.
func _refresh_raid(raid: Dictionary) -> void:
	raid_badge.visible = raid.get("state") == "active"
	if not raid_badge.visible:
		return
	raid_count.text = _t("Серых Плащей осталось %d из %d", "Greycloaks remaining %d of %d") % [int(raid.get("remaining", 0)), int(raid.get("size", 0))]
	var special := str(raid.get("scenario", ""))
	if not special.is_empty():
		raid_count.text = RaidScenarios.title(special, language) + "  ·  " + raid_count.text
	var queued := int(raid.get("reinforcements", 0))
	if queued > 0:
		raid_count.text += _t("  ·  В бою %d  ·  В пути %d", "  ·  Fighting %d  ·  Incoming %d") % [int(raid.active_count), queued]
		var arrival := ceili(float(raid.get("reinforcement_in", 0.0)))
		if arrival > 0:
			raid_count.text += _t(" (%d с)", " (%d s)") % arrival
	if raid.get("post", false):
		raid_count.text = _t("Вороний пост", "Crow outpost") + "  ·  " + raid_count.text
	for engine: Dictionary in raid.get("engines", []):
		raid_count.text += "  ·  %s %d%%" % [Engines.text(str(engine.variant), "", language), ceili(100.0 * float(engine.health) / float(engine.max_health))]

## Shows how long the village has to get ready. Below zero there is nothing to warn of.
func warn_of_raid(seconds: float, on_post := false) -> void:
	raid_alarm.visible = seconds >= 0.0
	if raid_alarm.visible:
		var left := ceili(seconds)
		@warning_ignore("integer_division")
		raid_alarm_time.text = (_t("Нападут на Вороний пост через %d:%02d", "They attack the Crow outpost in %d:%02d") if on_post \
			else _t("До нападения %d:%02d", "They attack in %d:%02d")) % [left / 60, left % 60]

## Health of the leaders who came with the raid.
func _refresh_bosses(raid: Dictionary) -> void:
	var bosses: Array = raid.get("bosses", []) if raid.get("state") == "active" else []
	for index in boss_plates.size():
		var row: Dictionary = boss_plates[index]
		row.plate.visible = index < bosses.size()
		if not row.plate.visible:
			continue
		var boss: Dictionary = bosses[index]
		row.title.text = "%s   %d / %d" % [Bosses.title(str(boss.variant), language), ceili(float(boss.health)), ceili(float(boss.max_health))]
		row.health.max_value = float(boss.max_health)
		row.health.value = float(boss.health)

func _bar(tint: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.max_value = 100
	bar.value = 100
	bar.custom_minimum_size = Vector2(0, 9)
	Royal.bar(bar, tint)
	return bar

func _plate(fill: Color, line: Color, padding: Vector4) -> PanelContainer:
	var plate := PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var design: StyleBox = Royal.card(padding) if fill == INK else Royal.flat(fill, line, 1, padding)
	plate.add_theme_stylebox_override("panel", design)
	return plate

func _button(title: String, action: String, value: String) -> Button:
	var button := Button.new()
	button.text = title
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, 37)
	button.add_theme_font_size_override("font_size", DEFAULT_SIZE)
	Royal.faces(button, "plain", BUTTON_MARGINS)
	if not action.is_empty():
		button.pressed.connect(func() -> void: ui_action.emit(action, value))
	return button

func _t(russian: String, english: String) -> String:
	return russian if language == "ru" else english
