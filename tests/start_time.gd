extends SceneTree
## Measures how long a world takes from the click in the menu to its first picture, and how smooth the menu is meanwhile.
## It creates worlds, so it only runs when the folder of the user has "crowns-start-bench" in its path
## (APPDATA on Windows, XDG_DATA_HOME on Linux): the real worlds of a player stay untouched.
## godot --path . --resolution 1280x800 -s tests/start_time.gd -- [--menu=ready|seconds] [--times=3] [--out=/folder]

const Network = preload("res://scripts/network_system.gd")
const Profiles = preload("res://scripts/character_profiles.gd")
const SAFE := "crowns-start-bench"
const PATIENCE := 60.0
## A frame longer than this is a hitch that can be seen.
const HITCH_MS := 25.0
const SHOTS := [1, 4]
const TITLE := "Замер"

var options := {"menu": "ready", "times": "3", "out": ""}
var session: Node
var client: Node

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not OS.get_user_data_dir().contains(SAFE):
		printerr("The folder of the user must have %s in its path: %s" % [SAFE, OS.get_user_data_dir()])
		quit(1)
		return
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	print("%s, %s" % [RenderingServer.get_video_adapter_name(), root.size])
	session = Network.new()
	session.name = "Session"
	root.add_child(session)
	client = load("res://Client.tscn").instantiate()
	client.bind(session, {"skip-prologue": true})
	root.add_child(client)
	await _stay_in_menu()
	for turn in int(options.times):
		client.profiles.remember_draft("solo", Profiles.profile({"name": TITLE}))
		var saved := ""
		if turn > 0:
			saved = client.profiles.list_worlds("solo")[0].id
		await _open(saved)
		client.show_menu()
		session.close()
		for _index in 20:
			await process_frame
	print("START_TIME_OK")
	quit()

## Waits until the preparation is over, or for the given number of seconds.
func _stay_in_menu() -> void:
	var limit := PATIENCE if options.menu == "ready" else float(options.menu)
	var from := Time.get_ticks_usec()
	var last := from
	var hitches := PackedStringArray()
	var ready := -1.0
	while _seconds(from) < limit:
		await process_frame
		var now := Time.get_ticks_usec()
		if now - last > HITCH_MS * 1000.0:
			hitches.append("%d ms at %.1f s" % [(now - last) / 1000, _seconds(from)])
		last = now
		if ready < 0.0 and client.warmup != null and client.warmup.done:
			ready = _seconds(from)
			if options.menu == "ready":
				break
	print("menu %.1f s, prepared after %.1f s, hitches: %s" % [_seconds(from), ready, ", ".join(hitches)])

func _open(saved: String) -> void:
	var from := Time.get_ticks_usec()
	client._world_requested("solo", saved, TITLE)
	var last := from
	var index := 0
	var frames := PackedStringArray()
	while client.frame.is_empty() or client.prologue_view.visible:
		await process_frame
		var now := Time.get_ticks_usec()
		if now - last > HITCH_MS * 1000.0:
			frames.append("%d:%d" % [index, (now - last) / 1000])
		last = now
		if index in SHOTS and not options.out.is_empty():
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(options.out.path_join("open%d.png" % index))
		index += 1
	var total := _seconds(from)
	# The first pictures of the world may still be slow.
	var worst := 0
	for _index in 60:
		await process_frame
		worst = maxi(worst, Time.get_ticks_usec() - last)
		last = Time.get_ticks_usec()
	print("%s %.2f s, then the longest frame %d ms, long frames under the screen (number:ms): %s"
		% ["new world" if saved.is_empty() else "saved world", total, worst / 1000, " ".join(frames)])

func _seconds(from: int) -> float:
	return (Time.get_ticks_usec() - from) / 1000000.0
