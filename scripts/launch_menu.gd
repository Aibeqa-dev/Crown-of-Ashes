extends Control

signal character_requested(mode: String)
signal character_edit_requested(mode: String)
signal character_confirmed(mode: String, profile: Dictionary)
signal world_requested(mode: String, world_id: String, world_title: String)
signal world_delete_requested(world_id: String)
signal continue_requested
signal server_requested(name: String, bind_ip: String, port: int, world_id: String)
signal network_join_requested(address: String, port: int)
signal discovery_requested
signal server_confirmed
signal server_cancelled
signal page_changed(page: String)
signal steam_host_selected(world_id: String, title: String)
signal steam_join_selected(lobby_id: String)
signal language_changed(language: String)
signal exit_requested
signal settings_requested

const Landscape = preload("res://scripts/menu_landscape.gd")
const Editor = preload("res://scripts/character_editor.gd")
const Royal = preload("res://art/royal/royal.gd")
const GOLD := Royal.GOLD
const IVORY := Royal.BONE
const DIM := Royal.DIM
const DEFAULT_PORT := 24680

var language := "ru"
var local_port := DEFAULT_PORT
var busy := false
var steam_available := false
var steam_status := "steam_unavailable"
var steam_mode := false
var page := ""
var title_page: VBoxContainer
var world_page: CenterContainer
var network_page: CenterContainer
var confirm_page: CenterContainer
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
var address: LineEdit
var port: SpinBox
var direct_panel: VBoxContainer
var steam_panel: VBoxContainer
var direct_mode_button: Button
var steam_mode_button: Button
var lobby_id_field: LineEdit
var lobby_info: Label
var steam_host_button: Button
var steam_join_button: Button
var confirm_name: Label
var confirm_address: LineEdit
var copy_button: Button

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
	_build_confirmation()
	delete_dialog = ConfirmationDialog.new()
	delete_dialog.min_size.x = 390
	add_child(delete_dialog)
	delete_dialog.confirmed.connect(func() -> void:
		var id := pending_delete
		pending_delete = ""
		if not busy and not id.is_empty():
			world_delete_requested.emit(id))
	_build_corner_controls()
	_show_connection_mode(false)
	_set_page("title")
	_translate()

func _palette() -> Theme:
	var palette := Royal.theme()
	palette.default_font_size = 15
	palette.set_color("font_color", "Label", IVORY)
	palette.set_color("font_placeholder_color", "LineEdit", DIM)
	palette.set_color("font_color", "LineEdit", IVORY)
	palette.set_color("caret_color", "LineEdit", GOLD)
	palette.set_stylebox("normal", "LineEdit", box(Royal.SURFACE, Royal.EDGE, 6, 8))
	palette.set_stylebox("focus", "LineEdit", box(Royal.SURFACE, GOLD, 6, 8))
	palette.set_color("font_color", "Button", IVORY)
	palette.set_color("font_color", "ItemList", IVORY)
	palette.set_stylebox("panel", "ItemList", box(Royal.SURFACE, Royal.EDGE, 6, 4))
	palette.set_stylebox("selected", "ItemList", box(Royal.ACTIVE, GOLD, 4))
	palette.set_stylebox("selected_focus", "ItemList", box(Royal.ACTIVE, GOLD, 4))
	palette.set_stylebox("normal", "Button", box(Royal.SURFACE, Royal.EDGE, 6, 8))
	palette.set_stylebox("hover", "Button", box(Royal.ACTIVE, GOLD, 6, 8))
	palette.set_stylebox("pressed", "Button", box(Royal.INK, GOLD, 6, 8))
	palette.set_stylebox("focus", "Button", box(Color.TRANSPARENT, GOLD, 6))
	palette.set_stylebox("disabled", "Button", box(Color("#282a23"), Color("#4b4b3e"), 6, 8))
	return palette

