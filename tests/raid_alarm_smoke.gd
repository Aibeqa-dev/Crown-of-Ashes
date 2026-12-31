extends "res://tests/prologue_guest_smoke.gd"
## Host and guest over ENet: the warning, its countdown and the alarm come before a raid, and every fight goes on without music.
## Without a window there is no sound, so the music is checked only with one:
## xvfb-run -a godot --path . --audio-driver Dummy --rendering-driver opengl3 -s tests/raid_alarm_smoke.gd -- [--port=24751] [--out=/some/folder]

const Worlds = preload("res://tests/boss_worlds.gd")
const Mixer = preload("res://scripts/game_audio.gd")
const Client = preload("res://scripts/client.gd")
const Track = Mixer.Track

var out := ""

func _run() -> void:
	port = 24751
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--port="):
			port = int(argument.trim_prefix("--port="))
		elif argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	var path := "user://raid-alarm-%d.json" % Time.get_ticks_usec()
	var host := _game("Host", {"lang": "ru", "skip-prologue": true})
	_check(host.session.host_named("Мир", "127.0.0.1", port, "Хозяин", HOST_KEY, {}, path).is_empty()
		and host.session.confirm_host_start(), "the host opens a world")
	await _until(func() -> bool: return not host.client.frame.is_empty(), "and plays")
	var guest := _game("Guest", {"lang": "en", "skip-prologue": true})
	_check(guest.session.connect_to("127.0.0.1", port, "Гость", GUEST_KEY) == OK, "a guest joins")
	await _until(func() -> bool: return guest.session.lobby_state.get("started", false), "the room is open")
	guest.session.enter_running_world()
	await _until(func() -> bool: return not guest.client.frame.is_empty(), "the guest is in the world")
	var games: Array[Dictionary] = [host, guest]
	for game in games:
		game.window.disable_3d = true
	# Without a video card the frames nobody looks at take most of the time. Snapshots switch the drawing on.
	RenderingServer.render_loop_enabled = false
	var both := func(test: Callable) -> bool: return games.all(test)
	var warned := func(game: Dictionary) -> bool: return game.client.hud.raid_alarm.visible
	var calm := func(game: Dictionary) -> bool: return not game.client.hud.raid_alarm.visible

	var sim: RefCounted = host.session.simulation
	var raid: Dictionary = sim.data.first_raid
	_before_raid(sim, 60.0)
	await _pause(0.5)
	_check(both.call(calm) and _plays(games, Track.WORLD), "no warning without a village")
	Worlds.settle(sim, host.client.own_id, 4, "oakwood")
	# The raiders have nobody to fight on the way, so the approach is not cut short.
	for id: String in sim.data.npcs.keys():
		sim.data.npcs.erase(id)
	raid = sim.data.first_raid
	_before_raid(sim, Client.WorldNews.RAID_WARNING + 30.0)
	await _pause(0.5)
	_check(both.call(calm) and _plays(games, Track.WORLD), "the village lives in peace")
	_before_raid(sim, 84.0)
	await _until(func() -> bool: return both.call(warned), "both are warned")
	await _until(func() -> bool: return _plays(games, Track.ALARM), "and hear the alarm")
	_check(host.client.hud.raid_alarm_time.text.begins_with("До нападения 1:2") and guest.client.hud.raid_alarm_time.text.begins_with("They attack in 1:2"),
		"the time left is on the screen: %s, %s" % [host.client.hud.raid_alarm_time.text, guest.client.hud.raid_alarm_time.text])
	host.client.clan_view.hide()
	await _picture(host, "warning")
	if not out.is_empty():
		for panel in ["inventory", "map", "build"]:
			host.client.toggle_panel(panel)
			await _picture(host, "warning-" + panel)
			host.client.toggle_panel(panel)

	guest.client.audio.observe_danger(true, false, true, float(guest.client.frame.game_time))
	_check(_plays([guest], Track.SILENCE), "a bite on the way silences the music of the one who fights")
	guest.client.audio._fight_until = -INF

	_before_raid(sim, -0.1)
	await _until(func() -> bool: return games.all(func(game: Dictionary) -> bool: return game.client.frame.raid.state == "active"), "the raiders come out of the forest")
	await _pause(0.3)
	_check(not raid.get("engaged", false) and both.call(calm) and _plays(games, Track.ALARM), "the alarm goes on while they walk")
	await _picture(host, "approach")
	await _until(func() -> bool:
		for id: String in sim.sessions.values():
			sim.data.players[id].health = 100.0
		return games.all(func(game: Dictionary) -> bool: return game.client.frame.raid.get("engaged", false)), "the first blow falls", 60.0)
	await _until(func() -> bool: return _plays(games, Track.SILENCE), "and the music stops")
	await _pause(1.5)
	for game in games:
		_check(game.client.audio._music.all(func(player: AudioStreamPlayer) -> bool: return not player.playing), "nothing plays in the fight")
	for id: String in sim.data.bandits.keys():
		if sim.data.bandits[id].get("raid_id", "") == raid.id:
			sim.raid.hit(id, 100000.0, sim.position(sim.data.bandits[id]), true)
	for game in games:
		game.client.audio._fight_until = -INF
	await _until(func() -> bool: return games.all(func(game: Dictionary) -> bool: return game.client.frame.raid.state == "completed"), "the raid is repelled")
	for game in games:
		game.client.audio._fight_until = -INF
	await _until(func() -> bool: return _plays(games, Track.WORLD), "and the calm music returns")
	_check(both.call(calm), "without a warning")
	for suffix: String in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("RAID_ALARM_OK" if _passed else "RAID_ALARM_FAILED", "" if not host.client.audio._music.is_empty() else " without sound")
	quit(int(not _passed))

func _before_raid(sim: RefCounted, seconds: float) -> void:
	sim.calendar_offset += float(sim.data.first_raid.due_at) - seconds - sim.calendar_time()

func _plays(games: Array[Dictionary], track: int) -> bool:
	return games.all(func(game: Dictionary) -> bool:
		var audio: Node = game.client.audio
		return audio._music.is_empty() or (audio._track == track and (track == Track.SILENCE or audio._music[track].playing)))

func _pause(seconds: float) -> void:
	await create_timer(seconds).timeout

func _picture(game: Dictionary, title: String) -> void:
	if out.is_empty():
		return
	RenderingServer.render_loop_enabled = true
	game.window.disable_3d = false
	game.window.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for _index in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	game.window.get_texture().get_image().save_png(out.path_join(title + ".png"))
	game.window.disable_3d = true
	RenderingServer.render_loop_enabled = false

func _until(done: Callable, message: String, patience := 20.0) -> bool:
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < patience * 1000.0:
		if done.call():
			return _check(true, message)
		await process_frame
	return _check(false, message)
