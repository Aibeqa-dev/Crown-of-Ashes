extends "res://tests/checks.gd"
## The preparation in the menu comes to its end and can be given up in the middle.
## The loading screen shows up, hears the keys instead of the game and goes away when the world is there.

const Network = preload("res://scripts/network_system.gd")
const Profiles = preload("res://scripts/character_profiles.gd")
const Warmup = preload("res://scripts/world_warmup.gd")
const Settings = preload("res://scripts/settings_system.gd")
const LIMIT_MSEC := 90000

func _run() -> void:
	await _preparation()
	await _opening()
	_finish()

func _preparation() -> void:
	var settings := Settings.new()
	root.add_child(settings)
	settings.load_settings()
	# Given up while files are being read.
	var early := Warmup.new()
	root.add_child(early)
	early.setup(settings.values, 1.0)
	early.hurry = true
	for _index in 3:
		await process_frame
	_check(not early.done, "three frames are not enough for the whole preparation")
	early.queue_free()
	await process_frame
	var warmup := Warmup.new()
	root.add_child(warmup)
	warmup.setup(settings.values, 1.0)
	_check(warmup.progress() < 0.01, "the preparation begins at nothing")
	warmup.hurry = true
	var until := Time.get_ticks_msec() + LIMIT_MSEC
	var share := 0.0
	while not warmup.done and Time.get_ticks_msec() < until:
		await process_frame
		_check(warmup.progress() >= share, "the bar never goes back")
		share = warmup.progress()
	_check(warmup.done and warmup.progress() == 1.0, "the preparation comes to its end")
	warmup.queue_free()
	settings.queue_free()
	await process_frame

func _opening() -> void:
	var session := Network.new()
	session.name = "Session"
	root.add_child(session)
	var client: Node = load("res://Client.tscn").instantiate()
	client.bind(session, {"skip-prologue": true})
	root.add_child(client)
	await process_frame
	_check(not client.loading.visible, "the menu is not covered")
	client.loading.present("...")
	_check(client.loading.visible, "the loading screen is seen")
	client.stop_opening()
	await create_timer(0.6).timeout
	_check(not client.loading.visible, "a world that did not open gives the menu back")
	client.loading.present("...")
	client.loading.dismiss()
	client.loading.present("...")
	await create_timer(0.6).timeout
	_check(client.loading.visible, "a new opening stops the fading")
	client.profiles.remember_draft("solo", Profiles.profile({"name": "Путник"}))
	client._world_requested("solo", "", "Проверка")
	var until := Time.get_ticks_msec() + LIMIT_MSEC
	while client.frame.is_empty() and Time.get_ticks_msec() < until:
		await process_frame
	_check(not client.frame.is_empty() and not client.joining, "the world is open")
	await create_timer(0.6).timeout
	_check(not client.loading.visible, "the loading screen is gone when the world is seen")
	client.show_menu()
	session.close()
	await process_frame
	client.queue_free()
	await process_frame
