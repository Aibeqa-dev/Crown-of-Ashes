extends "res://tests/raider_load.gd"
## Measures all people of the game at once, the old models against the new ones, in a village.
## godot --path . --disable-vsync --resolution 1920x1080 -s tests/people_load.gd -- --out=folder [--counts=0,28,56] [--seconds=4]

const ROLES := ["worker", "lumberjack", "builder", "miner", "hunter", "farmer", "smith", "cook", "medic", "merchant", "fisher", "captive", "guard", "swordsman", "archer", "commander", "hero_m0", "hero_f1", "rival", "shieldman", "sentry", "enforcer", "arsonist", "bowman", "boss_gundar", "boss_morana", "boss_ragna", "boss_ulf"]
const PLAYER := preload("res://art/motion_models/player.glb")
var crowd: Array[Node3D] = []

func _run() -> void:
	var counts := PackedStringArray(["0", "28", "56"])
	var zooms := PackedStringArray(["13", "6"])
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		match parts[0]:
			"out": out = parts[1]
			"counts": counts = parts[1].split(",")
			"zooms": zooms = parts[1].split(",")
			"seconds": seconds = float(parts[1])
	wave = 3
	DirAccess.make_dir_recursive_absolute(out)
	_begin()
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	_say("%s, %s, vsync %d" % [RenderingServer.get_video_adapter_name(), root.size, DisplayServer.window_get_vsync_mode()])
	for pass_ in 2:
		for kind: String in ["old", "new"]:
			Avatar._bodies.clear()
			for role: String in ROLES:
				Avatar._load_body(role, ("res://art/ash/people_old/%s.glb" if kind == "old" else Avatar.ART) % role)
			if view != null:
				crowd.clear()
				view.queue_free()
				await process_frame
				await process_frame
			view = load("res://World3D.tscn").instantiate()
			root.add_child(view)
			view.setup(sim.world)
			view.set_display_preferences("high", false, "E")
			for zoom: String in zooms:
				for count: String in counts:
					await _people(int(count), float(zoom))
					await _measure(pass_, kind, 0, float(zoom))
	_say("PEOPLE_LOAD_OK")
	OS.kill(OS.get_process_id())

func _people(count: int, zoom: float) -> void:
	for man in crowd:
		man.queue_free()
	crowd.clear()
	_say("-- %d people" % count)
	var middle := _middle()
	for index in count:
		var man := PLAYER.instantiate() as Node3D
		view.add_child(man)
		var role: String = ROLES[index % ROLES.size()]
		Avatar.apply(man, {"skin": index % 4, "hair_color": index % 5, "build": 50}, "", role, true)
		Avatar.set_held_item(man, str(Avatar.ROLE_TOOLS.get(role, "")))
		man.scale = Avatar.visual_scale({})
		var at := middle + Vector2((index % 8) - 3.5, floorf(index / 8.0) - 3.0) * 1.1 * minf(1.0, zoom / 9.0)
		man.position = view.ground_at(at)
		man.rotation.y = index * 0.9
		var player := man.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		player.play(["Run", "Attack", "Idle"][index % 3])
		player.get_animation(player.current_animation).loop_mode = Animation.LOOP_LINEAR
		player.seek(index * 0.13)
		crowd.append(man)
	await process_frame
