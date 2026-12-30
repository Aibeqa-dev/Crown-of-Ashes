extends Control

signal character_requested(mode: String)
signal network_page_requested
signal character_edit_requested(mode: String)
signal character_confirmed(mode: String, profile: Dictionary)
signal world_requested(mode: String, world_id: String, world_title: String)
signal world_delete_requested(world_id: String)
signal continue_requested
signal rejoin_requested
signal server_requested(name: String, bind_ip: String, port: int, world_id: String)
signal network_join_requested(address: String, port: int)
signal porthole_join_requested(code: String)
signal porthole_download_requested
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
const Royal = preload("res://art/royal/royal.gd")
const GOLD := Royal.GOLD
const IVORY := Royal.BONE
const DIM := Royal.DIM
const DEFAULT_PORT := 24680
const PORTHOLE_PREFIX := "porthole:"

var language := "ru"
var local_port := DEFAULT_PORT
var busy := false
var page := ""
var title_page: VBoxContainer
var world_page: CenterContainer
var network_page: CenterContainer
var lobby_page: CenterContainer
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
var continue_button: Button
var rejoin_button: Button
var edition: Label
var world_list: ItemList
var worlds: Array = []
var world_mode := "solo"
var world_title: LineEdit
var new_world_row: HBoxContainer
var resume_button: Button
var delete_world_button: Button
var delete_host_button: Button
var solo_character_button: Button
var delete_dialog: ConfirmationDialog
var pending_delete := ""
var world_heading: Label
var empty_worlds: Label
var host_world: OptionButton
var host_worlds: Array = []
var network_from_continue := false
var host_name: LineEdit
var host_address: OptionButton
var host_addresses := PackedStringArray()
var host_port: SpinBox
var server_list: ItemList
var servers: Array = []
var local_servers: Array = []
var steam_worlds: Array = []
var steam_note: Label
var steam_join_button: Button
var address: LineEdit
var port: SpinBox
var porthole_available := true
var porthole_download_button: Button
var lobby_name: Label
var lobby_endpoint: LineEdit
var lobby_endpoint_row: HBoxContainer
var lobby_invite: LineEdit
var lobby_invite_row: HBoxContainer
var lobby_invite_status: Label
var lobby_porthole_download_button: Button
var lobby_steam_row: HBoxContainer
var lobby_steam_friends: OptionButton
var lobby_steam_status: Label
var lobby_roster: ItemList
var lobby_note: Label
var lobby_enter: Button
var copy_button: Button
var invite_copy_button: Button
var lobby_state := {}

func setup(initial_language: String) -> void:
	language = initial_language
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = _palette()
	var backdrop := Landscape.new()
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_title()
	_build_worlds()
	_build_network()
	_build_lobby()
	delete_dialog = ConfirmationDialog.new()
	delete_dialog.min_size.x = 390
	add_child(delete_dialog)
	delete_dialog.confirmed.connect(func() -> void:
		var id := pending_delete
		pending_delete = ""
		if not busy and not id.is_empty():
			world_delete_requested.emit(id))
	_build_corner_controls()
	_set_page("title")
	_translate()

func _palette() -> Theme:
	return Royal.theme()

