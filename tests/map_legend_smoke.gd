extends SceneTree
## The legend of the map shows the very mark first and its name after it, and all of it fits beside the map.
## godot --headless --path . -s tests/map_legend_smoke.gd [-- --out=/folder]   (pictures need a window)

const Hud = preload("res://scripts/game_ui.gd")
const Marks = preload("res://scripts/map_marks.gd")
const World = preload("res://scripts/world_system.gd")
const Chart = preload("res://scripts/map_chart.gd")
const RiverSites = preload("res://scripts/river_sites.gd")
const SHAPES := ["круг", "квадрат", "ромб", "треугол", "крест", "колесо", "плюс", "лапа", "черт", "точк", "стрелк", "букв",
	"circle", "square", "diamond", "triangle", "cross", "wheel", "plus", "paw", "line", "dots", "arrow", "letter"]

var failed := false
var out := ""

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	_run.call_deferred()

func check(valid: bool, reason: String) -> void:
	if not valid:
		printerr("MAP_LEGEND_FAILED ", reason)
		failed = true

func _run() -> void:
	root.size = Vector2i(1440, 900)
	var world := World.new(1848, World.LARGE_LAYOUT)
	var chart := Chart.new()
	chart.survey(world)
	while not chart.is_ready():
		await process_frame
		chart.survey(world)
	for language in ["ru", "en"]:
		await _check_legend(language, world, chart)
	if not failed:
		print("MAP_LEGEND_OK every name has its mark before it, no mark is described in words, the legend fits")
	quit(1 if failed else 0)

func _check_legend(language: String, world: World, chart: Chart) -> void:
	var hud := Hud.new()
	root.add_child(hud)
	hud.setup(language)
	hud.main_map.chart = chart
	hud.show_panel("map")
	hud.set_map(world, _frame(world), "p")
	for _index in 4:
		await process_frame
	var samples := hud.find_children("*", "Control", true, false).filter(func(node: Node) -> bool: return node is Marks.Sample)
	var entries := 0
	for part: Array in Marks.legend(language, ThemeDB.fallback_font):
		entries += part.size()
	var rows := {}
	for sample: Control in samples:
		rows[sample.get_parent()] = true
	check(rows.size() == entries and entries > 20, "every entry of the legend is shown " + language)
	var pane: Control = hud.panel_views.map
	var titles := PackedStringArray()
	for row: Control in rows:
		var title: Label = row.get_child(-1)
		titles.append(title.text)
		check(row.get_child(0) is Marks.Sample and not title.text.is_empty(), "the mark stands before the name: " + title.text)
		check(title.get_global_rect().position.x >= row.get_child(-2).get_global_rect().end.x, "the name does not cover the mark: " + title.text)
		check(pane.get_global_rect().encloses(row.get_global_rect()), "the row is inside the window: " + title.text)
		for word in SHAPES:
			check(not title.text.to_lower().contains(word), "a mark is described in words: " + title.text)
	_check_titles(titles, language)
	check(Rect2(Vector2.ZERO, hud.size).encloses(pane.get_global_rect()), "the window fits the screen " + language)
	check(hud.main_map.board_rect.size.x >= 470.0, "the legend does not squeeze the map " + language)
	if not out.is_empty():
		DirAccess.make_dir_recursive_absolute(out)
		await create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("map-%s.png" % language))
	hud.free()

## The legend uses the same names as the event notices, locations and inventory.
func _check_titles(titles: PackedStringArray, language: String) -> void:
	var ru := language == "ru"
	var expected := PackedStringArray([
		"Лагерь Серых Плащей с сундуком" if ru else "Greycloak camp with a chest",
		"Лагерь Елшибека" if ru else "Elshibek’s camp",
		"Путь Серых Плащей" if ru else "Greycloak raid route",
		Hud.InventoryUI.item_name("iron_ore", language),
		Hud.Village.text(Hud.Village.TITLE, language),
		Hud.Village.text(Hud.Village.POST_TITLE, language),
	])
	for kind: String in Hud.MapEvents.TITLES:
		expected.append(Hud.MapEvents.title(kind, language))
	for kind: String in Hud.Sites.TITLES:
		expected.append(Hud.Sites.TITLES[kind][0 if ru else 1])
	for kind: String in Hud.Places.KINDS:
		expected.append(Hud.Places.text(kind, "title", language))
	for title in expected:
		check(titles.count(title) == 1, "the map names this entry once: " + title)

## One of everything that the map can mark.
func _frame(world: World) -> Dictionary:
	var plan := RiverSites.plan(world)
	var river := {}
	var way := {}
	for id: String in plan:
		if plan[id].kind == RiverSites.DAM:
			river[id] = {"state": "ready"}
		else:
			river[id] = {"broken": river.size() % 2 == 1}
			var middle := Vector2(plan[id].near + plan[id].far) * 0.5
			way = {"id": id, "x": middle.x, "y": middle.y - 20.0}
	return {
		"players": {"p": {"x": 0, "y": 0}}, "friends": {"f": {"x": 14, "y": 4, "name": "Ярослав"}, "g": {"x": -14, "y": 4, "name": "Алёна"}},
		"fallen": {"g": {}}, "residents": {"r": {"x": 4, "y": 6}}, "map_marks": {"w": {"x": 0, "y": -12}},
		"camps": {"a": {"x": 24, "y": 18, "captives": 1, "remaining": 3}, "b": {"x": -24, "y": 18, "captives": 0, "remaining": 3},
			"c": {"x": -34, "y": 18, "captives": 0, "opened": true}, "e": {"x": -34, "y": 26, "captives": 0, "remaining": 1, "loner": true}},
		"sites": {"s": {"x": 30, "y": -10, "kind": "ruins"}, "t": {"x": -30, "y": -10, "kind": "old_camp"}},
		"places": {"1": {"x": 0, "y": 30, "kind": "smithy", "taken": false}, "2": {"x": 12, "y": 30, "kind": "mine", "taken": true},
			"3": {"x": 24, "y": 30, "kind": "", "taken": false}},
		"village": {"x": -12, "y": 30, "seen": true, "held": false}, "river": river, "raid": {"state": "scheduled", "way": way},
	}
