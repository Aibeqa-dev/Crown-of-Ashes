extends "res://tests/checks.gd"
## The main menu: the last played world comes first, its card tells the day and the wave of the save, and every page fits the screen.

const Menu = preload("res://scripts/launch_menu.gd")
const Summary = preload("res://scripts/world_summary.gd")
const Profiles = preload("res://scripts/character_profiles.gd")
const Sim = preload("res://scripts/simulation.gd")
const DAY := Sim.Calendar.DAY_SECONDS

func _run() -> void:
	root.size = Vector2i(1440, 900)
	_check_dates()
	var profiles := Profiles.new()
	var older := _world(profiles, "Старый мир", 0.0)
	var newer := _world(profiles, "Застава", DAY * 6.0 + 60.0)
	# File times count whole seconds.
	OS.execute("touch", ["-d", "2020-05-04 12:00", ProjectSettings.globalize_path(Profiles.world_path(older))])
	var rows := profiles.list_worlds("continue")
	_check(rows.size() == 2 and rows[0].id == newer.id, "the last played world comes first")

	var menu: Control = Menu.new()
	menu.setup("ru")
	root.add_child(menu)
	_check(not menu.continue_button.visible and not menu.worlds_button.visible, "nothing to continue without worlds")
	menu.set_worlds(rows)
	menu.show_worlds(rows)
	for _index in 600:
		if menu.world_list.cards[1]._facts.text.contains("день"):
			break
		await process_frame
	_check(menu.continue_button._facts.text == "Ярослав  ·  день 7  ·  волна 3", "the title tells about the last world: " + menu.continue_button._facts.text)
	_check(menu.world_list.cards[0]._facts.text.ends_with("волна 3  ·  один"), "the card tells who plays: " + menu.world_list.cards[0]._facts.text)
	_check(menu.world_list.cards[1]._facts.text.contains("день 1"), "every world has its own day: " + menu.world_list.cards[1]._facts.text)
	_check(menu.world_list.cards[1]._time.text == "4 мая 2020", "an old world shows its date: " + menu.world_list.cards[1]._time.text)

	var asked: Array = []
	menu.continue_requested.connect(func(id: String) -> void: asked.append(id))
	menu.world_requested.connect(func(_mode: String, id: String, _title: String) -> void: asked.append(id))
	menu.world_delete_requested.connect(func(id: String) -> void: asked.append("delete " + id))
	menu.continue_button.pressed.emit()
	menu.world_list.cards[1].pressed.emit()
	menu.resume_button.pressed.emit()
	menu.delete_world_button.pressed.emit()
	menu.delete_dialog.get_ok_button().pressed.emit()
	_check(asked == [newer.id, older.id, "delete " + older.id], "the buttons act on the chosen world: %s" % [asked])

	for language in ["ru", "en"]:
		menu.set_language(language)
		menu.show_title_screen()
		await _fits(menu.title_page, 900.0 - 70.0, "title " + language)
		menu.show_worlds(rows)
		await _fits(menu.world_page, 0.0, "worlds " + language)
		menu.show_new_world("Ярослав", "Мир 3")
		await _fits(menu.new_world_page, 0.0, "new world " + language)
		menu.show_network_setup([], PackedStringArray(["192.168.0.12"]), 24680)
		menu.set_steam_note("Steam не запущен. Запустите Steam и войдите в свою учётную запись, чтобы видеть миры друзей.")
		menu._show_host_details(true)
		await _fits(menu.network_page, 0.0, "friends " + language)
		menu._show_host_details(false)
		menu.show_lobby({"title": "Волчий брод", "host": true, "started": false, "self": 1, "rows": [{"peer": 1, "name": "Рогнеда", "playing": false}]}, "192.168.0.12:24680")
		menu.set_friend_code("7K3QD-0XW5M")
		menu.set_steam_friends([{"id": 1, "name": "Мирон", "playing": true}], true, "Друзья в Steam видят ваш мир на странице «Сетевая игра».")
		await _fits(menu.lobby_page, 0.0, "lobby " + language)
	menu.free()
	_finish()

func _fits(page: Control, lowest: float, what: String) -> void:
	for _frame in 3:
		await process_frame
	var limit: float = lowest if lowest > 0.0 else 900.0 - Menu.PAGE_BOTTOM
	_check(page.get_rect().end.y <= limit + 0.5, "%s fits the screen: %.0f of %.0f" % [what, page.get_rect().end.y, limit])

func _world(profiles: Profiles, title: String, clock: float) -> Dictionary:
	var record := profiles.make_world("solo", title, Profiles.profile({"name": "Ярослав"}))
	var sim := Sim.new()
	sim.open(int(record.seed), Profiles.world_path(record))
	sim.login(1, record.token, "Ярослав")
	sim.clock = clock
	if clock > 0.0:
		sim.data.first_raid.wave = 3
	_check(sim.save() == OK and profiles.remember_world(record), "save " + title)
	return record

func _check_dates() -> void:
	var now := int(Time.get_unix_time_from_datetime_string("2026-12-31T01:30:00"))
	for sample: Array in [[now - 600, 0, true, "Сегодня, 01:20"], [now - 7200, 0, true, "Вчера, 23:30"], [now - 7200, 300, true, "Сегодня, 04:30"],
			[now - 86400 * 3, 0, true, "28 декабря"], [now - 86400 * 3, 0, false, "Dec 28"], [now - 86400 * 400, 0, true, "26 ноября 2025"], [0, 0, true, ""]]:
		var text := Summary.when(sample[0], now, sample[1], sample[2])
		_check(text == sample[3], "%s instead of %s" % [text, sample[3]])