func _build_title() -> void:
	title_page = VBoxContainer.new()
	add_child(title_page)
	title_page.anchor_top = 0.5
	title_page.anchor_bottom = 0.5
	title_page.offset_left = 82.
	title_page.offset_right = 490.
	title_page.offset_top = -304.
	title_page.offset_bottom = -304.
	title_page.add_theme_constant_override("separation", 3)
	title_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_page.add_child(Royal.image("insignia",Vector2(355,74)))
	for entry in [["CROWN",70,8],["OF ASHES",46,7]]:
		var word := _headline(entry[0],entry[1],IVORY if entry[1]>50 else GOLD)
		var letters := FontVariation.new()
		letters.base_font = Royal.FACE
		letters.spacing_glyph = entry[2]
		word.add_theme_font_override("font",letters)
		word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title_page.add_child(word)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_top", 35)
	title_page.add_child(margin)
	var nav := _column(10)
	nav.custom_minimum_size.x = 318
	nav.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	margin.add_child(nav)
	rejoin_button = _navigation_button(nav, "Переподключиться", "Reconnect", "people", func() -> void: rejoin_requested.emit(), true)
	rejoin_button.hide()
	play_button = _navigation_button(nav, "Играть", "Play", "play", func() -> void: _start_mode("solo"), true)
	network_button = _navigation_button(nav, "Сетевая игра", "Multiplayer", "people", func() -> void: _start_mode("network"))
	continue_button = _navigation_button(nav, "Продолжить", "Continue", "game", func() -> void: continue_requested.emit())
	continue_button.hide()
	_navigation_button(nav, "Настройки", "Settings", "settings", func() -> void: settings_requested.emit())
	_navigation_button(nav, "Выход", "Exit", "exit", func() -> void: exit_requested.emit())
	title_status = label("", 14, GOLD)
	title_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_page.add_child(title_status)
	title_status.hide()

func _build_worlds() -> void:
	world_page = _center()
	var form := _card(world_page, 618)
	world_heading = _header(form, "Миры", "Worlds", _back_from_worlds)
	world_list = ItemList.new()
	world_list.custom_minimum_size.y = 163
	form.add_child(world_list)
	world_list.item_selected.connect(func(_index: int) -> void: _refresh_controls())
	world_list.item_activated.connect(func(_index: int) -> void: _resume_world())
	empty_worlds = _caption(form, "Сохранённых миров пока нет.", "No saved worlds yet.")
	var world_actions := HBoxContainer.new()
	form.add_child(world_actions)
	resume_button = _action(world_actions, "Продолжить выбранный мир", "Continue selected world", _resume_world)
	resume_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	delete_world_button = _action(world_actions, "Удалить мир", "Delete world", _delete_selected_world)
	new_world_row = HBoxContainer.new()
	new_world_row.add_theme_constant_override("separation", 8)
	form.add_child(new_world_row)
	world_title = _line(48)
	world_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_world_row.add_child(world_title)
	world_title.text_submitted.connect(func(_value: String) -> void: _create_world())
	_action(new_world_row, "Создать мир", "Create world", _create_world, true)
	solo_character_button = _action(form, "Персонаж для нового мира", "Character for a new world",
		func() -> void: character_edit_requested.emit("solo"))

