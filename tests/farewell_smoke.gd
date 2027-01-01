extends "res://tests/checks.gd"
## A raid took a guard's life: the camera comes to the grave, the screen names the dead, and the game goes on as before.
## godot --path . --fixed-fps 30 -s tests/farewell_smoke.gd -- [--out=/folder]   (pictures need a window)

const Network = preload("res://scripts/network_system.gd")
const Tempers = preload("res://scripts/tempers.gd")
const Farewell = preload("res://scripts/farewell.gd")
const Names = preload("res://scripts/people_names.gd")
const Sim = preload("res://scripts/simulation.gd")
const Village = preload("res://tests/winter_worlds.gd")
const KEY := "cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd"
# Moments of the scene that are worth a picture.
const PICTURES := [3.0, 8.5]

var client: Node
var sim: RefCounted
var folder := ""
var saved := ""

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			folder = argument.trim_prefix("--out=")
	root.disable_3d = folder.is_empty()
	RenderingServer.render_loop_enabled = folder.is_empty()
	_check(not Names.is_woman("Савва") and Names.is_woman("Лада") and not Names.is_woman("Радим") and Names.is_woman("Айгуль"), "the words fit men and women")
	if await _open():
		_lose_a_guard()
		await _watch()
		await _interrupt()
		await _win()
	client.session.close()
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(saved + suffix))
	_finish()

func _open() -> bool:
	saved = "user://farewell-%d.json" % Time.get_ticks_usec()
	var session := Network.new()
	session.name = "Session"
	root.add_child(session)
	client = load("res://Client.tscn").instantiate()
	client.bind(session, {"lang": "ru", "skip-prologue": "", "local": ""})
	root.add_child(client)
	if not _check(session.host_solo("Мирон", KEY, {}, saved, 1848).is_empty(), "open the world"):
		return false
	client.joining = true
	if not await _until(func() -> bool: return not client.frame.is_empty(), 20.0):
		return _check(false, "the hero is in the world")
	sim = session.simulation
	Village.settle(sim, client.own_id, 0.0, {"log": 6})
	return true

func _start_raid(id: String) -> void:
	sim.data.first_raid = {"state": "active", "id": id, "owner": sim.settlement_owner(client.own_id), "wave": 2, "serial": 2, "size": 1,
		"spawned_count": 0, "spawned_at": sim.clock, "reinforcement_at": INF, "day": 3, "minute": 0, "due_minute": 0, "due_at": sim.calendar_time(),
		"target": sim.altar_id(sim.settlement_owner(client.own_id)), "fronts": []}

func _lose_a_guard() -> void:
	_start_raid("raid-1")
	var guard: String = sim.data.npcs.keys()[0]
	sim.Wounded.fall(sim, sim.data.npcs[guard])
	sim.data.npcs[guard].raid_recover_at = sim.clock
	_check(sim.Wounded.waits(sim, guard, sim.data.npcs[guard]) and not sim.data.npcs.has(guard), "the guard dies of the wounds")
	_check(sim.raid.summary().get("lost", []).size() == 1, "the raid remembers whom it took")

func _watch() -> void:
	var scene: Control = client.farewell
	await _until(func() -> bool: return client.news.observed_raid_state == "active", 5.0)
	var zoom: float = client.view.camera_pose().x
	sim.raid.finish_raid(sim, sim.data.first_raid, true)
	if not _check(await _until(func() -> bool: return scene.active, 8.0), "the farewell begins after the raid"):
		return
	_check(not client.hud.visible and client._modal_open(), "nothing else is on the screen")
	var grave := Sim.position(sim.data.graves[0])
	await _until(func() -> bool: return scene._time > Farewell.SEEN, 6.0)
	_check(client.view._camera_center.distance_to(grave) < 0.6, "the camera looks at the grave: %s and %s" % [client.view._camera_center, grave])
	_check(client.view.fog.is_explored(Vector2i(grave)), "everybody knows the place of the grave")
	_check(sim.data.graves[0].name in scene._names.text, "the screen names the dead: " + scene._names.text)
	for moment: float in PICTURES:
		await _until(func() -> bool: return scene._time >= moment, 6.0)
		await _shoot("farewell-%02d" % int(moment))
	_check(await _until(func() -> bool: return not scene.active, 10.0), "the farewell ends by itself")
	await _until(func() -> bool: return false, 0.5)
	_check(client.hud.visible and not client.view.quiet and not client._modal_open(), "the game goes on")
	_check(client.view._camera_center.distance_to(client.player_position()) < 1.0 and absf(client.view.camera_pose().x - zoom) < 0.01, "the camera is back with the hero")

