extends "res://tests/raid_warriors_views.gd"
## Draws the same moments with the new graphics of the game and with the grim look on top, from one camera.
## godot --path . --fixed-fps 30 --resolution 1920x1080 -s GraphicsOverhaul/DemoScenes/mood_views.gd -- --out=/folder [--only=fire,day,rain,winter,fight] [--state=before,after]
## With --old the grim look lies over the old graphics of the game.

const Village = preload("res://tests/winter_worlds.gd")
const Wind = preload("res://scripts/wind.gd")
const Overhaul = preload("res://GraphicsOverhaul/graphics_overhaul.gd")
const Mood = preload("res://GraphicsOverhaul/Mood/mood_overhaul.gd")
const DAY := Calendar.DAY_SECONDS
## Second of the calendar, height of the picture in cells, building in its middle, seconds to run before the picture.
const MOMENTS := {
	"fire": [DAY * 2.0 + 290.0, 6.5, "campfire", 2.0],
	"day": [DAY * 2.0 + 12.0, 10.0, "house", 2.0],
	"rain": [DAY * 2.0 + 150.0, 9.0, "campfire", 14.0],
	"winter": [DAY * 7.0 + 285.0, 10.0, "house", 6.0],
	"fight": [DAY * 2.0 + 290.0, 3.6, "", 2.0],
}
const DRAWN := 6
const FIGHTERS := ["shieldman", "arsonist", "brute", ""]

var mood: Node

func _run() -> void:
	var options := {}
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	if not options.has("out"):
		printerr("MOOD_VIEWS_FAILED pass -- --out=folder")
		quit(1)
		return
	out = options.out
	DirAccess.make_dir_recursive_absolute(out)
	for id: String in options.get("only", ",".join(PackedStringArray(MOMENTS.keys()))).split(","):
		if view != null:
			view.queue_free()
			await process_frame
		await _show_moment(id, options.get("state", "before,after").split(","))
	print("MOOD_VIEWS_OK ", out)
	quit(0)

func _show_moment(id: String, states: PackedStringArray) -> void:
	var moment: Array = MOMENTS[id]
	if id == "fight":
		wave = 5
		_begin()
		friend = sim.login(2, FRIEND_KEY, "Лада")
	else:
		sim = Sim.new()
		sim.open(Worlds.SEED, "user://mood-%d.json" % Time.get_ticks_usec())
		hero = sim.login(1, KEY, "Мирон")
		Village.settle(sim, hero, 0.0, {"log": 6})
	var middle := Vector2.ZERO
	for building: Dictionary in sim.data.buildings.values():
		if building.type == moment[2]:
			middle = Vector2(building.x, building.y)
	view = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_display_preferences("high", false, "E")
	Overhaul.apply(view, not "--old" in OS.get_cmdline_user_args())
	mood = Mood.attach(view)
	if mood == null:
		printerr("MOOD_VIEWS_FAILED needs Forward+")
		quit(1)
		return
	var near := _free_spot(middle, Vector2(0.6, 1.6))
	if id == "fight":
		middle = _open_field()
		_stage_fight(middle)
	else:
		_put(sim.data.players[hero], near, middle - near)
	sim.refresh_spatial()
	var frame: Dictionary = sim.snapshot(hero).duplicate(true)
	view._zoom = float(moment[1])
	view.camera.size = view._zoom
	var begin := float(moment[0]) - float(moment[3])
	var steps := ceili(float(moment[3]) * 30.0)
	mood.enabled = states[0] == "after"
	# Drawing is slow without a video card, and only the last frames matter. The rain and the snow run without it.
	RenderingServer.render_loop_enabled = false
	for index in steps:
		if index % 3 == 0:
			frame.calendar_time = begin + index / 30.0
			view.set_snapshot(frame.duplicate(true), "")
		view.snap_focus(middle)
		await process_frame
	for state in states:
		mood.enabled = state == "after"
		RenderingServer.render_loop_enabled = true
		for _index in DRAWN:
			view.snap_focus(middle)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [id, state]))
		RenderingServer.render_loop_enabled = false
		print("view %s %s %.0f s" % [id, state, Time.get_ticks_msec() * 0.001])
	RenderingServer.render_loop_enabled = true

## Two heroes with drawn swords and four raiders around them, in the middle of a blow.
func _stage_fight(spot: Vector2) -> void:
	var kept: Array[Dictionary] = []
	for id: String in sim.data.bandits.keys():
		var bandit: Dictionary = sim.data.bandits[id]
		if bandit.get("raid_id", "") == "":
			continue
		if bandit.get("variant", "") not in FIGHTERS or kept.size() >= 5 or kept.filter(func(other: Dictionary) -> bool: return other.get("variant", "") == bandit.get("variant", "")).size() >= 2:
			sim.data.bandits.erase(id)
		else:
			kept.append(bandit)
	# A fire in the open field, beside the fighters.
	var fire: String = sim.place_building(sim.settlement_owner(hero), "campfire", Vector2i(spot + Vector2(-1.5, 1.5)), {})
	if sim.data.buildings.has(fire):
		sim.data.buildings[fire].progress = 100.0
		sim.building_finished(sim.data.buildings[fire])
	print("fighters ", kept.map(func(bandit: Dictionary) -> String: return bandit.get("variant", "")), ", fire ", fire)
	for id: String in [hero, friend]:
		var player: Dictionary = sim.data.players[id]
		player.held_item = "iron_sword"
		player.clothing = "padded_clothing"
		_put(player, spot + Vector2(0.45, -0.45) * (1.0 if id == hero else -1.0), Vector2(1.0, 1.0) if id == hero else Vector2(-1.0, 1.0))
	sim.data.players[hero].swing_until = sim.clock + 0.2
	for index in kept.size():
		var way := Vector2.from_angle(TAU * (index + 0.35) / kept.size())
		_put(kept[index], spot + way * 1.35, -way)
		kept[index].health = float(kept[index].health) * (0.45 + 0.1 * index)
		if index % 2 == 0:
			kept[index].swing_until = sim.clock + 0.2

## A meadow away from the ruins and the cages, with the trees around it cleared.
func _open_field() -> Vector2:
	var ruins := _meadow()
	for distance in range(12, 30):
		for step in 24:
			var spot := (_middle() + Vector2.from_angle(TAU * step / 24.0) * distance).round()
			var clear := spot.distance_to(ruins) > 9.0
			for x in range(-3, 4):
				for y in range(-3, 4):
					clear = clear and sim.can_move(spot + Vector2(x, y))
			for camp: Dictionary in sim.data.rescue_camps.values():
				clear = clear and Vector2(camp.x, camp.y).distance_to(spot) > 9.0
			if clear:
				Worlds.clear_glade(sim, Vector2i(spot))
				return spot
	return ruins

func _free_spot(middle: Vector2, wanted: Vector2) -> Vector2:
	for turn in 16:
		var spot := middle + wanted.rotated(TAU * turn / 16.0)
		if sim.can_move(spot):
			return spot
	return middle + wanted