func _build_network() -> void:
	network_page = _center()
	var form := _card(network_page, 865)
	_header(form, "Сетевая игра", "Multiplayer", _back_from_network)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 18)
	form.add_child(columns)
	var host := _column(8)
	host.custom_minimum_size.x = 338
	host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(host)
	_caption(host, "Создать сервер", "Create server", 20, IVORY)
	var host_fields := _column(7)
	host.add_child(host_fields)
	host_world = OptionButton.new()
	_field(host_fields, "Мир", "World", host_world)
	host_world.item_selected.connect(_host_world_selected)
	delete_host_button = _action(host_fields, "Удалить выбранный мир", "Delete selected world", _delete_host_world)
	host_name = _line(48)
	_field(host_fields, "Название сервера", "Server name", host_name)
	host_name.text_submitted.connect(func(_value: String) -> void: _submit_host())
	host_address = OptionButton.new()
	_field(host_fields, "IP хоста", "Host IP", host_address)
	host_port = _port()
	_field(host_fields, "Порт UDP", "UDP port", host_port)
	var host_note := _caption(host, "Ручной IP выбирается из адресов этого компьютера.", "Manual binding uses an IP address on this computer.")
	host_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_action(host, "Создать сервер", "Create server", _submit_host, true)
	_action(host, "Персонаж для нового мира", "Character for a new world",
		func() -> void: character_edit_requested.emit("network"))
	columns.add_child(VSeparator.new())
	var guest := _column(8)
	guest.custom_minimum_size.x = 405
	guest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(guest)
	_caption(guest, "Подключение", "Join a server", 20, IVORY)
	var server_heading := HBoxContainer.new()
	guest.add_child(server_heading)
	var nearby := _caption(server_heading, "Серверы рядом и миры друзей в Steam", "Nearby servers and Steam friends' worlds")
	nearby.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action(server_heading, "Обновить", "Refresh", func() -> void: discovery_requested.emit())
	server_list = ItemList.new()
	server_list.custom_minimum_size.y = 99
	guest.add_child(server_list)
	server_list.item_selected.connect(_server_selected)
	server_list.item_activated.connect(func(index: int) -> void:
		_server_selected(index)
		_submit_direct())
	steam_note = label("", 14, DIM)
	steam_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guest.add_child(steam_note)
	steam_note.hide()
	steam_join_button = _action(guest, "Войти к другу через Steam", "Join a friend through Steam", _submit_steam)
	address = _line(120)
	address.text = "127.0.0.1"
	address.text_submitted.connect(func(_value: String) -> void: _submit_direct())
	_field(guest, "Адрес или код", "Address or invite", address)
	port = _port()
	_field(guest, "Порт UDP", "UDP port", port)
	_action(guest, "Подключиться", "Connect", _submit_direct, true)
	porthole_download_button = _action(guest, "Скачать Porthole", "Download Porthole", porthole_download_requested.emit)
	porthole_download_button.hide()

func _build_lobby() -> void:
	lobby_page = _center()
	var form := _card(lobby_page, 600)
	_header(form, "Сетевое лобби", "Multiplayer lobby", _leave_lobby)
	lobby_name = label("", 24, GOLD)
	form.add_child(lobby_name)
	lobby_endpoint_row = HBoxContainer.new()
	lobby_endpoint_row.add_theme_constant_override("separation", 8)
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
	lobby_invite_row = HBoxContainer.new()
	lobby_invite_row.add_theme_constant_override("separation", 8)
	form.add_child(lobby_invite_row)
	lobby_invite = _line(120)
	lobby_invite.editable = false
	lobby_invite.add_theme_color_override("font_uneditable_color", IVORY)
	lobby_invite.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lobby_invite_row.add_child(lobby_invite)
	invite_copy_button = _action(lobby_invite_row, "Копировать приглашение", "Copy invite", _copy_invite)
	lobby_invite_status = label("", 14, DIM)
	lobby_invite_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form.add_child(lobby_invite_status)
	lobby_steam_row = HBoxContainer.new()
	lobby_steam_row.add_theme_constant_override("separation", 8)
	form.add_child(lobby_steam_row)
	lobby_steam_friends = OptionButton.new()
	lobby_steam_friends.custom_minimum_size.y = 36
	lobby_steam_friends.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lobby_steam_friends.clip_text = true
	lobby_steam_row.add_child(lobby_steam_friends)
	_action(lobby_steam_row, "Пригласить через Steam", "Invite through Steam", func() -> void:
		if lobby_steam_friends.selected >= 0:
			steam_invite_requested.emit(int(lobby_steam_friends.get_selected_metadata())))
	lobby_steam_status = label("", 14, DIM)
	lobby_steam_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form.add_child(lobby_steam_status)
	lobby_steam_row.hide()
	lobby_steam_status.hide()
	lobby_porthole_download_button = _action(form, "Скачать Porthole", "Download Porthole", porthole_download_requested.emit)
	lobby_invite_row.hide()
	lobby_invite_status.hide()
	lobby_porthole_download_button.hide()
	_caption(form, "Игроки", "Players", 17, IVORY)
	lobby_roster = ItemList.new()
	lobby_roster.name = "LobbyRoster"
	lobby_roster.custom_minimum_size.y = 242
	lobby_roster.focus_mode = Control.FOCUS_NONE
	form.add_child(lobby_roster)
	lobby_note = label("", 15, DIM)
	form.add_child(lobby_note)
	lobby_enter = _action(form, "", "", func() -> void: lobby_enter_requested.emit(), true)