func _build_title() -> void:
	title_page = VBoxContainer.new()
	add_child(title_page)
	title_page.anchor_top = 0.5
	title_page.anchor_bottom = 0.5
	title_page.offset_left = 84.0
	title_page.offset_right = 580.0
	title_page.offset_top = -280.0
	title_page.offset_bottom = -280.0
	title_page.add_theme_constant_override("separation", 8)
	title_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_page.add_child(Royal.image("banner", Vector2(380, 65)))
	title_page.add_child(_headline("CROWN OF ASHES", 42, IVORY))
	var edition := _headline("", 18, GOLD)
	_word(edition, "3D версия", "3D Edition")
	title_page.add_child(edition)
	var divider := ColorRect.new()
	divider.color = Color("#9c7749")
	divider.custom_minimum_size = Vector2(76, 2)
	divider.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_page.add_child(divider)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_top", 14)
	title_page.add_child(margin)
	var nav := _column(6)
	nav.custom_minimum_size.x = 286
	nav.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	margin.add_child(nav)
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
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 7)
	guest.add_child(tab_row)
	var group := ButtonGroup.new()
	direct_mode_button = _action(tab_row, "По адресу", "By address", func() -> void: _show_connection_mode(false))
	steam_mode_button = _action(tab_row, "Steam", "Steam", func() -> void: _show_connection_mode(true))
	for tab in [direct_mode_button, steam_mode_button]:
		tab.toggle_mode = true
		tab.button_group = group
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	direct_panel = _column(8)
	guest.add_child(direct_panel)
	var server_heading := HBoxContainer.new()
	direct_panel.add_child(server_heading)
	var nearby := _caption(server_heading, "Серверы в локальной сети", "Servers on the local network")
	nearby.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action(server_heading, "Обновить", "Refresh", func() -> void: discovery_requested.emit())
	server_list = ItemList.new()
	server_list.custom_minimum_size.y = 99
	direct_panel.add_child(server_list)
	server_list.item_selected.connect(_server_selected)
	server_list.item_activated.connect(func(index: int) -> void:
		_server_selected(index)
		_submit_direct())
	address = _line(120)
	address.text = "127.0.0.1"
	address.text_submitted.connect(func(_value: String) -> void: _submit_direct())
	_field(direct_panel, "Адрес сервера", "Server address", address)
	port = _port()
	_field(direct_panel, "Порт UDP", "UDP port", port)
	_action(direct_panel, "Подключиться", "Connect", _submit_direct, true)
	steam_panel = _column(7)
	guest.add_child(steam_panel)
	lobby_id_field = _line(20)
	lobby_id_field.text_submitted.connect(func(_value: String) -> void: _submit_steam_join())
	_field(steam_panel, "ID лобби Steam", "Steam lobby ID", lobby_id_field)
	lobby_info = label("", 14, DIM)
	lobby_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	steam_panel.add_child(lobby_info)
	steam_join_button = _action(steam_panel, "Войти в лобби", "Join lobby", _submit_steam_join, true)
	steam_host_button = _action(steam_panel, "Создать лобби для друзей", "Create a friends-only lobby", _submit_steam_host)

func _build_confirmation() -> void:
	confirm_page = _center()
	var form := _card(confirm_page, 576)
	_header(form, "Сервер создан", "Server ready", _cancel_server)
	confirm_name = label("", 24, GOLD)
	form.add_child(confirm_name)
	var address_row := HBoxContainer.new()
	address_row.add_theme_constant_override("separation", 8)
	form.add_child(address_row)
	confirm_address = _line(120)
	confirm_address.editable = false
	confirm_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	address_row.add_child(confirm_address)
	copy_button = button("", 36)
	_word(copy_button, "Копировать адрес", "Copy address")
	copy_button.pressed.connect(_copy_endpoint)
	address_row.add_child(copy_button)
	_caption(form, "Отправьте этот адрес игрокам, которые будут подключаться.", "Share this address with players who will join.")
	_action(form, "Запустить мир", "Launch world", func() -> void: server_confirmed.emit(), true)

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
	editor.custom_minimum_size.x = 640.0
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
	_show_connection_mode(false)

func set_discovered_servers(found: Array) -> void:
	var selected := ""
	if not server_list.get_selected_items().is_empty():
		var previous: Dictionary = servers[server_list.get_selected_items()[0]]
		selected = "%s:%s" % [previous.get("address", ""), previous.get("port", 0)]
	servers = found.duplicate(true)
	server_list.clear()
	if servers.is_empty():
		server_list.add_item(_t("Серверы пока не найдены", "No servers found"))
		server_list.set_item_selectable(0, false)
	for index in range(servers.size()):
		var server: Dictionary = servers[index]
		var endpoint := "%s:%s" % [server.get("address", ""), server.get("port", 0)]
		server_list.add_item("%s  ·  %s" % [server.get("name", endpoint), endpoint])
		if endpoint == selected:
			server_list.select(index)

func show_server_confirmation(name: String, endpoint: String) -> void:
	confirm_name.text = name
	confirm_address.text = endpoint
	set_status("", false)
	_set_page("confirmation")

func set_status(text: String, connecting: bool) -> void:
	if not is_instance_valid(status):
		return
	status.text = text
	title_status.text = text
	status.visible = page != "title" and not text.is_empty()
	title_status.visible = not text.is_empty()
	busy = connecting
	_refresh_controls()

