extends Control

signal character_requested(mode: String)
signal network_page_requested
signal character_edit_requested(mode: String)
signal character_confirmed(mode: String, profile: Dictionary)
signal world_requested(mode: String, world_id: String, world_title: String)
signal world_delete_requested(world_id: String)
signal continue_requested(world_id: String)
signal rejoin_requested
signal worlds_requested
signal server_requested(name: String, bind_ip: String, port: int, world_id: String)
signal network_join_requested(address: String, port: int)
signal steam_join_requested(lobby: String)
signal steam_invite_requested(friend: int)
signal discovery_requested
signal lobby_enter_requested
signal lobby_left
signal page_changed(page: String)
signal language_changed(language: String)
signal exit_requested
signal settings_requested

const Landscape = preload("res://scripts/menu_landscape.gd")
const Editor = preload("res://scripts/character_editor.gd")
const SteamLink = preload("res://scripts/steam_link.gd")
const FriendCode = preload("res://scripts/friend_code.gd")
const Royal = preload("res://art/royal/royal.gd")
const WorldCard = preload("res://scripts/world_card.gd")
const WorldCardList = preload("res://scripts/world_card_list.gd")
const WorldSummary = preload("res://scripts/world_summary.gd")
const GOLD := Royal.GOLD
const IVORY := Royal.BONE
const DIM := Royal.DIM
const DEFAULT_PORT := 24680
## The menu keeps to the left, so that the man in the picture stays in sight.
const MARGIN := 96.0
const TITLE_WIDTH := 440.0
const PAGE_WIDTH := 520.0
const PAGE_TOP := 64.0
const PAGE_BOTTOM := 118.0

var language := "ru"
var local_port := DEFAULT_PORT
var busy := false
var page := ""
var title_page: VBoxContainer
var world_page: VBoxContainer
var network_page: VBoxContainer
var lobby_page: VBoxContainer
var character_page: CenterContainer
var editor: PanelContainer
var active_mode := "solo"
var character_return_page := "title"
var title_font := Royal.FACE
var strings := {}
var action_buttons: Array[BaseButton] = []
var title_status: Label
var status: Label
var language_button: Button
var play_button: Button
var network_button: Button
var worlds_button: Button
var continue_button: WorldCard
var latest := {}
var summaries := WorldSummary.new()
var backdrop: Landscape
var rejoin_button: Button
var edition: Label
var world_list: WorldCardList
var worlds: Array = []
var world_title: LineEdit
var resume_button: Button
var delete_world_button: Button
var new_world_button: Button
var new_world_hero: Label
var new_world_page: VBoxContainer
var delete_dialog: ConfirmationDialog
var pending_delete := ""
var empty_worlds: Label
var host_world: OptionButton
var host_worlds: Array = []
var network_from_worlds := false
var host_name: LineEdit
var host_address: OptionButton
var host_addresses := PackedStringArray()
var host_port: SpinBox
var server_rows: VBoxContainer
var host_character_button: Button
var host_details: HBoxContainer
var host_details_button: Button
var servers: Array = []
var local_servers: Array = []
var steam_worlds: Array = []
var steam_note: Label
var address: LineEdit
var lobby_name: Label
var lobby_endpoint: LineEdit
var lobby_endpoint_row: HBoxContainer
var lobby_code_row: HBoxContainer
var lobby_code: Label
var lobby_steam_row: HBoxContainer
var lobby_steam_friends: OptionButton
var lobby_steam_status: Label
var lobby_roster: ItemList
var lobby_note: Label
var lobby_enter: Button
var copy_button: Button
var lobby_state := {}

func setup(initial_language: String) -> void:
	language = initial_language
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = _palette()
	backdrop = Landscape.new()
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_title()
	_build_worlds()
	_build_network()
	_build_lobby()
	_build_new_world()
	summaries.ready.connect(_show_facts)
	delete_dialog = ConfirmationDialog.new()
	delete_dialog.min_size.x = 390
	add_child(delete_dialog)
	delete_dialog.confirmed.connect(func() -> void:
		var id := pending_delete
		pending_delete = ""
		if not busy and not id.is_empty():
			summaries.finish()
			world_delete_requested.emit(id))
	_build_corner_controls()
	set_worlds([])
	_set_page("title")
	_translate()

func _palette() -> Theme:
	return Royal.theme()

