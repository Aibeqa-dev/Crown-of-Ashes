extends SceneTree
## Measures how large raids load a computer: the picture, the battle on the host and the snapshots for four guests.
## Needs a graphics card. Takes about two minutes and ends by itself.
## godot --path . --disable-vsync --resolution 1920x1080 -s tests/army_load.gd -- --out=/some/folder [--quality=high] [--seconds=8]

const Sim = preload("res://scripts/simulation.gd")
const Rules = preload("res://scripts/raid_rules.gd")
const Stream = preload("res://scripts/snapshot_stream.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Overhaul = preload("res://GraphicsOverhaul/graphics_overhaul.gd")
const Motion = preload("res://scripts/world_motion_3d.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const HEROES := 5
## Name, raid and day. The first group has 20 raiders, the second 40 and an army 75.
const RAIDS := [["quiet", 1, 1, 0], ["raid 1", 1, 4, 20], ["raid 5", 5, 12, 40], ["army", 10, 22, 75]]
const ZOOMS := {"far": 14.0, "near": 7.0}
const APPROACH := 14.0
const TICK := 1.0 / 60.0
const TURN := 0.16

var sim: Sim
var view: Node3D
var hero := ""
var senders := {}
var waiting: Array = []
# The host sees the world one tick after it was collected, as in the game.
var shown := {}
var snapshot_in := 0.0
var tick_in := 0.0
# What the current frame spends its time on, in milliseconds, and the same for the slowest frames.
var parts := {}
var slowest_frames: Array[Dictionary] = []
var lines := PackedStringArray()
var draw_cpu_sum := 0.0
var draw_gpu_samples := PackedFloat32Array()
var peak_active := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var options := {"out": "user://army-load", "quality": "high", "seconds": "8", "zoom": "far,near"}
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--") and "=" in argument:
			options[argument.get_slice("=", 0).trim_prefix("--")] = argument.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(options.out)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	_say("%s, %s, %dx%d, quality %s" % [RenderingServer.get_video_adapter_name(), OS.get_processor_name(),
		root.size.x, root.size.y, options.quality])
	for raid: Array in RAIDS:
		_begin(raid)
		if view != null:
			view.queue_free()
			await process_frame
		view = load("res://World3D.tscn").instantiate()
		root.add_child(view)
		view.setup(sim.world)
		Overhaul.apply(view)
		if view.has_method("prepare_battle"):
			view.prepare_battle()
		# The test moves the view itself to see how long that takes.
		view.set_process(false)
		view.set_display_preferences(options.quality, false, "E")
		view.snap_focus(Sim.position(sim.data.players[hero]))
		for place: String in str(options.zoom).split(",", false):
			if not ZOOMS.has(place):
				continue
			view.zoom_by(view._zoom / float(ZOOMS[place]))
			await _play(3.0)
			var frames: Array[float] = await _play(float(options.seconds))
			_report(raid, place, frames)
			if DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_jpg(str(options.out).path_join("%s-%s.jpg" % [raid[0].replace(" ", "-"), place]), 0.85)
	_say("ARMY_LOAD_OK")
	var file := FileAccess.open(str(options.out).path_join("result.txt"), FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	shown.clear()
	waiting.clear()
	senders.clear()
	if is_instance_valid(view):
		view.queue_free()
		view = null
	sim = null
	await process_frame
	quit(0)

func _begin(raid: Array) -> void:
	# Every raid gets a new world, not the one that the raid before has saved.
	for file in ["army-load.json", "army-load.json.bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + file))
	sim = Sim.new()
	sim.open(Worlds.SEED, "user://army-load.json")
	sim.data.world_id = "impartial-raid-benchmark"
	sim.data.first_raid.id = "mechanics-benchmark-%d" % int(raid[1])
	hero = sim.login(1, "a".repeat(48), "Мирон")
	Worlds.settle(sim, hero, int(raid[1]), "oakwood")
	senders = {}
	waiting = []
	shown = {}
	for index in range(2, HEROES + 1):
		senders[sim.login(index, str(index).repeat(48), "Друг %d" % index)] = Stream.Sender.new()
	sim.data.first_raid.day = raid[2]
	if int(raid[3]) == 0:
		sim.data.first_raid.due_minute = 1 << 40
		sim.data.first_raid.due_at = 1.0e12
	else:
		sim.calendar_offset += float(sim.data.first_raid.due_at) - sim.calendar_time() + 0.1
	for _index in roundi(APPROACH / TICK):
		_tick()
	var expected := Rules.group_size(int(raid[1]), int(raid[2]), HEROES)
	if int(raid[3]) > 0 and (sim.data.first_raid.state != "active" or int(sim.data.first_raid.size) != expected):
		_say("ARMY_LOAD_FAILED %d raiders instead of %d" % [sim.data.first_raid.size, expected])

## Nobody falls and no house breaks, so that the battle goes on for as long as it is measured.
func _tick() -> void:
	for id: String in sim.sessions.values():
		sim.data.players[id].health = 100.0
	for building: Dictionary in sim.data.buildings.values():
		building.hp = maxf(float(building.hp), 1000.0)
	for id: String in sim.raid.living_ids(sim, sim.data.first_raid.id):
		sim.data.bandits[id].health = sim.data.bandits[id].max_health
	sim.advance(TICK)

func _play(seconds: float) -> Array[float]:
	var frames: Array[float] = []
	var last := Time.get_ticks_usec()
	var spent := 0.0
	var compiled := _pipelines()
	slowest_frames = []
	draw_cpu_sum = 0.0
	draw_gpu_samples.clear()
	peak_active = 0
	parts = {}
	while spent < seconds:
		await process_frame
		var now := Time.get_ticks_usec()
		var delta := (now - last) / 1000000.0
		last = now
		spent += delta
		frames.append(delta * 1000.0)
		var viewport := root.get_viewport_rid()
		parts.whole = delta * 1000.0
		parts.at = spent
		parts.draw_cpu = RenderingServer.viewport_get_measured_render_time_cpu(viewport) + RenderingServer.get_frame_setup_time_cpu()
		parts.draw_gpu = RenderingServer.viewport_get_measured_render_time_gpu(viewport)
		draw_cpu_sum += float(parts.draw_cpu)
		draw_gpu_samples.append(float(parts.draw_gpu))
		peak_active = maxi(peak_active, sim.raid.living_ids(sim, sim.data.first_raid.id).size())
		parts.pipelines = _pipelines() - compiled
		compiled += parts.pipelines
		_keep_slow(parts)
		parts = {}
		_host(minf(delta, 0.1))
		var from := Time.get_ticks_usec()
		view._process(delta)
		_spend("view", from)
	return frames

func _spend(what: String, from: int) -> void:
	parts[what] = float(parts.get(what, 0.0)) + (Time.get_ticks_usec() - from) / 1000.0

func _keep_slow(frame: Dictionary) -> void:
	slowest_frames.append(frame)
	if slowest_frames.size() > 200:
		_cut_slow()

func _cut_slow() -> void:
	slowest_frames.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.whole > b.whole)
	slowest_frames.resize(mini(slowest_frames.size(), 10))

## Shaders that the graphics driver had to build so far. A picture waits for each of them.
func _pipelines() -> int:
	var total := 0
	for monitor in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH,
			Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		total += int(Performance.get_monitor(monitor))
	return total

## The same work that a host does between two pictures.
func _host(delta: float) -> void:
	tick_in += delta
	while tick_in >= TICK:
		tick_in -= TICK
		var from := Time.get_ticks_usec()
		_tick()
		_spend("battle", from)
		parts.steps = int(parts.get("steps", 0)) + 1
		from = Time.get_ticks_usec()
		snapshot_in += TICK
		if snapshot_in >= TURN:
			snapshot_in = 0.0
			sim.refresh_spatial()
			var frame: Dictionary = sim.snapshot(hero)
			frame.calendar_time = Calendar.DAY_SECONDS * 2.0 + 12.0
			shown = frame.duplicate(true)
			waiting = senders.keys()
			_spend("collect", from)
		elif not shown.is_empty():
			view.set_snapshot(shown, "")
			shown = {}
			_spend("show", from)
		elif not waiting.is_empty():
			sim.refresh_moving()
			var guest: String = waiting.pop_front()
			var update: Dictionary = senders[guest].pack(sim.snapshot(guest))
			senders[guest].confirm(update.serial)
			_spend("guest", from)

func _report(raid: Array, place: String, frames: Array[float]) -> void:
	var total := 0.0
	for each in frames:
		total += each
	frames.sort()
	var slow := frames.slice(floori(frames.size() * 0.99))
	var slowest := 0.0
	for each in slow:
		slowest += each
	# Whoever has just come into view is sorted at the next turn, up to half a second later.
	view.motion._crowd_in = 0.0
	view.motion.share_detail(view._camera_center, 0.0, view._entities)
	var visible := 0
	var detailed := 0
	for entity: Dictionary in view._entities.values():
		if entity.group == "bandits" and entity.has("body_motion"):
			visible += 1
			detailed += int(entity.body_motion.active)
	_say("%s %s: %d raiders, %d in the world view, %d detailed | %.0f FPS on average, %.0f FPS in the slowest 1%%, longest frame %.0f ms" % [raid[0], place,
		sim.raid.summary().remaining, visible, detailed, frames.size() * 1000.0 / total, slow.size() * 1000.0 / slowest, frames[-1]])
	var viewport := root.get_viewport_rid()
	draw_gpu_samples.sort()
	var gpu := draw_gpu_samples[draw_gpu_samples.size() >> 1]
	var drawn := RenderingServer.viewport_get_render_info(viewport, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	_say("    render CPU mean %.2f ms, GPU median %.2f ms, %d visible draws, peak active %d, VRAM %.1f MiB" % [
		draw_cpu_sum / frames.size(), gpu, drawn, peak_active, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	_cut_slow()
	for frame in slowest_frames:
		var words := PackedStringArray()
		for key: String in frame:
			words.append("%s %s" % [key, frame[key] if frame[key] is int else "%.1f" % frame[key]])
		_say("    slow frame: " + ", ".join(words))
	if detailed > Motion.DETAILED_RAIDERS:
		_say("ARMY_LOAD_FAILED too many detailed raiders")

func _say(line: String) -> void:
	lines.append(line)
	print(line)
