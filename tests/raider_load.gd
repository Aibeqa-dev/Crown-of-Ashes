extends "res://tests/raid_warriors_views.gd"
## Measures what a raid costs: the old raiders against the new ones, in a village, all walking and striking.
## godot --path . --disable-vsync --resolution 1920x1080 -s tests/raider_load.gd -- --out=folder [--counts=0,20,40] [--seconds=4]

const Avatar = preload("res://scripts/world_avatar_3d.gd")
const OLD := "res://art/ash/people/rival_old.glb"
var seconds := 4.0
var lines := PackedStringArray()

func _run() -> void:
	var counts := PackedStringArray(["0", "20", "40"])
	var zooms := PackedStringArray(["13", "6"])
	var quality := "high"
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		match parts[0]:
			"out": out = parts[1]
			"counts": counts = parts[1].split(",")
			"zooms": zooms = parts[1].split(",")
			"seconds": seconds = float(parts[1])
			"quality": quality = parts[1]
	wave = 3
	DirAccess.make_dir_recursive_absolute(out)
	_begin()
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	_say("%s, %s, %s, vsync %d" % [RenderingServer.get_video_adapter_name(), root.size, quality, DisplayServer.window_get_vsync_mode()])
	for pass_ in 2:
		for kind: String in ["old", "new"]:
			Avatar._bodies.erase("rival")
			Avatar._load_body("rival", OLD if kind == "old" else Avatar.ART % "rival")
			if view != null:
				view.queue_free()
				await process_frame
				await process_frame
			view = load("res://World3D.tscn").instantiate()
			root.add_child(view)
			view.setup(sim.world)
			view.set_display_preferences(quality, false, "E")
			for zoom: String in zooms:
				for count: String in counts:
					await _measure(pass_, kind, int(count), float(zoom))
	_say("RAIDER_LOAD_OK")
	OS.kill(OS.get_process_id())

func _say(text: String) -> void:
	print(text)
	lines.append(text)
	var file := FileAccess.open(out.path_join("result.txt"), FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()

func _measure(pass_: int, kind: String, count: int, zoom: float) -> void:
	var sample: Dictionary = {}
	for bandit: Dictionary in sim.data.bandits.values():
		if bandit.get("raid_id", "") != "" and view._entity_spec("bandits", "", bandit) == "rival":
			sample = bandit
			break
	var base := _picture()
	var middle := _middle()
	base.bandits.clear()
	view._zoom = zoom
	view.camera.size = zoom
	view.snap_focus(middle)
	var gpu := 0.0
	var cpu := 0.0
	var steps := PackedFloat32Array()
	var total := 0.0
	var fresh := 0.0
	var last := Time.get_ticks_usec()
	var viewport := root.get_viewport_rid()
	var taken := false
	while total < 2.5 + seconds or steps.size() < 3:
		if fresh <= 0.0:
			fresh = 0.1
			var frame := base.duplicate(true)
			frame.game_time = base.game_time + total
			for index in count:
				var man := sample.duplicate(true)
				# Rows in front of the village fire, each on a small circle of his own.
				var angle := total * 1.2 + index * 0.7
				var spread := minf(1.0, zoom / 9.0)
				var home := middle + Vector2((index % 8) - 3.5, floorf(index / 8.0) - 2.0) * 1.1 * spread
				_put(man, home + Vector2.from_angle(angle) * 0.4, Vector2.from_angle(angle + PI * 0.5))
				man.swing = fmod(total + index * 0.37, 1.8) < 0.4
				man.swing_until = frame.game_time + (0.2 if man.swing else -1.0)
				frame.bandits["load-%d" % index] = man
			view.set_snapshot(frame, "")
		await process_frame
		var now := Time.get_ticks_usec()
		var step := (now - last) / 1000000.0
		last = now
		total += step
		fresh -= step
		if total > 2.5:
			steps.append(step * 1000.0)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(viewport)
	if pass_ == 0:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(out.path_join("%s_%d_%d.jpg" % [kind, count, int(zoom)]), 0.9)
	var mean := 0.0
	for step in steps:
		mean += step / steps.size()
	steps.sort()
	_say("pass %d %s x%d zoom %d: gpu %.2f ms, render cpu %.2f ms, frame %.2f ms (%.0f FPS), slowest 1%% %.2f ms, %d frames, %.2fM triangles, video memory %d MB, textures %d MB" % [pass_, kind, count, int(zoom),
		gpu / steps.size(), cpu / steps.size(), mean, 1000.0 / mean, steps[int(steps.size() * 0.99)], steps.size(),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576])