func _build_title() -> void:
	title_page = Royal.column(0)
	add_child(title_page)
	title_page.anchor_top = 0.5
	title_page.anchor_bottom = 0.5
	title_page.offset_left = MARGIN
	title_page.offset_right = MARGIN + TITLE_WIDTH
	title_page.offset_top = -346.
	title_page.offset_bottom = -346.
	for entry in [["CROWN",74,10],["OF ASHES",44,9]]:
		var word := _headline(entry[0],entry[1],IVORY if entry[1]>50 else GOLD)
		var letters := FontVariation.new()
		letters.base_font = Royal.FACE
		letters.spacing_glyph = entry[2]
		word.add_theme_font_override("font",letters)
		title_page.add_child(word)
	_gap(title_page, 36)
	continue_button = WorldCard.new()
	continue_button.setup(true)
	continue_button.pressed.connect(_continue)
	title_page.add_child(continue_button)
	action_buttons.append(continue_button)
	_gap(title_page, 14)
	var nav := Royal.column(4, Control.MOUSE_FILTER_PASS)
	title_page.add_child(nav)
	rejoin_button = _navigation_button(nav, "Переподключиться", "Reconnect", func() -> void: rejoin_requested.emit())
	rejoin_button.hide()
	play_button = _navigation_button(nav, "Новая игра", "New game", func() -> void: _start_mode("solo"))
	network_button = _navigation_button(nav, "Играть с друзьями", "Play with friends", func() -> void: _start_mode("network"))
	worlds_button = _navigation_button(nav, "Мои миры", "My worlds", func() -> void:
		if not busy:
			worlds_requested.emit())
	_navigation_button(nav, "Настройки", "Settings", func() -> void: settings_requested.emit())
	_navigation_button(nav, "Выход", "Exit", func() -> void: exit_requested.emit())
	title_status = Royal.wrapped("", 15, GOLD)
	title_page.add_child(title_status)
	title_status.hide()

func _build_worlds() -> void:
	world_page = _page()
	_header(world_page, "Мои миры", "My worlds", _back_from_worlds)
	empty_worlds = _caption(world_page, "Сохранённых миров пока нет.", "No saved worlds yet.", 16)
	var world_actions := Royal.row(10, Control.MOUSE_FILTER_PASS)
	resume_button = _large_action(world_actions, "Играть", "Play", _resume_world, true)
	resume_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	delete_world_button = _large_action(world_actions, "Удалить", "Delete", _delete_selected_world)
	world_list = WorldCardList.new()
	world_list.setup(world_actions)
	world_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	world_page.add_child(world_list)
	world_list.item_selected.connect(func(_index: int) -> void: _refresh_controls())
	world_list.item_activated.connect(func(_index: int) -> void: _resume_world())
	new_world_button = _large_action(world_page, "Новый мир", "New world", func() -> void: _start_mode("solo"))

func _build_new_world() -> void:
	new_world_page = _page()
	_header(new_world_page, "Новый мир", "New world", show_title_screen)
	new_world_hero = Royal.label("", 17, IVORY)
	new_world_page.add_child(new_world_hero)
	var change := _action(new_world_page, "Изменить персонажа", "Change character", func() -> void: character_edit_requested.emit("solo"))
	change.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_gap(new_world_page, 10)
	_caption(new_world_page, "Название мира", "World name", 16)
	world_title = _line(48)
	world_title.custom_minimum_size.y = 44
	new_world_page.add_child(world_title)
	world_title.text_submitted.connect(func(_value: String) -> void: _create_world())
	_large_action(new_world_page, "Создать мир", "Create world", _create_world, true)