func _build_corner_controls() -> void:
	edition = label("", 13, DIM)
	add_child(edition)
	edition.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	edition.position.x = 84.0
	edition.offset_top = -59.0
	edition.offset_bottom = -37.0
	status = label("", 15, GOLD)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(status)
	status.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	status.offset_left = -425.0
	status.offset_right = 425.0
	status.offset_top = -58.0
	status.offset_bottom = -28.0
	status.hide()
	language_button = button("", 36)
	language_button.custom_minimum_size.x = 104
	Royal.faces(language_button, "plain", Vector4(13, 4, 13, 4), 18.0)
	language_button.pressed.connect(_switch_language)
	add_child(language_button)
	language_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	language_button.offset_left = -188.0
	language_button.offset_right = -84.0
	language_button.offset_top = 30.0
	language_button.offset_bottom = 66.0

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

func set_continue_available(available: bool) -> void:
	continue_button.visible = available

func show_worlds(mode: String, records: Array) -> void:
	world_mode = mode
	worlds = records.duplicate(true)
	world_list.clear()
	for world in worlds:
		world_list.add_item(_world_label(world))
	new_world_row.visible = mode != "continue"
	solo_character_button.visible = mode != "continue"
	world_title.text = _t("Мир %d", "World %d") % (worlds.size() + 1)
	world_heading.text = _t("Продолжить игру", "Continue game") if mode == "continue" else _t("Одиночные миры", "Solo worlds")
	set_status("", false)
	_set_page("worlds")
	_refresh_controls()

func show_network_setup(records: Array, local_addresses: PackedStringArray, default_port: int, selected_world_id := "") -> void:
	if page != "network":
		network_from_continue = page == "worlds" and world_mode == "continue" and not selected_world_id.is_empty()
	host_worlds = records.duplicate(true)
	host_addresses = local_addresses.duplicate()
	local_port = default_port
	_fill_host_worlds(selected_world_id)
	_host_world_selected(host_world.selected)
	port.value = local_port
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
	var selected := ""
	if not server_list.get_selected_items().is_empty():
		selected = _endpoint(servers[server_list.get_selected_items()[0]])
	servers = steam_worlds + local_servers
	server_list.clear()
	if servers.is_empty():
		server_list.add_item(_t("Серверы пока не найдены", "No servers found"))
		server_list.set_item_selectable(0, false)
	for index in range(servers.size()):
		var server: Dictionary = servers[index]
		var endpoint := _endpoint(server)
		server_list.add_item("%s  ·  %s" % [server.get("name", endpoint), "Steam, " + server.friend if server.has("lobby") else endpoint])
		if endpoint == selected:
			server_list.select(index)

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

func set_porthole_available(available: bool) -> void:
	porthole_available = available
	porthole_download_button.visible = not available
	_refresh_porthole_visibility()

func set_porthole_invite(invite: String, invite_status: String) -> void:
	lobby_invite.text = invite
	lobby_invite_status.text = invite_status
	_refresh_porthole_visibility()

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
	_refresh_porthole_visibility()

func _refresh_porthole_visibility() -> void:
	var is_host := page == "lobby" and bool(lobby_state.get("host", false))
	lobby_steam_row.visible = is_host and lobby_steam_row.get_meta("open", false)
	lobby_steam_status.visible = is_host and not lobby_steam_status.text.is_empty()
	lobby_invite_row.visible = is_host and not lobby_invite.text.is_empty()
	lobby_invite_status.visible = is_host and not lobby_invite_status.text.is_empty()
	lobby_porthole_download_button.visible = is_host and not porthole_available

