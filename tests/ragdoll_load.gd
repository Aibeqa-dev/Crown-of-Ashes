extends SceneTree
## Many raiders die in one moment: how long the frames take before and after. Needs a graphics card.
## godot --path <source> --disable-vsync --resolution 1920x1080 -s <this file> -- --out=/folder

const World = preload("res://scripts/world_system.gd")
const Scene = preload("res://World3D.tscn")
const Overhaul = preload("res://GraphicsOverhaul/graphics_overhaul.gd")
const RAIDERS := ["", "shieldman", "archer", ""]
var middle := Vector2(6.0, -1.6)
var view: Node3D
var frame := {}
var out := "user://"
var lines := PackedStringArray()
var last := 0
var sync_in := 0.0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_say("%s, %s, %dx%d" % [RenderingServer.get_video_adapter_name(), OS.get_processor_name(), root.size.x, root.size.y])
	# The first case only warms the caches up.
	for quality: String in ["high", "high", "low"]:
		for count: int in [10, 30, 75]:
			await _case(quality, count)
	_say("RAGDOLL_LOAD_OK")
	var file := FileAccess.open(out.path_join("result.txt"), FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	quit(0)

func _case(quality: String, count: int) -> void:
	if view != null:
		view.queue_free()
		await process_frame
	view = Scene.instantiate()
	root.add_child(view)
	view.setup(World.new(1848))
	Overhaul.apply(view)
	if view.has_method("prepare_battle"):
		view.prepare_battle()
	view.set_process(false)
	view.motion.set_process(false)
	view.set_display_preferences(quality, false, "E")
	view.snap_focus(middle)
	view.zoom_by(view._zoom / 9.0)
	frame = {"game_time": 0.0, "calendar_time": 60.0, "players": {}, "npcs": {}, "bandits": {}, "animals": {}, "drops": {}}
	frame.players.hero = {"x": middle.x, "y": middle.y + 1.0, "health": 100.0, "held_item": "iron_sword", "appearance": {}}
	for index in count:
		frame.bandits["b%d" % index] = {"x": middle.x + (index % 10 - 4.5) * 0.9, "y": middle.y - 0.9 * floorf(index / 10.0), "health": 60.0,
			"variant": RAIDERS[index % 4], "held_item": "stone_knife", "facing_y": 1.0}
	last = Time.get_ticks_usec()
	await _play(4.0)
	var before: Array[float] = await _play(3.0)
	frame.slain = frame.bandits.keys()
	frame.bandits.clear()
	sync_in = 0.0
	var falling: Array[float] = await _play(0.6)
	await _shoot("%s-%d-falling" % [quality, count])
	falling.append_array(await _play(1.0))
	frame.erase("slain")
	var lying: Array[float] = await _play(3.0)
	await _shoot("%s-%d-lying" % [quality, count])
	_say("%s, %d dead at once: standing %s | falling %s | lying %s" % [quality, count, _text(before), _text(falling), _text(lying)])

func _play(seconds: float) -> Array[float]:
	var result: Array[float] = []
	var spent := 0.0
	last = Time.get_ticks_usec()
	while spent < seconds:
		var now := Time.get_ticks_usec()
		var delta := (now - last) / 1000000.0
		last = now
		if delta > 0.0:
			spent += delta
			result.append(delta * 1000.0)
		var step := minf(delta, 0.1)
		frame.game_time += step
		sync_in -= step
		if sync_in <= 0.0:
			sync_in = 0.1
			view.set_snapshot(frame.duplicate(true), "hero")
		view._process(step)
		view.motion._process(step)
		await process_frame
	return result

func _text(times: Array[float]) -> String:
	var sorted := times.duplicate()
	sorted.sort()
	var sum := 0.0
	for value: float in sorted:
		sum += value
	return "%d FPS, 99%% %.1f ms, worst %.1f ms" % [roundi(sorted.size() * 1000.0 / maxf(sum, 0.001)), sorted[int(sorted.size() * 0.99)], sorted[-1]]

func _shoot(id: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out.path_join(id + ".jpg"), 0.85)

func _say(text: String) -> void:
	print(text)
	lines.append(text)