func _build_network() -> void:
	network_page = _page()
	_header(network_page, "Играть с друзьями", "Play with friends", _back_from_network)
	var heading := Royal.row(8, Control.MOUSE_FILTER_PASS)
	network_page.add_child(heading)
	_section(heading, "Войти к другу", "Join a friend").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action(heading, "Обновить", "Refresh", func() -> void: discovery_requested.emit())
	var found := ScrollContainer.new()
	found.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	found.custom_minimum_size.y = 148
	network_page.add_child(found)
	server_rows = Royal.column(8, Control.MOUSE_FILTER_PASS)
	var list := Royal.column(8, Control.MOUSE_FILTER_PASS)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	found.add_child(list)
	list.add_child(server_rows)
	steam_note = Royal.wrapped("", 14, DIM)
	list.add_child(steam_note)
	steam_note.hide()
	var direct := Royal.row(8, Control.MOUSE_FILTER_PASS)
	network_page.add_child(direct)
	address = _line(120)
	address.custom_minimum_size.y = 42
	address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	address.text_submitted.connect(func(_value: String) -> void: _submit_direct())
	direct.add_child(address)
	_action(direct, "Подключиться", "Connect", _submit_direct)
	network_page.add_child(HSeparator.new())
	_section(network_page, "Позвать к себе", "Host your friends")
	host_world = OptionButton.new()
	host_world.clip_text = true
	_field(network_page, "Мир", "World", host_world)
	host_world.item_selected.connect(_host_world_selected)
	host_name = _line(48)
	_field(network_page, "Название", "Name", host_name)
	host_name.text_submitted.connect(func(_value: String) -> void: _submit_host())
	host_character_button = _action(network_page, "Персонаж для нового мира", "Character for a new world",
		func() -> void: character_edit_requested.emit("network"))
	host_details_button = _action(network_page, "", "", func() -> void: _show_host_details(not host_details.visible))
	host_details_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	Royal.faces(host_details_button, "quiet", Vector4(4, 4, 13, 4))
	host_details = Royal.row(8, Control.MOUSE_FILTER_PASS)
	network_page.add_child(host_details)
	host_address = OptionButton.new()
	_field(host_details, "IP хоста", "Host IP", host_address)
	host_port = _port()
	host_port.tooltip_text = "UDP"
	host_port.custom_minimum_size = Vector2(118, 36)
	host_details.add_child(host_port)
	_large_action(network_page, "Открыть мир для друзей", "Open the world to friends", _submit_host, true)
	_show_host_details(false)

## Most players never need the address and the port, so they stay folded away.
func _show_host_details(open: bool) -> void:
	host_details.visible = open
	_word(host_details_button, "Скрыть IP и порт" if open else "Дополнительно: IP и порт", "Hide IP and port" if open else "More: IP and port")

func _build_lobby() -> void:
	lobby_page = _page()
	var form := lobby_page
	_header(form, "Сетевое лобби", "Multiplayer lobby", _leave_lobby)
	lobby_name = Royal.label("", 24, GOLD)
	form.add_child(lobby_name)
	lobby_code_row = Royal.row(12, Control.MOUSE_FILTER_PASS)
	form.add_child(lobby_code_row)
	_caption(lobby_code_row, "Код для друга", "Code for a friend", 17, IVORY)
	lobby_code = Royal.label("", 26, GOLD)
	lobby_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lobby_code_row.add_child(lobby_code)
	_action(lobby_code_row, "Копировать код", "Copy code", _copy_code)
	lobby_code_row.hide()
	lobby_endpoint_row = Royal.row(8, Control.MOUSE_FILTER_PASS)
	form.add_child(lobby_endpoint_row)
	lobby_endpoint = _line(120)
	lobby_endpoint.editable = false
	lobby_endpoint.add_theme_color_override("font_uneditable_color", IVORY)
	lobby_endpoint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lobby_endpoint_row.add_child(lobby_endpoint)
	copy_button = button("", 36)
	_word(copy_button, "Копировать адрес", "Copy address")
	copy_button.pressed.connect(_copy_endpoint)
	lobby_endpoint_row.add_child(copy_button)
	lobby_steam_row = Royal.row(8, Control.MOUSE_FILTER_PASS)
	form.add_child(lobby_steam_row)
	lobby_steam_friends = OptionButton.new()
	lobby_steam_friends.custom_minimum_size.y = 36
	lobby_steam_friends.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lobby_steam_friends.clip_text = true
	lobby_steam_row.add_child(lobby_steam_friends)
	_action(lobby_steam_row, "Пригласить через Steam", "Invite through Steam", func() -> void:
		if lobby_steam_friends.selected >= 0:
			steam_invite_requested.emit(int(lobby_steam_friends.get_selected_metadata())))
	lobby_steam_status = Royal.label("", 14, DIM)
	lobby_steam_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form.add_child(lobby_steam_status)
	lobby_steam_row.hide()
	lobby_steam_status.hide()
	_caption(form, "Игроки", "Players", 17, IVORY)
	lobby_roster = ItemList.new()
	lobby_roster.name = "LobbyRoster"
	lobby_roster.custom_minimum_size.y = 200
	lobby_roster.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lobby_roster.focus_mode = Control.FOCUS_NONE
	form.add_child(lobby_roster)
	lobby_note = Royal.wrapped("", 15, DIM)
	form.add_child(lobby_note)
	lobby_enter = _large_action(form, "", "", func() -> void: lobby_enter_requested.emit(), true)