func set_steam_available(available: bool, status_code: String = "") -> void:
	steam_available = available
	steam_status = status_code
	if is_instance_valid(lobby_info):
		_refresh_controls()

func show_steam_panel() -> void:
	if page == "network":
		_show_connection_mode(true)
	elif page != "character":
		_start_mode("network")

func show_network_page() -> void:
	if page == "network" or page == "confirmation":
		_set_page("network")
	else:
		_start_mode("network")

func show_title_screen() -> void:
	set_status("", false)
	_set_page("title")

func set_lobby_id(lobby_id: String) -> void:
	lobby_id_field.text = lobby_id.strip_edges()

func _set_page(next: String) -> void:
	page = next
	title_page.visible = page == "title"
	world_page.visible = page == "worlds"
	network_page.visible = page == "network"
	confirm_page.visible = page == "confirmation"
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
		set_status(_t("Введите адрес сервера.", "Enter a server address."), false)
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

func _server_selected(index: int) -> void:
	if index < 0 or index >= servers.size():
		return
	var server: Dictionary = servers[index]
	address.text = str(server.get("address", ""))
	port.value = int(server.get("port", local_port))

func _submit_steam_host() -> void:
	if busy or not steam_available:
		return
	var name := host_name.text.strip_edges()
	if name.is_empty():
		set_status(_t("Введите название сервера.", "Enter a server name."), false)
		return
	steam_host_selected.emit(_selected_text(host_world), name)

func _submit_steam_join() -> void:
	if busy or not steam_available:
		return
	var id := lobby_id_field.text.strip_edges()
	if not id.is_valid_int() or id.to_int() <= 0:
		set_status(_t("Введите ID лобби, полученный от друга.", "Enter the lobby ID shared by your friend."), false)
		return
	steam_join_selected.emit(id)

func _show_connection_mode(selected: bool) -> void:
	steam_mode = selected
	direct_mode_button.set_pressed_no_signal(not steam_mode)
	steam_mode_button.set_pressed_no_signal(steam_mode)
	direct_panel.visible = not steam_mode
	steam_panel.visible = steam_mode

func _copy_endpoint() -> void:
	DisplayServer.clipboard_set(confirm_address.text)
	set_status(_t("Адрес скопирован.", "Address copied."), false)

func _cancel_server() -> void:
	_set_page("network")
	set_status("", false)
	server_cancelled.emit()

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
		"confirmation": _cancel_server()
		_: return
	get_viewport().set_input_as_handled()

func _refresh_controls() -> void:
	for button_node in action_buttons:
		button_node.disabled = busy
	resume_button.disabled = busy or world_list.get_selected_items().is_empty()
	delete_world_button.disabled = resume_button.disabled
	delete_host_button.disabled = busy or host_world.selected <= 0
	empty_worlds.visible = worlds.is_empty()
	steam_join_button.disabled = busy or not steam_available
	steam_host_button.disabled = busy or not steam_available
	lobby_info.text = _steam_status_text()
	for input in [address, host_name, lobby_id_field, world_title]:
		input.editable = not busy
	for input in [port, host_port]:
		input.editable = not busy

func _steam_status_text() -> String:
	if steam_available:
		return _t("Введите ID лобби или примите приглашение в Steam.", "Enter a lobby ID or accept a Steam invite.")
	match steam_status:
		"app_id_required", "missing_app_id":
			return _t("Для этой сборки нужен App ID Steamworks.", "This build needs a Steamworks App ID.")
		"steam_not_running":
			return _t("Откройте Steam и войдите в аккаунт.", "Open Steam and sign in.")
		_:
			return _t("Подключение через Steam недоступно.", "Steam connections are unavailable.")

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
	set_discovered_servers(servers.duplicate(true))
	world_heading.text = _t("Продолжить игру", "Continue game") if world_mode == "continue" else _t("Одиночные миры", "Solo worlds")
	world_title.placeholder_text = _t("Название нового мира", "New world name")
	edition.text = "%s Pre-Alpha  ·  Windows" % ProjectSettings.get_setting("application/config/version", "0.1.0")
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
	card.add_theme_stylebox_override("panel", box(Color("#1a1d18f8"), Color("#716348"), 9, 20))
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
	result.custom_minimum_size.y = 47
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
	result.add_theme_stylebox_override("normal", box(Color("#765c36"), GOLD, 6, 8))
	result.add_theme_stylebox_override("hover", box(Color("#8b6e41"), GOLD, 6, 8))
	return result

static func box(fill: Color, border: Color, radius: int, margin: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = margin
	style.content_margin_top = margin
	style.content_margin_right = margin
	style.content_margin_bottom = margin
	return style
