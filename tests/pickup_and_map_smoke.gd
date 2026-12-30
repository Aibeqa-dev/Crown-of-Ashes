extends SceneTree
## Resources go to the backpack, things held in hand to the hotbar, a dropped backpack opens only for its owner, the map zooms and shows friends.

const Sim = preload("res://scripts/simulation.gd")
const Saves = preload("res://scripts/save_system.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const World = preload("res://scripts/world_system.gd")
const HUD = preload("res://scripts/game_ui.gd")
const Chart = preload("res://scripts/map_chart.gd")
const SEED := 1848

var path := "user://pickup-qa-%d.json" % Time.get_ticks_usec()
var failed := false
var asked_panel := ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_slots()
	_backpacks()
	_overview()
	await _map()
	await _chart()
	for suffix: String in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if not failed:
		print("PICKUP_AND_MAP_OK slots, owned backpacks, saves, friends, map zoom and chart")
	quit(1 if failed else 0)

func _slots() -> void:
	var bag := Pack.new_bag()
	Pack.add(bag, "stone", 5)
	_check(bag[0].is_empty() and bag[Pack.HOTBAR_COUNT].get("item") == "stone", "a resource goes to the backpack")
	bag[2] = {"item": "wood", "qty": 3}
	Pack.add(bag, "wood", 4)
	_check(int(bag[2].qty) == 3 and bag[Pack.HOTBAR_COUNT + 1] == {"item": "wood", "qty": 4}, "a stack on the hotbar does not attract resources")
	Pack.add(bag, "arrow", 5)
	Pack.add(bag, "bandage", 1)
	_check(bag[0].is_empty() and bag[1].is_empty(), "arrows and bandages go to the backpack too")
	Pack.add_with_durability(bag, "stone_sword", 7)
	_check(bag[0].get("item") == "stone_sword" and Pack.remaining_durability(bag[0]) == 7, "a weapon takes the first free hotbar slot")
	Pack.add(bag, "axe_2", 1)
	Pack.add(bag, "pickaxe", 1)
	_check(bag[1].get("item") == "axe_2" and bag[3].get("item") == "pickaxe", "improved weapons and tools do the same")
	for index in range(Pack.HOTBAR_COUNT):
		if bag[index].is_empty():
			bag[index] = {"item": "rope", "qty": 1}
	Pack.add(bag, "bow", 1)
	_check(bag.slice(Pack.HOTBAR_COUNT).any(func(slot: Dictionary) -> bool: return slot.get("item") == "bow"), "with a full hotbar a weapon goes to the backpack")
	bag = Pack.new_bag()
	for index in range(Pack.HOTBAR_COUNT, Pack.SLOT_COUNT):
		bag[index] = {"item": "clay", "qty": Pack.STACK_LIMIT}
	_check(Pack.capacity(bag, "stone") > 0 and Pack.add(bag, "stone", 5) == 5 and bag[0].get("item") == "stone", "a full backpack does not lose the find")

func _friends(sim: Sim, ids: Array[String]) -> void:
	var first: Dictionary = sim.data.players[ids[0]]
	var second: Dictionary = sim.data.players[ids[1]]
	var place := Sim.position(second)
	second.x = place.x + 90.0
	sim.refresh_spatial()
	var frame := sim.snapshot(ids[0])
	_check(not frame.players.has(ids[1]) and frame.friends.keys() == [ids[1]] and frame.friends[ids[1]].name == second.name
			and Sim.position(frame.friends[ids[1]]).is_equal_approx(Sim.position(second)), "a friend far away is told to the map")
	_check(sim.snapshot(ids[1]).friends.keys() == [ids[0]] and sim.snapshot(ids[1]).friends[ids[0]].name == first.name, "and the other way round")
	second.x = place.x
	sim.refresh_spatial()

func _backpacks() -> void:
	var sim := Sim.new()
	_check(sim.open(SEED, path).is_empty(), "open the world")
	# The first peer is the host.
	var ids: Array[String] = []
	for peer in [1, 2]:
		ids.append(sim.login(peer, "pickup-qa-%d" % peer, ["Хозяин", "Гость"][peer - 1]))
	_friends(sim, ids)
	for victim in 2:
		var other := 1 - victim
		var owner: Dictionary = sim.data.players[ids[victim]]
		var thief: Dictionary = sim.data.players[ids[other]]
		owner.bag = Pack.new_bag()
		owner.bag[Pack.HOTBAR_COUNT] = {"item": "stone", "qty": 9}
		owner.bag[4] = {"item": "bow", "qty": 1}
		var place := Sim.position(owner)
		sim.respawn(ids[victim], owner)
		var pack_id: String = sim.data.death_packs.keys()[0]
		for hero: Dictionary in [owner, thief]:
			hero.x = place.x
			hero.y = place.y
		thief.bag = Pack.new_bag()
		sim.clock += 5.0
		sim.refresh_spatial()
		var seen: Dictionary = sim.snapshot(ids[other]).drops.get(pack_id, {})
		_check(seen.get("owner") == ids[victim] and seen.get("owner_name") == owner.name and not seen.has("bag"), "others see whose backpack it is")
		_check(sim.command(other + 1, "pickup", [pack_id]) == "not_your_pack" and thief.bag == Pack.new_bag(), "player %d cannot take the backpack of player %d" % [other + 1, victim + 1])
		_check(sim.save() == OK, "save")
		var restored := Sim.new()
		_check(restored.open(SEED, path).is_empty() and restored.data.death_packs[pack_id].owner == ids[victim], "the owner is saved")
		sim.clock += 1.0
		_check(sim.command(victim + 1, "pickup", [pack_id]) == "picked_up:10" and sim.data.death_packs.is_empty(), "the owner takes it back")
		_check(owner.bag[0].get("item") == "bow" and owner.bag[Pack.HOTBAR_COUNT].get("item") == "stone", "the bow returns to the hotbar, stones to the backpack")
	var hero: Dictionary = sim.data.players[ids[1]]
	sim.data.death_packs["d_old"] = {"x": hero.x, "y": hero.y, "bag": Pack.from_legacy({"stone": 2}), "clothing": ""}
	_check(Saves.write_world(path, sim.data) == OK and Sim.new().open(SEED, path).is_empty(), "a backpack without an owner still loads")
	sim.clock += 1.0
	_check(sim.command(2, "pickup", ["d_old"]) == "picked_up:2", "and anyone may take it")

func _overview() -> void:
	var world := World.new(SEED, World.LARGE_LAYOUT)
	var area := world.map_bounds()
	var request := Chart.Overview.new(world)
	var map := HUD.TerrainMap.new()
	map.install_overview(world, request.finish())
	world.set_trenches([Vector2i(1, 0)])
	world.set_river({Vector2i(2, 0): true}, {})
	var prepared := map._overview_image(area, true)
	_check(prepared == request.finish() and map._prepared_overview == null, "early map consumes the prepared image once")
	var direct := map._overview_image(area, true)
	_check(prepared.get_data() == direct.get_data(), "early map matches every ground pixel including trenches and channels")
	_check(world._chunks.is_empty(), "painting the overview leaves live chunks alone")
	map.free()

func _map() -> void:
	root.size = Vector2i(1440, 900)
	var hud := HUD.new()
	root.add_child(hud)
	hud.setup("ru")
	hud.size = Vector2(1440, 900)
	hud.ui_action.connect(func(action: String, value: String) -> void: asked_panel = action + ":" + value)
	var world := World.new(SEED, World.LARGE_LAYOUT)
	hud.set_map(world, {"players": {"p": {"x": 10, "y": 6}}}, "p")
	await _frames(3)
	var corner: Control = hud.mini_map.get_parent().get_parent()
	await _click(corner.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	_check(asked_panel == "panel:map", "a click on the corner map opens the big one")
	hud.show_panel("map")
	await _frames(3)
	var map: HUD.TerrainMap = hud.main_map
	map.queue_redraw()
	await _frames(2)
	_check(map.zoom == 1.0 and map.board_rect.has_area(), "the map opens whole")
	var spot := map.board_rect.position + map.board_rect.size * Vector2(0.7, 0.4)
	var before := _tile_at(map, spot)
	await _click(map.global_position + spot, MOUSE_BUTTON_LEFT)
	_check(map.zoom > 1.5 and _tile_at(map, spot).is_equal_approx(before), "a click brings the place under the pointer closer")
	for _index in 20:
		await _click(map.global_position + spot, MOUSE_BUTTON_WHEEL_UP)
	_check(map.zoom == HUD.TerrainMap.MAX_ZOOM and _tile_at(map, spot).is_equal_approx(before), "the wheel zooms up to the limit")
	var middle := map.focus
	await _drag(map.global_position + spot, Vector2(-60, 30))
	_check(map.zoom == HUD.TerrainMap.MAX_ZOOM and map.focus.x > middle.x and map.focus.y < middle.y, "a drag moves the map and does not zoom")
	await _drag(map.global_position + spot, Vector2(9000, 9000))
	var bounds: Rect2i = world.map_bounds()
	_check(map.focus.x > bounds.position.x and map.focus.y > bounds.position.y, "the map does not leave the window")
	for _index in 8:
		await _click(map.global_position + spot, MOUSE_BUTTON_RIGHT)
	_check(map.zoom == 1.0 and map.focus.is_equal_approx(Rect2(bounds).get_center()), "the right button returns the whole map")
	map.zoom_step(2.0)
	hud.show_panel("")
	hud.show_panel("map")
	_check(map.zoom == 1.0, "the next opening starts with the whole map")
	hud.queue_free()

func _chart() -> void:
	var world := World.new(SEED)
	var chart := Chart.new()
	chart.survey(world)
	while not chart.is_ready():
		await process_frame
		chart.survey(world)
	var tree := Vector2i(1000, 0)
	var matches := true
	for y in range(-12, 13):
		for x in range(-12, 13):
			var pixel := _codes(chart, Vector2i(x, y))
			matches = matches and pixel.r8 == world.map_tile(Vector2i(x, y)) and World.RESOURCE_NAMES[pixel.g8] == world.resource_at(Vector2i(x, y))
			if pixel.g8 == 1:
				tree = Vector2i(x, y)
	_check(matches and tree.x < 1000, "the chart repeats the ground and resources of the world")
	var key := "%d,%d" % [tree.x, tree.y]
	var house := {"type": "house", "x": 4, "y": 4, "width": 2, "height": 2, "progress": 100.0}
	chart.observe({"buildings": {"b1": house}, "deposits": {key: {"x": tree.x, "y": tree.y, "left": 0}}}, Vector2.ZERO)
	_check(chart.buildings.has("b1") and _codes(chart, tree).g8 == 0, "a seen house appears and a felled tree goes away")
	chart.observe({}, Vector2(100.0, 0.0))
	_check(chart.buildings.has("b1") and _codes(chart, tree).g8 == 0, "both are remembered from afar")
	chart.observe({}, Vector2.ZERO)
	_check(chart.buildings.is_empty() and _codes(chart, tree).g8 == 1, "a razed house goes away and a grown tree returns")

func _codes(chart: Chart, cell: Vector2i) -> Color:
	return chart._codes.get_pixelv(cell - chart.area.position)

func _tile_at(map: HUD.TerrainMap, point: Vector2) -> Vector2:
	return map.focus + (point - map.board_rect.get_center()) / map._tile_size

func _mouse(point: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = button
	event.pressed = pressed
	root.push_input(event, true)

func _move(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	root.push_input(event, true)

func _click(point: Vector2, button: MouseButton) -> void:
	_move(point)
	_mouse(point, button, true)
	_mouse(point, button, false)
	await _frames(1)

func _drag(point: Vector2, by: Vector2) -> void:
	_move(point)
	_mouse(point, MOUSE_BUTTON_LEFT, true)
	_move(point + by * 0.5)
	_move(point + by)
	_mouse(point + by, MOUSE_BUTTON_LEFT, false)
	await _frames(2)

func _frames(count: int) -> void:
	for _index in count:
		await process_frame

func _check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		printerr("PICKUP_AND_MAP_FAILED ", message)