func _build_corner_controls() -> void:
	var foot := Royal.row(20)
	add_child(foot)
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	foot.offset_left = MARGIN
	foot.offset_top = -66.0
	foot.offset_bottom = -34.0
	foot.offset_right = MARGIN + PAGE_WIDTH
	edition = Royal.label("", 14, Royal.FADED)
	edition.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(edition)
	language_button = button("", 32)
	Royal.faces(language_button, "quiet", Vector4(10, 2, 10, 2))
	Royal.symbol(language_button, "language", 18)
	language_button.pressed.connect(_switch_language)
	foot.add_child(language_button)
	status = Royal.wrapped("", 15, GOLD)
	status.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(status)
	status.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	status.offset_left = MARGIN
	status.offset_right = MARGIN + PAGE_WIDTH
	status.offset_top = -112.0
	status.offset_bottom = -70.0
	status.hide()

func show_character_editor(mode: String, initial: Dictionary = {}) -> void:
	active_mode = mode
	if page != "character":
		character_return_page = page
	if is_instance_valid(character_page):
		remove_child(character_page)
		character_page.queue_free()
	character_page = _center()
	editor = Editor.new()
	character_page.add_child(editor)
	editor.setup(language, initial)
	editor.back_requested.connect(return_from_character)
	editor.confirmed.connect(func(profile: Dictionary) -> void: character_confirmed.emit(active_mode, profile))
	set_status("", false)
	_set_page("character")
	editor.focus_name.call_deferred()

func return_from_character() -> void:
	set_status("", false)
	_set_page(character_return_page)

func set_rejoin_available(available: bool) -> void:
	rejoin_button.visible = available

## The worlds of the player, the last played one first. The first one waits on the large button of the title.
func set_worlds(records: Array) -> void:
	latest = records[0] if not records.is_empty() else {}
	continue_button.visible = not latest.is_empty()
	worlds_button.visible = not latest.is_empty()
	Royal.faces(play_button, "quiet" if continue_button.visible else "ember", Vector4(20, 7, 20, 7))
	if continue_button.visible:
		_mark_hover(play_button)
	_show_facts()

func _continue() -> void:
	if not busy and not latest.is_empty():
		summaries.finish()
		continue_requested.emit(str(latest.id))

func show_worlds(records: Array) -> void:
	worlds = records.duplicate(true)
	world_list.set_count(worlds.size())
	if not worlds.is_empty():
		world_list.select(0)
	_show_facts()
	set_status("", false)
	_set_page("worlds")
	_refresh_controls()

func show_new_world(hero: String, title: String) -> void:
	set_hero(hero)
	world_title.text = title
	set_status("", false)
	_set_page("new_world")
	_refresh_controls()

func set_hero(hero: String) -> void:
	new_world_hero.text = _t("Герой: %s", "Hero: %s") % hero
	new_world_hero.set_meta("hero", hero)

## What is known about the worlds goes onto their cards. The rest comes when it has been read.
func _show_facts() -> void:
	if not latest.is_empty():
		_fill_card(continue_button, latest)
	for index in world_list.cards.size():
		_fill_card(world_list.cards[index], worlds[index])

func _fill_card(card: WorldCard, world: Dictionary) -> void:
	var facts := summaries.about(world.path) if world.has("path") else {}
	var words: Array[String] = [str(world.get("name", ""))]
	if facts.has("day"):
		words.append(_t("день %d", "day %d") % facts.day)
		if facts.get("won", false):
			words.append(_t("победа", "victory"))
		if facts.over:
			words.append(_t("деревня пала", "the village fell"))
		elif facts.wave > 0:
			words.append(_t("волна %d", "wave %d") % facts.wave)
	if card != continue_button:
		words.append(_t("с друзьями", "co-op") if world.get("mode") == "network" else _t("один", "solo"))
	var now := int(Time.get_unix_time_from_system())
	var time := "" if card == continue_button else WorldSummary.when(int(world.get("saved_at", 0)), now, int(Time.get_time_zone_from_system().bias), language == "ru")
	card.present(_t("Продолжить", "Continue"), str(world.get("title", "")), "  ·  ".join(words), time, str(facts.get("season", "")))

func show_network_setup(records: Array, local_addresses: PackedStringArray, default_port: int, selected_world_id := "") -> void:
	if page != "network":
		network_from_worlds = page == "worlds" and not selected_world_id.is_empty()
	host_worlds = records.duplicate(true)
	host_addresses = local_addresses.duplicate()
	local_port = default_port
	_fill_host_worlds(selected_world_id)
	_host_world_selected(host_world.selected)
	set_status("", false)
	_set_page("network")