func _refresh_lobby() -> void:
	_refresh_porthole_visibility()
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
	var leaving_lobby := page == "lobby" and next != "lobby"
	page = next
	if leaving_lobby:
		set_porthole_invite("", "")
	title_page.visible = page == "title"
	world_page.visible = page == "worlds"
	network_page.visible = page == "network"
	lobby_page.visible = page == "lobby"
	if is_instance_valid(character_page):
		character_page.visible = page == "character"
	status.visible = page != "title" and not status.text.is_empty()
	if is_inside_tree():
		get_viewport().gui_release_focus()
	page_changed.emit(page)

func _start_mode(mode: String) -> void:
	if not busy:
		active_mode = mode
		character_requested.emit(mode)

func _create_world() -> void:
	if busy or world_mode == "continue":
		return
	var title := world_title.text.strip_edges()
	if title.is_empty():
		set_status(_t("Введите название мира.", "Enter a world name."), false)
		return
	world_requested.emit(world_mode, "", title)

func _resume_world() -> void:
	if busy or world_list.get_selected_items().is_empty():
		return
	var world: Dictionary = worlds[world_list.get_selected_items()[0]]
	world_requested.emit(world_mode, str(world.id), str(world.title))

func _delete_selected_world() -> void:
	var selected := world_list.get_selected_items()
	if not selected.is_empty():
		_request_delete(worlds[selected[0]])

func _delete_host_world() -> void:
	if host_world.selected > 0:
		_request_delete(host_worlds[host_world.selected - 1])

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
		set_status(_t("Введите адрес или приглашение.", "Enter an address or invite."), false)
		return
	if endpoint.left(PORTHOLE_PREFIX.length()).to_lower() == PORTHOLE_PREFIX:
		var code := endpoint.substr(PORTHOLE_PREFIX.length()).strip_edges()
		if code.is_empty():
			set_status(_t("Вставьте приглашение целиком.", "Paste the full invite."), false)
			return
		porthole_join_requested.emit(code)
		return
	if endpoint.left(SteamLink.INVITE_PREFIX.length()).to_lower() == SteamLink.INVITE_PREFIX:
		steam_join_requested.emit(endpoint.substr(SteamLink.INVITE_PREFIX.length()).strip_edges())
		return
	if port.get_line_edit().has_focus():
		port.apply()
	var target_port := int(port.value)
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
		address.text = endpoint
		port.value = target_port
	network_join_requested.emit(endpoint, target_port)

# Joins the selected friend, or the first one on the list. An empty number asks the client to explain what is missing.
func _submit_steam() -> void:
	if busy:
		return
	var chosen := ""
	var picked := server_list.get_selected_items()
	if not picked.is_empty() and picked[0] < steam_worlds.size():
		chosen = str(steam_worlds[picked[0]].lobby)
	elif not steam_worlds.is_empty():
		chosen = str(steam_worlds[0].lobby)
	steam_join_requested.emit(chosen)

func _server_selected(index: int) -> void:
	if index < 0 or index >= servers.size():
		return
	var server: Dictionary = servers[index]
	if server.has("lobby"):
		address.text = _endpoint(server)
		return
	address.text = str(server.get("address", ""))
	port.value = int(server.get("port", local_port))

func _copy_endpoint() -> void:
	DisplayServer.clipboard_set(lobby_endpoint.text)
	set_status(_t("Адрес скопирован.", "Address copied."), false)

func _copy_invite() -> void:
	DisplayServer.clipboard_set(lobby_invite.text)
	set_status(_t("Приглашение скопировано.", "Invite copied."), false)

func _leave_lobby() -> void:
	lobby_state = {}
	_set_page("network")
	set_status("", false)
	lobby_left.emit()

func _back_from_worlds() -> void:
	show_title_screen()

func _back_from_network() -> void:
	if network_from_continue:
		show_worlds("continue", worlds)
	else:
		show_title_screen()