## A blow is more urgent than any scene.
func _interrupt() -> void:
	client.farewell.remember([{"name": "Лада", "temper": "merry", "x": client.player_position().x + 6.0, "y": client.player_position().y}], "ru")
	_check(await _until(func() -> bool: return client.farewell.active, 8.0), "another farewell begins")
	_check("ушла" in client.farewell._opening.text, "the words are about a woman")
	_check(client.farewell._wish.text.begins_with(Tempers.epitaph("merry", "ru")), "and about her temper")
	await _until(func() -> bool: return client.farewell._time > Farewell.SEEN, 5.0)
	var hero: Dictionary = sim.data.players[client.own_id]
	hero.health = float(hero.health) - 10.0
	hero.combat_hits = int(hero.get("combat_hits", 0)) + 1
	sim.intents[client.own_id].combat_hits = int(sim.intents[client.own_id].get("combat_hits", 0)) + 1
	_check(await _until(func() -> bool: return not client.farewell.active, 1.5), "a blow ends it at once")
	_check(client.hud.visible and not client.view.quiet, "and the hero can fight")

## The results of a victory wait for the end of the farewell, even if a friend has already let the world go on.
func _win() -> void:
	var results: Control = client.game_over_screen
	_start_raid("raid-final")
	sim.data.first_raid.merge({"scenario": "final", "day": 30, "lost": [{"name": "Радим", "x": 40.0, "y": 40.0}]}, true)
	await _until(func() -> bool: return client.news.observed_raid_id == "raid-final", 5.0)
	sim.raid.finish_raid(sim, sim.data.first_raid, true)
	if not _check(await _until(func() -> bool: return client.frame.has("victory"), 12.0), "the great assault is won"):
		return
	await _until(func() -> bool: return false, 1.0)
	_check(client.farewell.active and not results.visible, "the farewell comes before the results")
	_check(await _until(func() -> bool: return not client.farewell.active, 12.0), "the farewell ends while the world stands still")
	_check(await _until(func() -> bool: return results.visible, 1.0) and not client.view.quiet, "and the results follow")
	results.dismiss()
	client.farewell.remember([{"name": "Радим", "x": 40.0, "y": 40.0}], "ru")
	client.farewell._waited = Farewell.PAUSE
	_check(await _until(func() -> bool: return client.farewell.active, 1.0), "the farewell of a friend")
	await _until(func() -> bool: return false, 1.0)
	sim.command(1, "play_on", [])
	await _until(func() -> bool: return not client.frame.has("victory"), 2.0)
	_check(client.farewell.active and not results.visible, "a friend plays on, and the farewell is not disturbed")
	_check(await _until(func() -> bool: return results.visible, 16.0) and client.news.others_play_on, "the results are still shown")

func _shoot(title: String) -> void:
	if folder.is_empty():
		return
	# Between the pictures nothing is drawn: a computer without a graphics card would need an hour. Needs --fixed-fps.
	RenderingServer.render_loop_enabled = true
	for _frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false
	root.get_texture().get_image().save_png(folder.path_join(title + ".png"))

func _until(happened: Callable, seconds: float) -> bool:
	for _frame in int(seconds * Engine.physics_ticks_per_second):
		if happened.call():
			return true
		await physics_frame
	return false