func set_discovered_servers(found: Array) -> void:
	local_servers = found.duplicate(true)
	_fill_servers()

func set_steam_worlds(found: Array) -> void:
	steam_worlds = found.duplicate(true)
	_fill_servers()

func set_steam_note(text: String) -> void:
	steam_note.text = text
	steam_note.visible = not text.is_empty()

func _endpoint(server: Dictionary) -> String:
	if server.has("lobby"):
		return SteamLink.INVITE_PREFIX + str(server.lobby)
	return "%s:%s" % [server.get("address", ""), server.get("port", 0)]

func _fill_servers() -> void:
	# The search repeats while the page is open. Rows that stay the same are kept, or a click on one would get lost.
	var found := steam_worlds + local_servers
	if server_rows.get_child_count() > 0 and found == servers and server_rows.get_meta("language", "") == language:
		return
	servers = found
	server_rows.set_meta("language", language)
	for old in server_rows.get_children():
		server_rows.remove_child(old)
		old.queue_free()
	if servers.is_empty():
		server_rows.add_child(Royal.wrapped(_t("Друзья пока не открыли мир. Он появится здесь сам, если вы дружите в Steam или сидите в одной сети.",
			"No friend has opened a world yet. It will show up here if you are friends on Steam or share a network."), 15, DIM))
	for server: Dictionary in servers:
		var row := Royal.plate(Royal.inset(Vector4(18, 9, 12, 9)))
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		server_rows.add_child(row)
		var line := Royal.row(14)
		row.add_child(line)
		var words := Royal.column(1)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(words)
		var endpoint := _endpoint(server)
		for part: Label in [Royal.label(str(server.get("name", endpoint)), 18, IVORY, true),
				Royal.label("%s  ·  Steam" % server.friend if server.has("lobby") else endpoint, 14, DIM)]:
			part.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			words.add_child(part)
		var join := primary_button(40)
		join.text = _t("Войти", "Join")
		join.custom_minimum_size.x = 104
		join.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		join.disabled = busy
		join.set_meta("join", true)
		join.pressed.connect(func() -> void:
			address.text = endpoint
			_submit_direct())
		line.add_child(join)

func show_lobby(state: Dictionary, endpoint: String) -> void:
	lobby_state = state
	lobby_name.text = str(state.title)
	lobby_endpoint.text = endpoint
	lobby_endpoint_row.visible = not endpoint.is_empty()
	if page != "lobby":
		set_status("", false)
		_set_page("lobby")
	_refresh_lobby()
	_refresh_controls()

func set_friend_code(code: String) -> void:
	lobby_code.text = code
	_refresh_steam_visibility()

func set_steam_friends(friends: Array, open: bool, text: String) -> void:
	var picked: int = lobby_steam_friends.get_selected_metadata() if lobby_steam_friends.selected >= 0 else 0
	lobby_steam_friends.clear()
	for friend: Dictionary in friends:
		lobby_steam_friends.add_item(str(friend.name) + (_t(" · в игре", " · in the game") if friend.playing else ""))
		var index := lobby_steam_friends.item_count - 1
		lobby_steam_friends.set_item_metadata(index, friend.id)
		if friend.id == picked:
			lobby_steam_friends.select(index)
	lobby_steam_status.text = text
	lobby_steam_row.set_meta("open", open and not friends.is_empty())
	_refresh_steam_visibility()

func _refresh_steam_visibility() -> void:
	var is_host := page == "lobby" and bool(lobby_state.get("host", false))
	lobby_code_row.visible = is_host and not lobby_code.text.is_empty()
	lobby_steam_row.visible = is_host and lobby_steam_row.get_meta("open", false)
	lobby_steam_status.visible = is_host and not lobby_steam_status.text.is_empty()