func _unhandled_input(event: InputEvent) -> void:
	if busy or not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.physical_keycode != KEY_ESCAPE:
		return
	match page:
		"character": return_from_character()
		"worlds": _back_from_worlds()
		"network": _back_from_network()
		"lobby": _leave_lobby()
		_: return
	get_viewport().set_input_as_handled()

func _refresh_controls() -> void:
	for button_node in action_buttons:
		button_node.disabled = busy
	resume_button.disabled = busy or world_list.get_selected_items().is_empty()
	delete_world_button.disabled = resume_button.disabled
	delete_host_button.disabled = busy or host_world.selected <= 0
	empty_worlds.visible = worlds.is_empty()
	copy_button.disabled = busy
	for input in [address, host_name, world_title]:
		input.editable = not busy
	for input in [port, host_port]:
		input.editable = not busy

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
	var selected := world_list.get_selected_items()
	world_list.clear()
	for world in worlds:
		world_list.add_item(_world_label(world))
	if not selected.is_empty():
		world_list.select(selected[0])
	_fill_servers()
	world_heading.text = _t("Продолжить игру", "Continue game") if world_mode == "continue" else _t("Одиночные миры", "Solo worlds")
	world_title.placeholder_text = _t("Название нового мира", "New world name")
	address.placeholder_text = _t("IP:порт или приглашение", "IP:port or invite")
	edition.text = "Crown of Ashes    /    %s    ·    Pre-Alpha" % ProjectSettings.get_setting("application/config/version", "0.1.0")
	language_button.text = _t("English", "Русский")
	_refresh_controls()

func _world_label(world: Dictionary) -> String:
	var title := str(world.get("title", ""))
	var character := str(world.get("name", ""))
	if world_mode == "continue" and world.has("mode"):
		var prefix := _t("Сеть", "Multiplayer") if world.mode in ["network", "host"] else _t("Одиночная", "Solo")
		title = "%s  ·  %s" % [prefix, title]
	return "%s  ·  %s" % [title, character] if not character.is_empty() else title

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

func _card(parent: Control, width: float) -> VBoxContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size.x = width
	card.add_theme_stylebox_override("panel", Royal.card(Vector4(28,24,28,26)))
	parent.add_child(card)
	var form := _column(12)
	card.add_child(form)
	return form

func _header(parent: VBoxContainer, ru: String, en: String, back: Callable) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var title := _headline("", 31, IVORY)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_word(title, ru, en)
	row.add_child(title)
	_action(row, "Назад", "Back", back)
	return title

func _field(parent: VBoxContainer, ru: String, en: String, input: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var caption := _caption(row, ru, en)
	caption.custom_minimum_size.x = 116
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	input.custom_minimum_size.y = 36
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(input)

func _caption(parent: Control, ru: String, en: String, size: int = 14, color: Color = DIM) -> Label:
	var caption := label("", size, color)
	_word(caption, ru, en)
	parent.add_child(caption)
	return caption

func _headline(text: String, size: int, color: Color) -> Label:
	var headline := label(text, size, color)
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

func _navigation_button(parent: Control, ru: String, en: String, icon: String, callback: Callable, prominent := false) -> Button:
	var result := _action(parent, ru, en, callback)
	result.custom_minimum_size.y = 53
	result.alignment = HORIZONTAL_ALIGNMENT_LEFT
	Royal.symbol(result, icon, 23)
	Royal.button(result, prominent, true)
	return result

static func _selected_text(option: OptionButton) -> String:
	return str(option.get_item_metadata(option.selected)) if option.selected >= 0 else ""

static func _column(separation: int) -> VBoxContainer:
	var result := VBoxContainer.new()
	result.add_theme_constant_override("separation", separation)
	return result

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

static func label(text_value: String, size: int, color: Color) -> Label:
	var result := Label.new()
	result.text = text_value
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", color)
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result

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
