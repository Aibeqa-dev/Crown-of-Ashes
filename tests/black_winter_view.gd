extends "res://tests/village_picture.gd"
## Films the black winter over a ready village: the sky closes, the white with the fires, the wolves that come out of it.
## godot --path . --fixed-fps 24 --resolution 1280x720 -s tests/black_winter_view.gd -- --out=/folder --scene=before|rise|day|night|ring|wolves
##     [--frames=1] [--warm=6] [--zoom=11] [--lead=4] [--dark=1]   (needs a window)

const Wind = preload("res://scripts/wind.gd")
const BLACK := 2.0 * Calendar.YEAR_SECONDS - Calendar.SEASON_SECONDS
const MOMENTS := {"before": 8.0, "rise": 12.0, "day": 110.0, "night": 330.0, "wolves": 130.0, "ring": 330.0}

func _run() -> void:
	_open_village("black-winter-view")
	var scene: String = options.get("scene", "day")
	var step := 1.0 / float(options.get("fps", "24"))
	var warm := float(options.get("warm", "6"))
	var zoom := float(options.get("zoom", "11"))
	var frames := int(options.get("frames", "1"))
	sim.data.black_winter.next_at = 1.0e9
	sim.data.mild_until = 0.0
	sim.data.first_raid.due_at = 1.0e9
	sim.data.first_raid.due_minute = 1000000000
	_calendar(BLACK + (_wind_from_afar() if scene == "wolves" else MOMENTS[scene]) - warm)
	var player: Dictionary = sim.data.players[hero]
	player.health = 100.0
	sim.intents[hero].grace_until = 0.0
	Worlds.Pack.add(player.bag, "hand_torch", 1)
	if scene == "wolves":
		for slot in player.bag.size():
			if player.bag[slot] is Dictionary and player.bag[slot].get("item", "") == "hand_torch":
				player.equipped = slot
	var middle := sim.position(sim.data.settlements.values()[0])
	# The guards of the camps would walk into the picture.
	for id: String in sim.data.bandits.keys():
		sim.data.bandits[id].merge({"x": 400.0, "y": 400.0, "base_x": 400.0, "base_y": 400.0}, true)
	var place := _stage(scene, middle)
	player.merge({"x": place.x, "y": place.y}, true)
	DirAccess.make_dir_recursive_absolute(options.out)
	var skipped := ceili(warm / step)
	var called := false
	for index in skipped + frames:
		if scene in ["wolves", "ring"] and not called and index >= skipped - int(float(options.get("lead", "4")) / step):
			called = true
			sim.advance(0.01)
			print("pack: ", sim.black_winter.call_pack(4))
		# The sky closes within a minute of the game. The film shows it in a few seconds.
		if scene == "rise" and index >= skipped:
			sim.calendar_offset += step * 15.0
		sim.advance(step)
		player.warmth = 90.0
		player.satiety = 90.0
		player.health = maxf(70.0, float(player.health))
		if index % 2 == 0 or index >= skipped - 2:
			sim.refresh_spatial()
			view.set_snapshot(sim.snapshot(hero).duplicate(true), hero)
		view._zoom = zoom
		view.camera.size = zoom
		view.snap_focus(sim.position(player))
		# Drawing is slow without a video card, and only the filmed frames matter.
		RenderingServer.render_loop_enabled = index >= skipped - 2
		if index % 24 == 0:
			print("%d s, step %d of %d" % [Time.get_ticks_msec() / 1000, index, skipped + frames])
		await process_frame
		if index >= skipped:
			print("%d s, frame %d" % [Time.get_ticks_msec() / 1000, index - skipped])
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg(str(options.out).path_join("%s-%05d.jpg" % [scene, index - skipped]), 0.94)
	for entity: Dictionary in view._entities.values():
		if entity.spec == "wolf":
			print("wolf at %s, shown %s, eyes %s, hero %s" % [entity.node.position, entity.node.is_visible_in_tree(), entity.has("storm_eyes"), place])
	print("BLACK_WINTER_VIEW_OK %s, black %.2f, wolves %s" % [view.weather.kind, view.weather.black, sim.data.black_winter.pack.map(func(id: String) -> String:
		return "%s %.1f" % [sim.data.animals[id].state, sim.position(sim.data.animals[id]).distance_to(sim.position(player))])])
	quit()

## A moment of the day, or of the night with --dark=1, when the wind blows towards the camera, so that the pack shows its eyes.
func _wind_from_afar() -> float:
	var toward: Vector2 = Vector2(view.CAMERA_OFFSET.x, view.CAMERA_OFFSET.z).normalized()
	var dark := options.has("dark")
	var best := 330.0 if dark else 110.0
	for second in range(90, 820, 5):
		var at := BLACK + second
		var fits := func(moment: float) -> float: return Wind.at(moment, sim.weather_seed()).normalized().dot(toward)
		if (Calendar.daylight(at) < 0.2 if dark else Calendar.daylight(at) > 0.5) and fits.call(at) > fits.call(BLACK + best):
			best = second
	print("wind at %.0f s: %.2f" % [best, Wind.at(BLACK + best, sim.weather_seed()).normalized().dot(toward)])
	return best

func _stage(scene: String, middle: Vector2) -> Vector2:
	if scene in ["day", "night", "before", "rise", "ring"]:
		for building: Dictionary in sim.data.buildings.values():
			if building.type == "campfire":
				return Vector2(sim.entrance_of(building))
	return _open_ground()