func _refresh_lobby() -> void:
	_refresh_steam_visibility()
	if lobby_state.is_empty():
		return
	var is_host := bool(lobby_state.host)
	var started := bool(lobby_state.started)
	var local_peer := int(lobby_state.self)
	var rows: Array = lobby_state.rows
	lobby_roster.clear()
	for row: Dictionary in rows:
		var tags: Array[String] = []
		var peer := int(row.peer)
		if peer == local_peer:
			tags.append(_t("вы", "you"))
		if peer == 1:
			tags.append(_t("хост", "host"))
		if bool(row.playing):
			tags.append(_t("в мире", "in world"))
		var name := str(row.name)
		if not tags.is_empty():
			name += " · " + " · ".join(tags)
		var index := lobby_roster.add_item(name)
		lobby_roster.set_item_selectable(index, false)
	lobby_enter.visible = is_host or started
	lobby_enter.text = _t("Запустить мир", "Launch world") if is_host else _t("Войти в мир", "Enter world")
	if is_host:
		lobby_note.text = _t("Запустите мир, когда все соберутся. Вы играете одной командой.", "Launch the world once everyone is here. You all play as one team.")
	elif started:
		lobby_note.text = _t("Мир запущен. Вы играете одной командой.", "The world is running. You all play as one team.")
	else:
		lobby_note.text = _t("Хост запустит мир для всех игроков в лобби.", "The host will launch the world for everyone in the lobby.")

func set_status(text: String, connecting: bool) -> void:
	if not is_instance_valid(status):
		return
	status.text = text
	title_status.text = text
	status.visible = page != "title" and not text.is_empty()
	title_status.visible = not text.is_empty()
	busy = connecting
	_refresh_controls()

func show_network_page() -> void:
	if page == "network" or page == "lobby":
		_set_page("network")
	elif not busy:
		network_page_requested.emit()

func show_title_screen() -> void:
	set_status("", false)
	_set_page("title")

func _set_page(next: String) -> void:
	page = next
	title_page.visible = page == "title"
	world_page.visible = page == "worlds"
	new_world_page.visible = page == "new_world"
	backdrop.set_shade(0.0 if page == "title" else 1.0)
	network_page.visible = page == "network"
	lobby_page.visible = page == "lobby"
	if is_instance_valid(character_page):
		character_page.visible = page == "character"
	status.visible = page != "title" and not status.text.is_empty()
	if is_inside_tree():
		get_viewport().gui_release_focus()
	page_changed.emit(page)

func _exit_tree() -> void:
	summaries.finish()

func _start_mode(mode: String) -> void:
	if not busy:
		active_mode = mode
		character_requested.emit(mode)

func _create_world() -> void:
	if busy:
		return
	var title := world_title.text.strip_edges()
	if title.is_empty():
		set_status(_t("Введите название мира.", "Enter a world name."), false)
		return
	world_requested.emit("solo", "", title)

func _resume_world() -> void:
	if busy or world_list.get_selected_items().is_empty():
		return
	var world: Dictionary = worlds[world_list.get_selected_items()[0]]
	summaries.finish()
	world_requested.emit(str(world.mode), str(world.id), str(world.title))

func _delete_selected_world() -> void:
	var selected := world_list.get_selected_items()
	if not selected.is_empty():
		_request_delete(worlds[selected[0]])

func _request_delete(world: Dictionary) -> void:
	if busy:
		return
	pending_delete = world.id
	delete_dialog.title = _t("Удалить мир", "Delete world")
	delete_dialog.dialog_text = _t("Удалить мир «%s» и убрать его прогресс из списка сохранений?",
		"Delete the world \"%s\" and remove its progress from the saved worlds list?") % str(world.title)
	delete_dialog.get_ok_button().text = _t("Удалить", "Delete")
	delete_dialog.get_cancel_button().text = _t("Отмена", "Cancel")
	delete_dialog.popup_centered()
	delete_dialog.get_cancel_button().grab_focus()

func _fill_host_worlds(selected_id: String) -> void:
	host_world.clear()
	host_world.add_item(_t("Новый мир", "New world"))
	host_world.set_item_metadata(0, "")
	for world in host_worlds:
		host_world.add_item(_world_label(world))
		var index := host_world.item_count - 1
		host_world.set_item_metadata(index, str(world.id))
		if selected_id == str(world.id):
			host_world.select(index)

func _host_world_selected(index: int) -> void:
	if index <= 0:
		host_name.text = _t("Мой сервер", "My server")
		host_port.value = local_port
		_fill_addresses()
		_refresh_controls()
		return
	var world: Dictionary = host_worlds[index - 1]
	host_name.text = str(world.get("title", ""))
	host_port.value = int(world.get("port", local_port))
	_fill_addresses(str(world.get("bind_ip", "")))
	_refresh_controls()

func _fill_addresses(selected := "") -> void:
	host_address.clear()
	host_address.add_item(_t("Автоматически", "Automatic"))
	host_address.set_item_metadata(0, "")
	for ip in host_addresses:
		host_address.add_item(ip)
		var index := host_address.item_count - 1
		host_address.set_item_metadata(index, ip)
		if ip == selected:
			host_address.select(index)

