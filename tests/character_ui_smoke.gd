extends SceneTree

const ClientScene = preload("res://Client.tscn")
const Network = preload("res://scripts/network_system.gd")
const Teams = preload("res://scripts/teams.gd")
const Discovery = preload("res://scripts/lan_discovery.gd")
const Appearance = preload("res://art/character_sprites.gd")
const Avatar3D = preload("res://scripts/world_avatar_3d.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Profiles = preload("res://scripts/character_profiles.gd")

const FIRST := {"name": "Алёна", "gender": 1, "build": 83, "skin": 4, "hair_style": 2, "hair_color": 1}
const SECOND := {"name": "Ярослав", "gender": 0, "build": 18, "skin": 2, "hair_style": 3, "hair_color": 4}
const HOST := {"name": "Светлана", "gender": 1, "build": 66, "skin": 1, "hair_style": 1, "hair_color": 5}
const GUEST := {"name": "Фёдор", "gender": 0, "build": 42, "skin": 3, "hair_style": 4, "hair_color": 2}

class GuestProfiles extends Profiles:
	var has_draft := false

	func preferred_character(mode: String) -> Dictionary:
		return draft(mode) if has_draft else {}

	func remember_draft(mode: String, appearance: Dictionary) -> bool:
		has_draft = super.remember_draft(mode, appearance)
		return has_draft

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var run_id := str(Time.get_ticks_usec())
	var first_title := "Лесной берег " + run_id
	var second_title := "Дальний луг " + run_id
	var server_name := "Мир друзей " + run_id
	var next_server_name := "Северный мир " + run_id
	var client := _client("ПервыйКлиент")
	if not _check(client.menu.page == "title", "a new client displays the title screen"):
		return
	client.menu.play_button.pressed.emit()
	if not _check(client.menu.page == "worlds" and client.own_id.is_empty(), "Play goes directly to the saved worlds"):
		return
	client.menu.solo_character_button.pressed.emit()
	if not _check(client.menu.page == "character" and client.menu.active_mode == "solo", "open the character editor on request"):
		return
	var editor: Control = client.menu.editor
	editor.name_field.text = " \u00a0\u2003 "
	editor.create_button.pressed.emit()
	if not _check(client.menu.page == "character" and not editor.error_label.text.is_empty(), "reject an all-whitespace name"):
		return
	editor.back_button.pressed.emit()
	if not _check(client.menu.page == "worlds", "Back returns from the solo character editor to the list"):
		return
	client.menu._back_from_worlds()
	client.menu.network_button.pressed.emit()
	if not _check(client.menu.page == "network" and client.own_id.is_empty(), "Multiplayer opens the server list directly"):
		return
	if not _press(client.menu.network_page, "Персонаж для нового мира"):
		return
	client.menu.editor.back_button.pressed.emit()
	if not _check(client.menu.page == "network", "Back returns to the server list"):
		return
	client.menu._back_from_network()
	if not await _new_solo_world(client, first_title, FIRST, true):
		return
	var first_id: String = _world_id(client, "solo", first_title)
	if not _check(not first_id.is_empty(), "save the new world's profile and record"):
		return
	client._ui_action("exit", "")
	if not await _new_solo_world(client, second_title, SECOND):
		return
	var second_id: String = _world_id(client, "solo", second_title)
	if not _check(not second_id.is_empty() and second_id != first_id, "each solo world gets a separate save ID"):
		return
	client._ui_action("exit", "")
	client.menu.play_button.pressed.emit()
	client.menu.world_title.text_submitted.emit(client.menu.world_title.text)
	if not await _wait_for(func() -> bool: return _matches(client, client.own_id, SECOND),
			"creating another world reuses the saved character without opening the editor"):
		return
	client._ui_action("exit", "")
	client.get_parent().queue_free()
	await process_frame
	client = _client("КлиентПослеПерезапуска")
	if not _check(client.profiles.draft("solo") == SECOND, "the latest solo draft reloads from disk"):
		return
	if not _continue_world(client, first_id):
		return
	if not await _wait_for(func() -> bool: return _matches(client, client.own_id, FIRST), "Continue restores the first world's own Cyrillic name and appearance after restart"):
		return
	client._ui_action("exit", "")
	if not _continue_world(client, second_id):
		return
	if not await _wait_for(func() -> bool: return _matches(client, client.own_id, SECOND), "Continue also restores the second world's distinct character"):
		return
	client._ui_action("exit", "")
	if not _delete_solo_world(client, second_id, first_id):
		return
	client.menu._back_from_worlds()

	client.menu.network_button.pressed.emit()
	if not _press(client.menu.network_page, "Персонаж для нового мира"):
		return
	if not _confirm_character(client, HOST, "network"):
		return
	if not _check(int(client.menu.host_port.value) == Network.default_port() and client.menu.host_address.selected == 0, "the host form defaults to the configured port and automatic IP"):
		return
	var port_probe := PacketPeerUDP.new()
	if not _check(port_probe.bind(0, "0.0.0.0") == OK, "find a free UDP port for the busy-port check"):
		return
	var port := port_probe.get_local_port()
	port_probe.close()
	if not _check(port > 0 and port != Discovery.PORT, "get the occupied UDP port"):
		return
	var occupied_socket := ENetMultiplayerPeer.new()
	if not _check(occupied_socket.create_server(port, 1) == OK, "occupy the port with an ENet server"):
		return
	client.menu.host_name.text = server_name
	client.menu.host_port.value = port
	client.menu.host_name.text_submitted.emit(server_name)
	if not _check(client.menu.page == "network" and client.menu.status.text == client.message("local_port_in_use") and client.own_id.is_empty(),
			"show a translated busy-port error and keep the host form open (page %s, message %s)" % [client.menu.page, client.menu.status.text]):
		return
	occupied_socket.close()
	client.menu.host_name.text_submitted.emit(server_name)
	if not await _wait_for(func() -> bool: return client.menu.page == "lobby", "enter the host lobby before the world"):
		return
	var endpoint: String = client.menu.lobby_endpoint.text
	if not _check(client.menu.lobby_name.text == server_name and client.own_id.is_empty() and client.frame.is_empty()
			and endpoint.get_slice(":", 0).is_valid_ip_address() and endpoint.get_slice(":", 1).to_int() == port,
			"the lobby shows the server name and copyable endpoint while gameplay waits"):
		return
	var team_picker: OptionButton = client.menu.team_picker
	if not _check(team_picker.item_count == 5 and client.menu.selected_team() == 0, "offer four teams and free-for-all in the lobby"):
		return
	team_picker.select(3)
	team_picker.item_selected.emit(3)
	client.menu.set_language("en")
	if not _check(client.menu.selected_team() == 3 and team_picker.get_item_text(3) == "Green team", "keep team selection when changing language"):
		return
	client.menu.set_language("ru")

	var guest := _client("Гость")
	guest.profiles = GuestProfiles.new()
	guest.menu.network_button.pressed.emit()
	if not _check(guest.menu.page == "network" and guest.own_id.is_empty(), "the guest opens the server list without an editor"):
		return
	guest.menu.address.text = endpoint
	guest.menu.address.text_submitted.emit(endpoint)
	if not await _wait_for(func() -> bool: return guest.menu.page == "character", "a first-time guest without a draft is asked for their character"):
		return
	if not _confirm_character(guest, GUEST, "network"):
		return
	if not await _wait_for(func() -> bool: return guest.menu.page == "lobby" and guest.menu.lobby_state.rows.size() == 2,
			"the guest sees the host and their own profile in the lobby"):
		return
	if not _check(guest.own_id.is_empty() and not guest.menu.lobby_enter.visible, "the waiting guest has no early entry button"):
		return
	guest.menu.team_picker.select(3)
	guest.menu.team_picker.item_selected.emit(3)
	if not await _wait_for(func() -> bool:
		return (_listed_together(client, "Зелёная команда · 2", HOST.name, GUEST.name)
			and _listed_together(guest, "Зелёная команда · 2", HOST.name, GUEST.name)),
		"both players see the two names under the green team"):
		return
	if not _press(client.menu.lobby_page, "Запустить мир"):
		return
	if not await _wait_for(func() -> bool:
		return _matches(client, guest.own_id, GUEST) and _matches(guest, client.own_id, HOST) and _matches(guest, guest.own_id, GUEST),
		"join by the advertised address and receive both players' names and appearances on both clients"):
		return
	var host_world_id: String = _world_id(client, "network", server_name)
	if not _check(not host_world_id.is_empty(), "save the network world independently of solo worlds"):
		return
	var guest_id: String = guest.own_id
	if not _check(_nameplate_matches(client, guest_id, GUEST.name)
			and _nameplate_matches(guest, guest_id, GUEST.name) and _nameplate_matches(guest, client.own_id, HOST.name),
			"network players see readable names above themselves and other players"):
		return
	var ally_nameplate: Label3D = guest.view._entities["players:" + client.own_id].nameplate
	if not _check(guest.hud.team_badge.visible and guest.hud.team_label.text == Teams.title(3, "ru")
			and ally_nameplate.modulate == Teams.tint(3), "show the selected team in the HUD and above allies"):
		return
	if not await _wear_clothing(client, guest):
		return
	guest._ui_action("exit", "")
	client._ui_action("exit", "")
	client.menu.network_button.pressed.emit()
	if not _press(client.menu.network_page, "Персонаж для нового мира"):
		return
	if not _confirm_character(client, SECOND, "network"):
		return
	client.menu.host_name.text = next_server_name
	client.menu.host_port.value = port
	client.menu.host_name.text_submitted.emit(next_server_name)
	if not await _wait_for(func() -> bool: return client.menu.page == "lobby", "create a second network lobby after the first has shut down"):
		return
	if not _press(client.menu.lobby_page, "Запустить мир"):
		return
	if not await _wait_for(func() -> bool: return _matches(client, client.own_id, SECOND), "the second network world uses its own character"):
		return
	var next_network_id := _world_id(client, "network", next_server_name)
	if not _check(not next_network_id.is_empty() and next_network_id != host_world_id, "the network worlds have separate saves"):
		return
	client._ui_action("exit", "")
	if not _continue_world(client, host_world_id):
		return
	if not _check(client.menu.page == "network" and client.menu.host_name.text == server_name and int(client.menu.host_port.value) == port,
			"Continue restores the saved network world's title and port"):
		return
	client.menu.host_name.text_submitted.emit(server_name)
	if not await _wait_for(func() -> bool: return client.menu.page == "lobby" and client.menu.selected_team() == 3,
			"reopen the saved world with the host's previous team selected"):
		return
	if not _press(client.menu.lobby_page, "Запустить мир"):
		return
	if not await _wait_for(func() -> bool: return _matches(client, client.own_id, HOST), "restore the host's own character"):
		return
	guest.menu.network_button.pressed.emit()
	guest.profiles.has_draft = false
	guest.menu.address.text = endpoint
	guest.menu.address.text_submitted.emit(endpoint)
	if not await _wait_for(func() -> bool: return (guest.menu.page == "lobby" and guest.menu.selected_team() == 3
			and guest.menu.lobby_enter.visible), "show the saved team and entry button in the running world's lobby"):
		return
	if not _press(guest.menu.lobby_page, "Войти в мир"):
		return
	if not await _wait_for(func() -> bool:
		return guest.own_id == guest_id and _matches(guest, guest_id, GUEST, "clothing") and _matches(client, guest_id, GUEST, "clothing"),
		"reload the guest's saved character and outfit on both clients"):
		return
	guest.toggle_panel("inventory")
	guest.inventory_view.clothing_button.pressed.emit()
	if not await _wait_for(func() -> bool: return _matches(client, guest_id, GUEST) and _matches(guest, guest_id, GUEST),
		"taking off clothing restores the mosaic state on both clients"):
		return
	guest._ui_action("exit", "")
	guest.audio.stop_playback()
	print("CHARACTER_UI_OK solo, shared team lobby, launch, late entry, saved characters, clothing and deletion recovery")
	client._quit_client()

func _client(label: String) -> Node:
	var branch := Node.new()
	branch.name = label
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var session := Network.new()
	session.name = "Session"
	branch.add_child(session)
	var client := ClientScene.instantiate()
	client.bind(session, {"lang": "ru"})
	branch.add_child(client)
	return client

func _new_solo_world(client: Node, title: String, character: Dictionary, ask_on_create := false) -> bool:
	client.menu.play_button.pressed.emit()
	client.menu.world_title.text = title
	if ask_on_create:
		client.menu.world_title.text_submitted.emit(title)
	else:
		client.menu.solo_character_button.pressed.emit()
	if not _confirm_character(client, character, "solo"):
		return false
	if not ask_on_create:
		client.menu.world_title.text_submitted.emit(title)
	return await _wait_for(func() -> bool: return _matches(client, client.own_id, character), "create a solo world with the chosen profile")

func _confirm_character(client: Node, character: Dictionary, mode: String) -> bool:
	if not _check(client.menu.page == "character", "display the editor for " + mode):
		return false
	var editor: Control = client.menu.editor
	editor.name_field.text = "  " + character.name + "  "
	for setting in ["gender", "skin", "hair_style", "hair_color"]:
		var option: OptionButton = editor.selectors[setting]
		option.select(character[setting])
		option.item_selected.emit(character[setting])
	editor.build_slider.value = character.build
	var matches := false
	if is_instance_valid(editor.preview_3d):
		var model: Node3D = editor.preview_3d._avatar
		matches = is_instance_valid(model) and str(model.get_meta(&"world_avatar_look", "")) == Avatar3D.appearance_key(character)
	else:
		matches = editor.preview.texture == Appearance.texture(character)
	if not _check(matches, "refresh the preview to match the character appearance"):
		return false
	editor.create_button.pressed.emit()
	var expect := "worlds" if mode == "solo" else "network"
	return _check(client.menu.page == expect and client.own_id.is_empty(), "confirm the character and show " + expect + " before entering the world")

func _delete_solo_world(client: Node, id: String, keep: String) -> bool:
	client.menu.play_button.pressed.emit()
	for index: int in client.menu.worlds.size():
		if client.menu.worlds[index].id != id:
			continue
		client.menu.world_list.select(index)
		client.menu.world_list.item_selected.emit(index)
		break
	client.menu.delete_world_button.pressed.emit()
	if not _check(client.menu.delete_dialog.visible and not client.profiles.saved_world(id).is_empty(),
			"deletion asks for confirmation and keeps the save"):
		return false
	client.menu.delete_dialog.get_cancel_button().pressed.emit()
	if not _check(not client.profiles.saved_world(id).is_empty(), "cancelling preserves the selected world"):
		return false
	client.menu.delete_world_button.pressed.emit()
	client.menu.delete_dialog.get_ok_button().pressed.emit()
	var deleted := DirAccess.get_directories_at(Profiles.DELETED_DIR)
	for folder: String in deleted:
		if folder.begins_with(id + "-"):
			var archive := Profiles.DELETED_DIR.path_join(folder)
			return _check(FileAccess.file_exists(archive.path_join("world.json"))
				and FileAccess.file_exists(archive.path_join("profile.json"))
				and client.profiles.saved_world(id).is_empty() and not client.profiles.saved_world(keep).is_empty(),
				"confirmed deletion archives the selected world and leaves the other world alone")
	return _check(false, "find the deleted world in the recovery directory")

func _continue_world(client: Node, id: String) -> bool:
	if not _check(client.menu.page == "title" and not client.menu.continue_button.disabled, "Continue is available from the title with saves"):
		return false
	client.menu.continue_button.pressed.emit()
	if client.menu.page == "worlds":
		for index in range(client.menu.worlds.size()):
			if client.menu.worlds[index].id == id:
				client.menu.world_list.select(index)
				client.menu.world_list.item_selected.emit(index)
				client.menu.resume_button.pressed.emit()
				return true
	return _check(false, "find the selected save in Continue")

func _world_id(client: Node, mode: String, title: String) -> String:
	for record in client.profiles.list_worlds(mode):
		if record.title == title:
			return record.id
	return ""

func _matches(client: Node, id: String, expected: Dictionary, clothing := "") -> bool:
	var character: Dictionary = client.frame.get("players", {}).get(id, {})
	return character.get("name") == expected.name and character.get("appearance") == Appearance.normalized(expected) \
		and character.get("clothing") == clothing

func _nameplate_matches(client: Node, id: String, expected: String) -> bool:
	var actor: Dictionary = client.view._entities.get("players:" + id, {})
	var label: Label3D = actor.get("nameplate")
	return is_instance_valid(label) and label.text == expected

func _wear_clothing(host: Node, guest: Node) -> bool:
	var id: String = guest.own_id
	var bag: Array = host.session.simulation.data.players[id].bag
	if not _check(Pack.add(bag, "clothing", 1) == 1, "supply one garment to test the inventory UI"):
		return false
	if not await _wait_for(func() -> bool: return guest.inventory_view.bag[0].get("item") == "clothing", "receive the garment in the inventory"):
		return false
	guest.toggle_panel("inventory")
	var slot: Button = guest.inventory_view.garment_slot
	var dropped := {"crown_bag_slot": 0, "crown_bag_item": "clothing"}
	if not _check(slot._can_drop_data(Vector2.ZERO, dropped)
			and guest.inventory_view.character_name.text == GUEST.name, "character panel shows the player name and accepts clothing"):
		return false
	slot._drop_data(Vector2.ZERO, dropped)
	return await _wait_for(func() -> bool:
		return (_matches(host, id, GUEST, "clothing") and _matches(guest, id, GUEST, "clothing")
			and guest.inventory_view.garment_slot.kind == "clothing"), "equip from the character slot and show the outfit on both clients")

func _listed_together(client: Node, heading: String, first: String, second: String) -> bool:
	var roster: ItemList = client.menu.lobby_roster
	for index in range(roster.item_count - 2):
		if roster.get_item_text(index) == heading:
			var next := roster.get_item_text(index + 1)
			var last := roster.get_item_text(index + 2)
			return (first in next and second in last) or (second in next and first in last)
	return false

func _press(container: Node, label: String) -> bool:
	for child: Node in container.find_children("*", "Button", true, false):
		if child.text == label and child.is_visible_in_tree() and not child.disabled:
			child.pressed.emit()
			return true
	return _check(false, "find the visible button " + label)

func _wait_for(condition: Callable, description: String) -> bool:
	var deadline := Time.get_ticks_msec() + 5500
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return _check(condition.call(), description)

func _check(okay: bool, description: String) -> bool:
	if not okay:
		printerr("CHARACTER_UI_FAILED ", description)
		quit(1)
	return okay