func _submit_host() -> void:
	if busy:
		return
	var name := host_name.text.strip_edges()
	if name.is_empty():
		set_status(_t("Введите название сервера.", "Enter a server name."), false)
		return
	if host_port.get_line_edit().has_focus():
		host_port.apply()
	server_requested.emit(name, _selected_text(host_address), int(host_port.value), _selected_text(host_world))

func _submit_direct() -> void:
	if busy:
		return
	var endpoint := address.text.strip_edges()
	if endpoint.is_empty():
		set_status(_t("Введите код друга или адрес.", "Enter a friend code or an address."), false)
		return
	if endpoint.left(SteamLink.INVITE_PREFIX.length()).to_lower() == SteamLink.INVITE_PREFIX:
		steam_join_requested.emit(endpoint.substr(SteamLink.INVITE_PREFIX.length()).strip_edges())
		return
	if FriendCode.resembles(endpoint):
		var code := FriendCode.tidy(endpoint)
		if code.is_empty():
			set_status(_t("В коде друга ошибка. Проверьте все 10 знаков.", "The friend code has a mistake. Check all 10 characters."), false)
		else:
			steam_join_requested.emit(code)
		return
	var target_port := local_port
	if endpoint.count(":") == 1:
		var parts := endpoint.split(":", true, 1)
		var host := parts[0].strip_edges()
		var suffix := parts[1].strip_edges()
		var parsed_port := suffix.to_int() if suffix.is_valid_int() else 0
		if host.is_empty() or parsed_port < 1 or parsed_port > 65535:
			set_status(_t("Введите адрес в формате IP:порт.", "Enter the address as IP:port."), false)
			return
		endpoint = host
		target_port = parsed_port
	network_join_requested.emit(endpoint, target_port)

func _copy_code() -> void:
	DisplayServer.clipboard_set(lobby_code.text)
	set_status(_t("Код скопирован. Отправьте его другу.", "Code copied. Send it to your friend."), false)

func _copy_endpoint() -> void:
	DisplayServer.clipboard_set(lobby_endpoint.text)
	set_status(_t("Адрес скопирован.", "Address copied."), false)

func _leave_lobby() -> void:
	lobby_state = {}
	_set_page("network")
	set_status("", false)
	lobby_left.emit()

func _back_from_worlds() -> void:
	show_title_screen()

func _back_from_network() -> void:
	if network_from_worlds:
		show_worlds(worlds)
	else:
		show_title_screen()

func _unhandled_input(event: InputEvent) -> void:
	if busy or not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.physical_keycode != KEY_ESCAPE:
		return
	match page:
		"character": return_from_character()
		"worlds": _back_from_worlds()
		"new_world": show_title_screen()
		"network": _back_from_network()
		"lobby": _leave_lobby()
		_: return
	get_viewport().set_input_as_handled()

func _refresh_controls() -> void:
	for button_node in action_buttons:
		button_node.disabled = busy
	resume_button.disabled = busy or world_list.get_selected_items().is_empty()
	delete_world_button.disabled = resume_button.disabled
	host_character_button.visible = host_world.selected <= 0
	for join in server_rows.find_children("*", "Button", true, false):
		join.disabled = busy
	empty_worlds.visible = worlds.is_empty()
	copy_button.disabled = busy
	for input in [address, host_name, world_title]:
		input.editable = not busy
	host_port.editable = not busy

func _switch_language() -> void:
	set_language("en" if language == "ru" else "ru")
	language_changed.emit(language)

func set_language(value: String) -> void:
	language = value
	_translate()

func _translate() -> void:
	for node in strings:
		var terms: Array = strings[node]
		node.text = _t(terms[0], terms[1])
	if is_instance_valid(editor):
		editor.set_language(language)
	_refresh_lobby()
	var selected_world := _selected_text(host_world)
	var selected_ip := _selected_text(host_address)
	_fill_host_worlds(selected_world)
	_fill_addresses(selected_ip)
	_show_facts()
	_fill_servers()
	new_world_hero.text = _t("Герой: %s", "Hero: %s") % new_world_hero.get_meta("hero", "")
	address.placeholder_text = _t("Код друга или адрес", "Friend code or address")
	edition.text = "%s  ·  Pre-Alpha" % ProjectSettings.get_setting("application/config/version", "0.1.0")
	language_button.text = _t("English", "Русский")
	_refresh_controls()

func _world_label(world: Dictionary) -> String:
	return "%s  ·  %s" % [world.get("title", ""), world.get("name", "")]

func _t(ru: String, en: String) -> String:
	return ru if language == "ru" else en

func _word(node: Control, ru: String, en: String) -> void:
	strings[node] = [ru, en]
	node.text = _t(ru, en)

func _center() -> CenterContainer:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	return center

func _header(parent: VBoxContainer, ru: String, en: String, back: Callable) -> void:
	var leave := _action(parent, "‹  Назад", "‹  Back", back)
	leave.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	leave.add_theme_font_size_override("font_size", 16)
	Royal.faces(leave, "quiet", Vector4(0, 4, 13, 4))
	leave.add_theme_color_override("font_color", GOLD)
	var title := _headline("", 40, IVORY)
	_word(title, ru, en)
	parent.add_child(title)
	_gap(parent, 4)

## A page stands on the picture itself, under the title of the game and as wide as the text needs.
func _page() -> VBoxContainer:
	var made := Royal.column(10, Control.MOUSE_FILTER_PASS)
	add_child(made)
	made.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	made.offset_left = MARGIN
	made.offset_right = MARGIN + PAGE_WIDTH
	made.offset_top = PAGE_TOP
	made.offset_bottom = -PAGE_BOTTOM
	return made

func _section(parent: Control, ru: String, en: String) -> Label:
	var made := _caption(parent, ru, en, 20, GOLD)
	made.add_theme_font_override("font", title_font)
	return made

static func _gap(parent: Control, height: float) -> void:
	var space := Control.new()
	space.custom_minimum_size.y = height
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(space)

func _field(parent: BoxContainer, ru: String, en: String, input: Control) -> void:
	var row := Royal.row(8, Control.MOUSE_FILTER_PASS)
	parent.add_child(row)
	var caption := _caption(row, ru, en)
	caption.custom_minimum_size.x = 116
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	input.custom_minimum_size.y = 36
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(input)

func _caption(parent: Control, ru: String, en: String, size: int = 14, color: Color = DIM) -> Label:
	var caption := Royal.label("", size, color)
	_word(caption, ru, en)
	parent.add_child(caption)
	return caption

func _headline(text: String, size: int, color: Color) -> Label:
	var headline := Royal.label(text, size, color)
	headline.add_theme_font_override("font", title_font)
	headline.add_theme_color_override("font_shadow_color", Color("#10130e"))
	headline.add_theme_constant_override("shadow_offset_y", 3)
	return headline

func _action(parent: Control, ru: String, en: String, callback: Callable, highlighted := false) -> Button:
	var result := primary_button(37) if highlighted else button("", 37)
	_word(result, ru, en)
	result.pressed.connect(callback)
	parent.add_child(result)
	action_buttons.append(result)
	return result

func _large_action(parent: Control, ru: String, en: String, callback: Callable, highlighted := false) -> Button:
	var result := _action(parent, ru, en, callback)
	result.custom_minimum_size.y = 50
	Royal.button(result, highlighted, true)
	return result

func _navigation_button(parent: Control, ru: String, en: String, callback: Callable) -> Button:
	var result := _action(parent, ru, en, callback)
	result.custom_minimum_size.y = 48
	result.alignment = HORIZONTAL_ALIGNMENT_LEFT
	Royal.button(result, false, true)
	Royal.faces(result, "quiet", Vector4(20, 7, 20, 7))
	result.add_theme_font_size_override("font_size", 22)
	_mark_hover(result)
	return result

## The line under the pointer gets a golden mark on its left side.
static func _mark_hover(result: Button) -> void:
	var over := Royal.flat(Color("ecc88c26"), GOLD, 0, Vector4(20, 7, 20, 7), 4)
	over.border_width_left = 3
	for state in ["hover", "focus"]:
		result.add_theme_stylebox_override(state, over)

static func _selected_text(option: OptionButton) -> String:
	return str(option.get_item_metadata(option.selected)) if option.selected >= 0 else ""

static func _line(max_chars: int) -> LineEdit:
	var input := LineEdit.new()
	input.max_length = max_chars
	input.custom_minimum_size.y = 36
	return input

static func _port() -> SpinBox:
	var input := SpinBox.new()
	input.min_value = 1
	input.max_value = 65535
	input.value = DEFAULT_PORT
	return input

static func button(text_value: String, height: float) -> Button:
	var result := Button.new()
	result.text = text_value
	result.custom_minimum_size.y = height
	result.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return result

static func primary_button(height: float) -> Button:
	var result := button("", height)
	Royal.button(result,true)
	return result
