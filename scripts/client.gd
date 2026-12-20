extends Node

const World = preload("res://scripts/world_system.gd")
const WorldScene = preload("res://World3D.tscn")
const LaunchMenu = preload("res://scripts/launch_menu.gd")
const SteamLobby = preload("res://scripts/steam_lobby.gd")
const Settings = preload("res://scripts/settings_system.gd")
const SettingsMenu = preload("res://scripts/settings_ui.gd")
const PauseMenu = preload("res://scripts/pause_menu.gd")
const GameAudio = preload("res://scripts/game_audio.gd")
const InventoryUI = preload("res://scripts/inventory_ui.gd")
const ChestUI = preload("res://scripts/chest_ui.gd")
const ResidentBookUI = preload("res://scripts/resident_book_ui.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Profiles = preload("res://scripts/character_profiles.gd")
const Resources = preload("res://scripts/resource_rules.gd")
const RANGE_SQUARED := 2.25 * 2.25
const MINE_SOURCES := ["stone", "iron_ore"]
const RESULTS := {
	"unreachable": ["Сервер недоступен. Проверьте адрес и порт.", "Server unavailable. Check the address and port."],
	"local_port_in_use": ["UDP-порт занят. Закройте старый сервер или выберите порт в сетевой игре.", "The UDP port is busy. Close the old server or choose a port in Multiplayer."],
	"local_old_server": ["На локальном порту работает сервер другой версии. Закройте его и снова нажмите «Играть».", "A different version is running locally. Close the old server and select Play again."],
	"local_save_error": ["Не удалось открыть сохранение локального мира.", "The local world save could not be opened."],
	"steam_bad_lobby": ["Введите ID лобби Steam.", "Enter a Steam lobby ID."],
	"steam_create_failed": ["Steam не удалось создать лобби.", "Steam could not create the lobby."],
	"steam_join_failed": ["Лобби недоступно. Проверьте приглашение.", "The lobby is unavailable. Check your invite."],
	"steam_wrong_lobby": ["Это лобби другой игры или версии.", "This lobby belongs to another game or version."],
	"steam_transport_failed": ["Сетевое соединение Steam не открылось.", "The Steam connection could not be opened."],
	"steam_timeout": ["Steam не ответил вовремя. Попробуйте ещё раз.", "Steam did not respond in time. Try again."],
	"steam_membership": ["Доступ к миру требует членства в лобби.", "Joining this world requires lobby membership."],
	"steam_busy": ["Дождитесь ответа Steam и повторите попытку.", "Wait for Steam to respond, then try again."],
	"connection_lost": ["Связь с сервером потеряна.", "Connection to the server was lost."],
	"version": ["Версии сервера и клиента различаются.", "Server and client versions differ."],
	"bad_profile": ["Введите имя персонажа длиной от 1 до 28 символов.", "Enter a character name from 1 to 28 characters."],
	"profile_write_failed": ["Не удалось сохранить профиль персонажа.", "Could not save the character profile."],
	"world_missing": ["Сохранение мира недоступно.", "The world save is unavailable."],
	"bad_server_name": ["Введите название сервера.", "Enter a server name."],
	"invalid_bind_address": ["Выбранный IP-адрес недоступен на этом компьютере.", "That IP address is unavailable on this computer."],
	"bad_server_port": ["Введите порт от 1 до 65535.", "Enter a port from 1 to 65535."],
	"host_not_ready": ["Хост ещё не подтвердил запуск сервера.", "The host has not confirmed the server launch."],
	"clothing_on": ["Одежда надета.", "Clothing equipped."],
	"clothing_off": ["Одежда возвращена в сумку.", "Clothing returned to the bag."],
	"already_clothed": ["Одежда уже надета.", "Clothing is already equipped."],
	"nothing_worn": ["Снимать нечего.", "No clothing is equipped."],
	"already_online": ["Этот профиль уже в игре. Выберите другой профиль.", "This profile is already in use. Choose another profile."],
	"denied": ["Команда отклонена.", "Command rejected."],
	"too_far": ["Подойдите ближе.", "Move closer."],
	"no_resource": ["Рядом нет доступного источника.", "No available source nearby."],
	"no_tree_nearby": ["Рядом нет дерева, которое можно срубить.", "No tree close enough to chop."],
	"nothing_to_pick_up": ["Рядом нечего подобрать.", "Nothing nearby to pick up."],
	"axe_required": ["Выберите каменный топор на панели быстрого доступа.", "Select a stone axe on the hotbar."],
	"pickaxe_required": ["Для добычи из залежи выберите кирку на панели быстрого доступа.", "Select a pickaxe on the hotbar to mine the deposit."],
	"mine_control": ["Подойдите к залежи с киркой и разбейте её, затем подберите добычу.", "Approach a deposit with a pickaxe, break it, then pick up the drops."],
	"chopped": ["Ударов до падения дерева — %s.", "Hits left before the tree falls: %s."],
	"tree_felled": ["Дерево упало. Подберите брёвна на месте сруба (×%s).", "The tree fell. Pick up the logs at the felling site (×%s)."],
	"rock_hit": ["До разрушения залежи осталось ударов: %s.", "Hits left to break the deposit: %s."],
	"rock_broken": ["Залежь разбита. Подберите с земли: %s ×%s.", "Deposit broken. Pick up from the ground: %s ×%s."],
	"depleted": ["Источник истощён.", "This deposit is depleted."],
	"full": ["Инвентарь заполнен.", "Your inventory is full."],
	"settled": ["У вас уже есть поселение.", "You already have a settlement."],
	"overlap": ["Слишком близко к другому поселению.", "Too close to another settlement."],
	"terrain": ["Для строительства нужна сухая пригодная поверхность.", "Buildings need appropriate dry ground."],
	"founded": ["Поселение основано. Теперь можно строить.", "Settlement founded. You can now build here."],
	"found_first": ["Сначала основайте поселение (O).", "Found a settlement first (O)."],
	"territory": ["Участок за пределами доступной территории.", "This tile is outside your available territory."],
	"occupied": ["На участке кто-то стоит.", "Someone is standing on the tile."],
	"limit": ["Достигнут лимит для этой постройки или поселения.", "The building or settlement limit has been reached."],
	"cost": ["Недостаточно доступных материалов.", "You need more available materials."],
	"placed": ["Стройплощадка заложена. Подойдите ко входу и нажмите клавишу взаимодействия.", "Site placed. Approach the entrance and press the interact key to build."],
	"fence_upgrade_started": ["Материалы внесены. Нажмите «Продолжить улучшение» и работайте у забора.", "Materials paid. Select ‘Continue upgrade’ and work beside the fence."],
	"gate_converted": ["Секция превращена в ворота.", "The fence segment is now a gate."],
	"gate_opened": ["Ворота открыты.", "Gate opened."],
	"gate_closed": ["Ворота закрыты.", "Gate closed."],
	"gate_occupied": ["Дождитесь, пока проход освободится.", "Wait for the passage to clear."],
	"gate_straight_required": ["Нужна готовая прямая секция между двумя секциями вашего забора.", "Select a finished straight segment between two segments of your fence."],
	"build_in_progress": ["Улучшение уже начато. Продолжите работу у забора.", "The upgrade has started. Continue working beside the fence."],
	"needs_home": ["Сначала достройте дом жителя.", "Finish a resident’s house first."],
	"beds": ["Нет свободных мест для жителей.", "There are no free beds."],
	"rescued": ["Человек спасён и идёт в поселение. После прибытия он появится в книге у алтаря.", "The rescued person is on the way. They will appear in the altar ledger on arrival."],
	"captive_guarded": ["Сначала победите охрану лагеря.", "Defeat the camp guards first."],
	"captive_missing": ["Этот человек уже покинул лагерь.", "That person has already left the camp."],
	"captive_claimed": ["Спасённого ждут в другом поселении.", "The rescued person is waiting for another settlement."],
	"rescue_found_first": ["Человек свободен. Он ждёт, когда вы достроите центр поселения.", "The person is free and will wait for your village center to be completed."],
	"rescue_needs_home": ["Человек свободен. Достройте дом жителя, чтобы он смог поселиться.", "The person is free. Finish a resident's house to give them a home."],
	"rescue_beds": ["Человек свободен и ждёт свободного места в поселении.", "The person is free and waiting for housing to become available."],
	"rescue_no_path": ["Человек свободен. Освободите проход в поселение.", "The person is free. Clear a route to the settlement."],
	"near_altar": ["Подойдите к книге у алтаря в центре деревни.", "Approach the book at the village altar."],
	"task_assigned": ["Поручение назначено.", "Assignment set."],
	"task_pending": ["Житель разгрузит припасы перед сменой поручения.", "The resident will unload their supplies before changing tasks."],
	"task_cancelled": ["Поручение отменено.", "Assignment cancelled."],
	"gear_enabled": ["Житель будет самостоятельно пополнять снаряжение.", "The resident will maintain their own equipment."],
	"gear_disabled": ["Самостоятельное пополнение снаряжения отключено.", "Automatic equipment maintenance is off."],
	"task_active": ["Сначала измените или отмените поручение в книге поселения.", "Change or cancel the assignment in the settlement ledger first."],
	"invalid_task": ["Проверьте параметры поручения и выберите доступную цель.", "Check the assignment and choose an available target."],
	"needs_warehouse": ["Постройте склад.", "Build a warehouse first."],
	"near_warehouse": ["Подойдите к своему хранилищу.", "Move closer to your storage."],
	"nothing_moved": ["Ресурсы закончились или нет места.", "No resources available or storage is full."],
	"tired": ["Не хватает выносливости.", "Not enough stamina."],
	"miss": ["Промах.", "Miss."],
	"hit": ["Противник ранен.", "Your opponent is wounded."],
	"blocked": ["Противник ослабил удар блоком.", "Your opponent blocked most of the damage."],
	"defeated": ["Противник повержен.", "Your opponent has fallen."],
	"animal_hit": ["Животное ранено.", "The animal is wounded."],
	"animal_killed": ["Животное добыто. Подберите припасы с земли.", "Animal hunted. Pick up its drops."],
	"bandit_hit": ["Бандит ранен.", "The bandit is wounded."],
	"bandit_defeated": ["Бандит повержен.", "The bandit has fallen."],
	"no_path": ["К участку нет прохода.", "No path leads to that tile."],
	"ordered": ["Приказ принят.", "Order received."],
	"invalid_slot": ["Выберите ячейку с предметом.", "Select a slot containing an item."],
	"invalid_amount": ["Укажите допустимое количество.", "Enter a valid amount."],
	"bag_full": ["В сумке не хватает свободных ячеек или места в стопках этого предмета.", "There is not enough room in empty slots or stacks of this item."],
	"ground_full": ["Здесь слишком много предметов. Подберите часть и попробуйте снова.", "Too many items on the ground. Pick some up and try again."],
	"drop_missing": ["Предмет уже подобрали.", "The item has already been picked up."],
	"tool_required": ["Выберите лопату на панели быстрого доступа.", "Select the shovel on the hotbar."],
	"already_dug": ["Здесь уже копали. Выберите другую клетку.", "This tile has been dug. Try another one."],
	"dig_site": ["Встаньте на место залежи глины.", "Stand on a clay deposit to use the shovel."],
	"split": ["Стопка разделена.", "Stack split."],
	"moved": ["Предмет перемещён.", "Item moved."],
	"dropped": ["На землю выброшено: %s.", "Dropped: %s."],
	"picked_up": ["Подобрано: %s.", "Picked up: %s."],
	"crafted": ["Создано: %s.", "Crafted: %s."],
	"dug": ["Выкопано камня: %s.", "Stone dug up: %s."],
	"wood": ["Древесина +%s", "Wood +%s"],
	"stone": ["Камень +%s", "Stone +%s"],
	"harvested": ["%s +%s", "%s +%s"],
	"station_required": ["Подойдите к готовой мастерской и откройте её рецепты.", "Approach the completed workstation and open its recipes."],
	"prerequisite": ["Сначала достройте нужное здание.", "Complete the required building first."],
	"crop_occupied": ["Грядка уже занята.", "The garden plot is already planted."],
	"no_crop": ["На грядке пока ничего нет.", "Nothing is planted here."],
	"crop_growing": ["Растение ещё не созрело.", "The crop is still growing."],
	"planted": ["На грядке растёт %s.", "%s planted in the garden."],
	"harvested_crop": ["На грядке собрано %s ×%s.", "%s ×%s harvested from the garden."],
	"healthy": ["Здоровье уже полное.", "Your health is already full."],
	"healed": ["Восстановлено здоровья: %s.", "Health restored: %s."],
	"stored": ["На склад перемещено %s ед.", "Stored %s items."],
	"withdrawn": ["Со склада получено %s ед.", "Withdrew %s items."],
	"out_of_bounds": ["Площадка выходит за границу мира.", "The footprint extends beyond the world."],
	"overlap_building": ["Площадка пересекает постройку или стройплощадку.", "The footprint overlaps a building or construction site."],
	"blocked_entrance": ["Оставьте свободный проход ко входу.", "Leave a walkable route to the entrance."],
	"resource_occupied": ["Сначала соберите ресурс на площадке.", "Harvest the resource in the footprint first."],
	"working": ["Работаете над постройкой. Оставайтесь у входа.", "Working on the building. Stay by the entrance."],
	"work_stopped": ["Работа остановлена.", "Work stopped."],
	"work_started": ["Работаете над постройкой. Оставайтесь у входа.", "Working on the building. Stay by the entrance."],
	"repairing": ["Ремонт начат. Оставайтесь у входа.", "Repair started. Stay by the entrance."],
	"job_assigned": ["Профессия жителя изменена.", "Resident profession assigned."],
	"healthy_building": ["Постройка в хорошем состоянии.", "This building is in good condition."],
	"near_entrance": ["Подойдите ко входу постройки.", "Approach the building entrance."],
	"building_incomplete": ["Сначала завершите стройку.", "Complete the building first."],
	"rested": ["Отдых восстановил силы.", "Rest replenished your stamina."],
	"home_rest": ["Вы отдохнули и закрепили личную кровать.", "You rested and claimed this bed."],
	"warmed": ["Вы согрелись.", "You warmed up."],
	"water_drawn": ["Набрано воды ×%s.", "Water collected ×%s."],
	"washed": ["Гигиена восстановлена.", "Hygiene restored."],
	"watch_started": ["Пост охраны активирован.", "Guard post activated."],
	"feast_served": ["Угощение подняло настроение жителей.", "The meal raised resident morale."],
	"blessed": ["Мораль жителей повысилась.", "Resident morale improved."],
	"sanitized": ["Санитарное состояние деревни улучшилось.", "Village sanitation improved."],
	"pen_fed": ["Животные накормлены ×%s.", "Animals fed ×%s."],
	"eggs_collected": ["Собрано яиц ×%s.", "Eggs collected ×%s."],
	"pen_empty": ["Накормите животных семенами.", "Feed the animals with seeds."],
	"pen_wait": ["Животные ещё не дали яйца.", "The animals have not laid eggs yet."],
	"pen_collect_first": ["Сначала соберите яйца.", "Collect the eggs first."],
	"sign_marked": ["Отметка появилась на карте.", "The marker is now shown on the map."],
	"sign_cleared": ["Отметка убрана с карты.", "The marker was hidden from the map."],
	"service_busy": ["Этой постройкой можно будет воспользоваться позже.", "This building will be available again later."],
	"meal_eaten": ["Еда восстановила силы.", "The meal restored stamina."],
}

var session: Node
var options: Dictionary
var language := "ru"
var own_id := ""
var frame := {}
var world: RefCounted
var view: Node3D
var hud: Control
var inventory_view: Control
var chest_view: Control
var resident_book: Control
var resident_zone_selecting := false
var strategy_before_zone := false
var layer: CanvasLayer
var menu: Control
var camera_anchor := Vector2.ZERO
var strategy := false
var panel := ""
var selected_build := ""
var build_turns := 0
var selected_worker := ""
var active_building := ""
var active_storage_id := ""
var observed_raid_id := ""
var observed_raid_state := ""
var pointer_position := Vector2.INF
var preview_cell := Vector2i(1000000, 1000000)
var preview_kind := ""
var preview_turns := -1
var preview_code := ""
var frame_serial := 0
var preview_serial := -1
var move_time := 0.0
var joining := false
var connecting_after_bind_failure := false
var join_timeout: Timer
var steam: Node
var prefer_steam := false
var steam_pending_invite := 0
var settings: Node
var settings_view: Control
var pause_view: Control
var audio: Node
var overlay: CanvasLayer
var fps_label: Label
var fps_elapsed := 0.0
var camera_multiplier := 1.0
var quitting := false
var starter_hint_active := true
var profiles := Profiles.new()
var after_character: Callable
var retry_guest: Callable
var guest_needs_character := false
var pending_host := {}
var pending_steam_world := {}
var discovery_active := false

func bind(network: Node, params: Dictionary) -> void:
	session = network
	options = params

func _ready() -> void:
	settings = Settings.new()
	add_child(settings)
	settings.load_settings()
	language = str(options.get("lang", settings.values.language))
	if language not in ["ru", "en"]:
		language = settings.values.language
	session.welcomed.connect(_welcomed)
	session.snapshot_received.connect(_snapshot)
	session.feedback.connect(_feedback)
	session.disconnected.connect(_disconnected)
	session.servers_changed.connect(_discovered_servers)
	join_timeout = Timer.new()
	join_timeout.one_shot = true
	join_timeout.wait_time = 10.0
	join_timeout.timeout.connect(func() -> void:
		if joining:
			session.close()
			_disconnected("steam_timeout" if prefer_steam else "unreachable")
	)
	add_child(join_timeout)
	layer = CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	_build_overlays()
	audio = GameAudio.new()
	add_child(audio)
	get_tree().auto_accept_quit = false
	get_tree().root.close_requested.connect(_quit_client)
	settings.changed.connect(_settings_changed)
	_sync_preferences()
	steam = SteamLobby.new()
	add_child(steam)
	steam.transport_ready.connect(_steam_transport)
	steam.operation_failed.connect(_disconnected)
	steam.invited.connect(_accept_invite)
	var configured_id: int = ProjectSettings.get_setting("crown/steam/app_id", 0)
	var cli_id := str(options.get("steam-app-id", configured_id))
	steam.initialize(cli_id.to_int() if cli_id.is_valid_int() else 0)
	show_menu()
	var arguments := OS.get_cmdline_args()
	arguments.append_array(OS.get_cmdline_user_args())
	var invite_id: int = steam.startup_invite(arguments)
	if invite_id > 0 and steam.available:
		_accept_invite(invite_id)
		return
	var local := options.has("local")
	if local or options.has("connect"):
		start_join(str(options.get("address", "127.0.0.1")), int(options.get("port", session.default_port())),
			str(options.get("name", loc("Выживший", "Survivor"))), str(options.get("profile", "default")), local)

func _build_overlays() -> void:
	overlay = CanvasLayer.new()
	overlay.layer = 10
	add_child(overlay)
	pause_view = PauseMenu.new()
	overlay.add_child(pause_view)
	pause_view.setup(language)
	pause_view.action_requested.connect(_pause_action)
	settings_view = SettingsMenu.new()
	overlay.add_child(settings_view)
	settings_view.setup(settings)
	settings_view.set_language(language)
	settings_view.closed.connect(func() -> void:
		get_viewport().gui_release_focus()
		audio.play_cue("ui")
	)
	fps_label = LaunchMenu.label("", 15, Color("#e9dbbb"))
	overlay.add_child(fps_label)
	fps_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	fps_label.offset_left = -72.0
	fps_label.offset_top = 80.0
	fps_label.offset_right = 72.0
	fps_label.offset_bottom = 105.0
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps_label.add_theme_color_override("font_outline_color", Color("#111711"))
	fps_label.add_theme_constant_override("outline_size", 5)

func _sync_preferences() -> void:
	var prefs: Dictionary = settings.values
	get_window().title = loc("Crown of Ashes — 3D версия", "Crown of Ashes — 3D Edition")
	camera_multiplier = float(prefs.camera_speed) / 100.0
	fps_label.visible = prefs.show_fps
	fps_label.text = "%d FPS" % Engine.get_frames_per_second() if prefs.show_fps else ""
	set_process(prefs.show_fps)
	var key_labels := _key_labels(prefs.keys)
	if is_instance_valid(hud):
		hud.set_bindings(key_labels)
		inventory_view.set_bindings(key_labels)
		_update_starter_hint()
	if is_instance_valid(view):
		view.set_display_preferences(prefs.effects, prefs.reduce_motion, key_labels.interact)

func _settings_changed(prefs: Dictionary) -> void:
	var next_language: String = prefs.language
	if next_language != language:
		language = next_language
		pause_view.set_language(language)
		if is_instance_valid(menu):
			menu.set_language(language)
		if is_instance_valid(view):
			view.set_language(language)
			_build_hud()
	_sync_preferences()

func _process(delta: float) -> void:
	fps_elapsed += delta
	if fps_elapsed >= 0.35:
		fps_elapsed = 0.0
		fps_label.text = "%d FPS" % Engine.get_frames_per_second()

func _key_labels(keys: Dictionary) -> Dictionary:
	var labels := {}
	for action in keys:
		labels[action] = OS.get_keycode_string(int(keys[action]))
	return labels

func show_menu(reason := "") -> void:
	pause_view.hide()
	if settings_view.visible:
		settings_view.dismiss()
	audio.set_in_world(false)
	if is_instance_valid(view):
		remove_child(view)
		view.queue_free()
		view = null
	if is_instance_valid(hud):
		layer.remove_child(hud)
		hud.queue_free()
		hud = null
		inventory_view = null
		chest_view = null
		resident_book = null
	if not is_instance_valid(menu):
		menu = LaunchMenu.new()
		menu.setup(language)
		layer.add_child(menu)
		menu.character_requested.connect(_open_game_mode)
		menu.character_edit_requested.connect(_edit_character)
		menu.character_confirmed.connect(_character_confirmed)
		menu.world_requested.connect(_world_requested)
		menu.world_delete_requested.connect(_delete_world)
		menu.continue_requested.connect(_show_saved_worlds)
		menu.server_requested.connect(_reserve_server)
		menu.server_confirmed.connect(_confirm_server)
		menu.server_cancelled.connect(_cancel_server)
		menu.network_join_requested.connect(_join_from_creator)
		menu.discovery_requested.connect(_refresh_discovery)
		menu.page_changed.connect(_menu_page_changed)
		menu.steam_host_selected.connect(_steam_host_from_creator)
		menu.steam_join_selected.connect(_steam_join_from_creator)
		menu.language_changed.connect(change_language)
		menu.settings_requested.connect(_open_settings)
		menu.exit_requested.connect(_quit_client)
	menu.set_steam_available(steam.available, steam.availability_reason)
	menu.set_continue_available(not profiles.list_worlds("continue").is_empty())
	menu.show_title_screen()
	menu.set_status(reason, false)
	frame = {}
	own_id = ""
	panel = ""
	selected_build = ""
	selected_worker = ""
	resident_zone_selecting = false
	active_building = ""
	active_storage_id = ""
	observed_raid_id = ""
	observed_raid_state = ""
	preview_kind = ""
	strategy = false
	starter_hint_active = true
	if steam_pending_invite > 0 and reason.is_empty():
		_open_game_mode("network")

func _open_game_mode(mode: String) -> void:
	if joining:
		return
	if mode == "solo":
		stop_discovery()
		menu.show_worlds("solo", profiles.list_worlds("solo"))
	elif mode == "network":
		_show_network_setup()
		if steam_pending_invite > 0:
			menu.show_steam_panel()
			menu.set_lobby_id(str(steam_pending_invite))

func _edit_character(mode: String, next_action: Callable = Callable()) -> void:
	if joining or mode not in ["solo", "network"]:
		return
	stop_discovery()
	after_character = next_action
	menu.show_character_editor(mode, profiles.preferred_character(mode))

func _character_confirmed(mode: String, values: Dictionary) -> void:
	var chosen := Profiles.profile(values)
	if chosen.is_empty():
		menu.set_status(message("bad_profile"), false)
		return
	if not profiles.remember_draft(mode, chosen):
		menu.set_status(message("profile_write_failed"), false)
		return
	var next_action := after_character
	after_character = Callable()
	menu.return_from_character()
	if next_action.is_valid():
		next_action.call()

func _show_saved_worlds() -> void:
	stop_discovery()
	menu.show_worlds("continue", profiles.list_worlds("continue"))

func _delete_world(id: String) -> void:
	if joining or not pending_host.is_empty():
		return
	var result := profiles.delete_world(id)
	if result != OK:
		menu.set_status(loc("Не удалось удалить мир.", "Could not delete the world."), false)
		return
	menu.set_continue_available(not profiles.list_worlds("continue").is_empty())
	if menu.page == "network":
		menu.worlds = profiles.list_worlds("continue")
		_show_network_setup()
	else:
		menu.show_worlds(menu.world_mode, profiles.list_worlds(menu.world_mode))
	menu.set_status(loc("Мир удалён из списка.", "The world was removed from the saved list."), false)

func _world_requested(mode: String, id: String, title: String) -> void:
	if joining:
		return
	var record := {}
	if id.is_empty():
		if mode != "solo":
			return
		var character := profiles.preferred_character(mode)
		if character.is_empty():
			_edit_character(mode, _world_requested.bind(mode, id, title))
			return
		record = profiles.make_world("solo", title.strip_edges().left(48), character)
	else:
		record = profiles.saved_world(id)
		if record.is_empty():
			menu.set_status(message("world_missing"), false)
			return
	if record.mode == "network":
		_show_network_setup(id)
		return
	prefer_steam = false
	var details := Profiles.login_details(record.character, record.token)
	var error_text: String = session.host_solo(details.name, details.token, details.appearance,
		Profiles.world_path(record), int(record.seed))
	if not error_text.is_empty():
		menu.set_status(message(error_text), false)
		return
	if id.is_empty() and not save_new_world(record):
		session.close(false)
		return
	joining = true
	menu.set_status(loc("Открываем мир…", "Opening the world…"), true)

func _show_network_setup(selected_id := "") -> void:
	menu.show_network_setup(profiles.list_worlds("network"), session.local_ipv4_addresses(), session.default_port(), selected_id)

func _menu_page_changed(page: String) -> void:
	if page == "network" and not joining:
		_refresh_discovery()
	else:
		stop_discovery()

func _refresh_discovery() -> void:
	stop_discovery()
	discovery_active = true
	session.start_discovery()

func stop_discovery() -> void:
	if discovery_active:
		discovery_active = false
		session.stop_discovery()

func _discovered_servers(rows: Array) -> void:
	if is_instance_valid(menu) and menu.page == "network":
		menu.set_discovered_servers(rows)

func _reserve_server(title: String, bind_ip: String, port: int, id: String) -> void:
	if joining or not pending_host.is_empty():
		return
	var character := profiles.preferred_character("network")
	if id.is_empty() and character.is_empty():
		_edit_character("network", _reserve_server.bind(title, bind_ip, port, id))
		return
	var record := profiles.make_world("network", title.strip_edges(), character) if id.is_empty() else profiles.saved_world(id)
	if record.is_empty() or record.mode != "network":
		menu.set_status(message("world_missing"), false)
		return
	record.title = title.strip_edges()
	record.bind_ip = bind_ip
	record.port = port
	var details := Profiles.login_details(record.character, record.token)
	prefer_steam = false
	stop_discovery()
	var error_text: String = session.host_named(record.title, bind_ip, port, details.name, details.token, details.appearance,
		Profiles.world_path(record), int(record.seed))
	if not error_text.is_empty():
		menu.set_status(message(error_text), false)
		_refresh_discovery()
		return
	pending_host = record
	var hosted: Dictionary = session.hosted_server
	menu.show_server_confirmation(hosted.name, "%s:%d" % [hosted.address, hosted.port])

func _confirm_server() -> void:
	if pending_host.is_empty() or joining:
		return
	if not save_new_world(pending_host):
		return
	if not session.confirm_host_start():
		_cancel_server()
		menu.set_status(message("unreachable"), false)
		return
	pending_host = {}
	joining = true
	menu.set_status(loc("Открываем сетевой мир…", "Opening the multiplayer world…"), true)

func _cancel_server() -> void:
	if not pending_host.is_empty():
		session.close(false)
	pending_host = {}
	joining = false
	_refresh_discovery()

func save_new_world(record: Dictionary) -> bool:
	if session.simulation.save() != OK:
		menu.set_status(message("local_save_error"), false)
		return false
	if not profiles.remember_world(record):
		menu.set_status(message("profile_write_failed"), false)
		return false
	return true

func _join_from_creator(address: String, port: int) -> void:
	if joining:
		return
	address = address.strip_edges()
	if address.is_empty() or port < 1 or port > 65535:
		menu.set_status(message("unreachable"), false)
		return
	prefer_steam = false
	retry_guest = _join_from_creator.bind(address, port)
	guest_needs_character = false
	joining = true
	stop_discovery()
	var details := _guest_handshake_details()
	var result: Error = session.connect_to(address, port, details.name, details.token, details.appearance, _guest_profile)
	if result != OK:
		_disconnected("unreachable")
		return
	menu.set_status(loc("Подключение к миру…", "Connecting to the world…"), true)
	join_timeout.start(10.0)

func _guest_profile(id: String, title: String) -> Dictionary:
	var saved := profiles.saved_guest(id)
	if not saved.is_empty():
		return saved
	var character := profiles.preferred_character("network")
	guest_needs_character = character.is_empty()
	return profiles.guest_for(id, title, character)

func _guest_handshake_details() -> Dictionary:
	# The server's world ID selects the actual profile before the login RPC.
	var character := profiles.preferred_character("network")
	if character.is_empty():
		character = Profiles.profile({"name": loc("Выживший", "Survivor")})
	return Profiles.login_details(character, Profiles.new_token())

func change_language(value: String) -> void:
	var prefs: Dictionary = settings.values.duplicate(true)
	prefs.language = value
	settings.apply(prefs, false)
	settings_view.set_language(language)

func profile_token(label: String) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://profiles"))
	var path := "user://profiles/%s.key" % label.to_lower().sha256_text().substr(0, 32)
	if FileAccess.file_exists(path):
		var previous := FileAccess.get_file_as_string(path).strip_edges()
		if previous.length() == 48:
			return previous
	var key := Crypto.new().generate_random_bytes(24).hex_encode()
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(key)
	file.close()
	return key

func start_join(address: String, port: int, display_name: String, profile: String, host: bool) -> void:
	if joining:
		return
	display_name = Profiles.clean_name(display_name)
	if display_name.is_empty():
		menu.set_status(message("bad_profile"), false)
		return
	if port <= 0 or port > 65535 or (not host and address.strip_edges().is_empty()) or profile.strip_edges().is_empty():
		menu.set_status(loc("Проверьте адрес, UDP-порт и профиль.", "Check the address, UDP port and profile."), false)
		return
	prefer_steam = false
	var key := profile_token(profile.strip_edges())
	if key.is_empty():
		menu.set_status(loc("Не удалось записать профиль.", "Could not write the profile."), false)
		return
	joining = true
	connecting_after_bind_failure = false
	if host:
		menu.set_status(loc("Открываем локальный мир…", "Opening the local world…"), true)
		var problem: String = session.host_local(port, display_name.strip_edges(), key)
		if problem.is_empty():
			return
		if problem != "local_port_in_use":
			_disconnected(problem)
			return
		# A dedicated instance on the same port may already be hosting this world.
		connecting_after_bind_failure = true
		address = "127.0.0.1"
	menu.set_status(loc("Подключение к миру…", "Connecting to the world…"), true)
	var result: Error = session.connect_to(address.strip_edges(), port, display_name.strip_edges(), key)
	if result != OK:
		_disconnected("unreachable")
		return
	join_timeout.start(5.0 if connecting_after_bind_failure else 10.0)

func _steam_host_from_creator(id: String, title: String) -> void:
	var character := profiles.preferred_character("network")
	if id.is_empty() and character.is_empty():
		_edit_character("network", _steam_host_from_creator.bind(id, title))
		return
	var record := profiles.make_world("network", title, character) if id.is_empty() else profiles.saved_world(id)
	if record.is_empty() or record.mode != "network":
		menu.set_status(message("world_missing"), false)
		return
	if not _begin_steam():
		return
	record.title = title
	pending_steam_world = record
	if not steam.request_host():
		_disconnected("steam_busy")

func _steam_join_from_creator(lobby: String) -> void:
	var id := SteamLobby.parse_lobby_id(lobby)
	if id <= 0:
		menu.set_status(message("steam_bad_lobby"), false)
		return
	if not _begin_steam():
		return
	retry_guest = _steam_join_from_creator.bind(lobby)
	guest_needs_character = false
	steam_pending_invite = 0
	if not steam.request_join(id):
		_disconnected("steam_busy")

func _begin_steam() -> bool:
	if joining or not steam.available:
		return false
	stop_discovery()
	prefer_steam = true
	joining = true
	menu.set_status(loc("Подключение к лобби Steam…", "Connecting to the Steam lobby…"), true)
	join_timeout.start(18.0)
	return true

func _steam_transport(peer: MultiplayerPeer, hosting: bool, _owner_id: int) -> void:
	if not joining or not prefer_steam:
		peer.close()
		steam.leave()
		return
	if hosting:
		var record := pending_steam_world
		pending_steam_world = {}
		if record.is_empty():
			peer.close()
			_disconnected("steam_transport_failed")
			return
		var details := Profiles.login_details(record.character, record.token)
		var error_text: String = session.host_with_peer(peer, int(record.seed), Profiles.world_path(record), details.name,
			details.token, Callable(steam, "member_identity"), details.appearance)
		if not error_text.is_empty():
			peer.close()
			_disconnected("steam_transport_failed")
			return
		if not save_new_world(record) or not steam.publish_host():
			session.close()
			_disconnected("steam_transport_failed")
	else:
		var details := _guest_handshake_details()
		var result: Error = session.join_with_peer(peer, details.name, details.token, details.appearance, _guest_profile)
		if result != OK:
			peer.close()
			_disconnected("steam_transport_failed")

func _accept_invite(id: int) -> void:
	steam_pending_invite = id
	if is_instance_valid(menu) and not joining and pending_host.is_empty():
		if menu.page != "network":
			_open_game_mode("network")
		menu.show_steam_panel()
		menu.set_lobby_id(str(id))
		menu.set_status(loc("Приглашение Steam получено. Подключитесь к лобби.", "Steam invite received. Join the lobby to play."), false)
	elif is_instance_valid(hud):
		hud.notify(loc("Приглашение Steam получено. Оно доступно в главном меню.", "Steam invite received. Open the main menu to join."))

func _invite_friends() -> void:
	if steam.lobby_id > 0 and not steam.invite_friends():
		hud.notify(loc("Оверлей Steam недоступен. Отправьте другу ID лобби.", "Steam Overlay is unavailable. Share the lobby ID instead."))

func _copy_lobby() -> void:
	if steam.lobby_id > 0:
		DisplayServer.clipboard_set(str(steam.lobby_id))
		hud.notify(loc("ID лобби скопирован.", "Lobby ID copied."))

func _exit_tree() -> void:
	if is_instance_valid(session) and session.is_inside_tree() and session.server_mode:
		session.close()

func _welcomed(id: String, seed: int) -> void:
	join_timeout.stop()
	stop_discovery()
	joining = false
	retry_guest = Callable()
	guest_needs_character = false
	connecting_after_bind_failure = false
	own_id = id
	world = World.new(seed, int(session.world_layout))
	if is_instance_valid(menu):
		layer.remove_child(menu)
		menu.queue_free()
		menu = null
	view = WorldScene.instantiate() as Node3D
	add_child(view)
	view.setup(world, language, not session.multiplayer.multiplayer_peer is OfflineMultiplayerPeer)
	audio.set_in_world(true)
	_build_hud()
	_sync_preferences()

func _build_hud() -> void:
	if is_instance_valid(hud):
		layer.remove_child(hud)
		hud.queue_free()
	var hud_script: Script = load("res://scripts/game_ui.gd")
	hud = Control.new()
	hud.set_script(hud_script)
	layer.add_child(hud)
	hud.setup(language)
	hud.set_steam_lobby(steam.lobby_id > 0)
	hud.ui_action.connect(_ui_action)
	inventory_view = InventoryUI.new()
	hud.add_child(inventory_view)
	inventory_view.setup(language)
	inventory_view.action_requested.connect(_inventory_action)
	inventory_view.inventory_closed.connect(func() -> void:
		if panel == "inventory":
			toggle_panel("")
	)
	chest_view = ChestUI.new()
	hud.add_child(chest_view)
	chest_view.setup(language)
	chest_view.transfer_requested.connect(_stock_move)
	chest_view.closed.connect(func() -> void:
		if panel == "storage":
			toggle_panel(""))
	resident_book = ResidentBookUI.new()
	hud.add_child(resident_book)
	resident_book.setup(language)
	resident_book.action_requested.connect(_resident_action)
	resident_book.close_requested.connect(func() -> void: toggle_panel(""))
	resident_book.zone_requested.connect(_start_resident_zone)
	if not frame.is_empty():
		hud.refresh(frame, own_id, strategy)
		hud.set_map(world, frame, own_id, view.fog)
		inventory_view.refresh(frame, own_id)
		hud.show_panel(panel)
		inventory_view.show_inventory(panel == "inventory")
		if panel == "storage":
			_refresh_storage()
			chest_view.visible = panel == "storage"
		if panel == "resident_book" and not resident_zone_selecting:
			_refresh_resident_book()
			resident_book.show()

func _snapshot(next: Dictionary) -> void:
	if own_id.is_empty() or not next.get("players", {}).has(own_id):
		return
	var initial := frame.is_empty()
	var previous_respawns := int(player_record().get("respawns", 0))
	var previous_health := float(player_record().get("health", 100))
	frame = next
	frame_serial += 1
	if not initial and float(player_record().get("health", 100)) < previous_health:
		audio.play_cue("hit")
	if initial or int(player_record().get("respawns", 0)) > previous_respawns:
		camera_anchor = player_position()
		view.snap_focus(camera_anchor)
		if not initial:
			hud.notify(loc("Вы возродились. Часть инвентаря потеряна.", "You respawned and lost part of your inventory."))
	view.set_snapshot(frame, own_id)
	audio.observe_world_sounds(frame.get("sound_events", []), player_position(), initial)
	hud.refresh(frame, own_id, strategy)
	_observe_raid(frame.get("raid", {}))
	hud.set_map(world, frame, own_id, view.fog)
	inventory_view.refresh(frame, own_id)
	if not active_building.is_empty() and panel == "building_use":
		_refresh_building_use()
	if panel == "storage":
		_refresh_storage()
	if panel == "resident_book":
		if _book_available():
			_refresh_resident_book()
		else:
			toggle_panel("")
	_update_starter_hint()
	_update_interaction_hint()

func _observe_raid(raid: Dictionary) -> void:
	var id := str(raid.get("id", ""))
	var state := str(raid.get("state", ""))
	if id.is_empty() or (id == observed_raid_id and state == observed_raid_state):
		return
	if state == "active":
		hud.notify(loc("Бандиты нападают на поселение!", "Bandits are attacking the settlement!"))
	elif state == "completed" and id == observed_raid_id:
		hud.notify(loc("Набег отражён", "Raid repelled"))
	observed_raid_id = id
	observed_raid_state = state

func _update_starter_hint() -> void:
	if resident_zone_selecting:
		hud.set_starter_hint(loc("ЛКМ — выбрать центр рабочей зоны · ПКМ или Esc — назад", "LMB — choose the work zone center · RMB or Esc — back"))
		return
	if not starter_hint_active or frame.is_empty():
		hud.set_starter_hint("")
		return
	var materials: Dictionary = frame.get("inventory", {})
	var bag: Array = frame.get("bag", [])
	var interact_key := OS.get_keycode_string(settings.key("interact"))
	var inventory_key := OS.get_keycode_string(settings.key("inventory"))
	if not frame.get("own_settlement", {}).is_empty() or bag.any(func(slot: Dictionary) -> bool: return slot.get("item") in ["pickaxe", "iron_pickaxe"]):
		starter_hint_active = false
		hud.set_starter_hint("")
		if int(frame.get("population", 0)) == 0 and not frame.get("camps", {}).is_empty():
			var map_key := OS.get_keycode_string(settings.key("map"))
			hud.notify(loc("Исследуйте окрестности. Разведанные лагеря с пленными отмечаются на карте (%s).",
				"Explore nearby. Discovered prisoner camps appear on the map (%s).") % map_key)
		return
	if Pack.can_craft(bag, "pickaxe"):
		hud.set_starter_hint(loc("Сделайте кирку в инвентаре (%s). Ударьте по залежи ЛКМ или %s.", "Craft a pickaxe in the inventory (%s). Strike a deposit with LMB or %s.") % [inventory_key, interact_key])
		return
	if int(materials.get("wood", 0)) >= int(Pack.RECIPES.pickaxe.wood):
		hud.set_starter_hint(loc("Подберите камни на стартовой поляне (%s), чтобы сделать кирку.", "Pick up loose stones in the starting clearing (%s) to craft a pickaxe.") % interact_key)
		return
	if int(materials.get("log", 0)) > 0:
		hud.set_starter_hint(loc("Для кирки распилите бревно на древесину в инвентаре (%s).", "Saw a log into timber in the inventory (%s) to make a pickaxe.") % inventory_key)
		return
	var nearby_drop: Dictionary = frame.get("drops", {}).get(view.get_nearby_drop_id(), {})
	if nearby_drop.get("item") == "log":
		hud.set_starter_hint(loc("%s — подобрать бревно рядом с упавшим деревом", "%s — pick up a log near the fallen tree") % interact_key)
		return
	if equipped_item() == "axe":
		hud.set_starter_hint(loc("Подойдите к дереву. Рубите его ЛКМ или клавишей %s", "Move close to a tree. Chop it with LMB or %s") % interact_key)
		return
	for index in bag.size():
		if bag[index].get("item", "") != "axe":
			continue
		if index < Pack.HOTBAR_COUNT:
			var hotbar_key := OS.get_keycode_string(settings.key("hotbar_%d" % (index + 1)))
			hud.set_starter_hint(loc("%s — взять топор в руки", "%s — equip the axe") % hotbar_key)
		else:
			hud.set_starter_hint(loc("%s — открыть инвентарь и перенести топор на нижнюю панель", "%s — open the inventory and move the axe to the hotbar") % inventory_key)
		return
	if Pack.can_craft(bag, "axe"):
		hud.set_starter_hint(loc("%s — открыть инвентарь и создать каменный топор", "%s — open the inventory and craft a stone axe") % inventory_key)
	else:
		hud.set_starter_hint(loc("Подойдите к веткам и камням. %s — подобрать", "Move close to branches and stones. %s — pick up") % interact_key)

func _disconnected(reason: String) -> void:
	pending_steam_world = {}
	if connecting_after_bind_failure:
		if reason == "unreachable":
			reason = "local_port_in_use"
		elif reason == "version":
			reason = "local_old_server"
		connecting_after_bind_failure = false
	if prefer_steam:
		steam.leave()
	join_timeout.stop()
	joining = false
	var create_guest := guest_needs_character and reason == "bad_profile"
	guest_needs_character = false
	var reconnect := retry_guest
	retry_guest = Callable()
	if is_instance_valid(menu):
		if create_guest and reconnect.is_valid():
			_edit_character("network", reconnect)
			return
		menu.set_status(message(reason), false)
		if menu.page == "network":
			_refresh_discovery()
	else:
		show_menu(message(reason))

func _feedback(code: String) -> void:
	if joining and code in ["version", "bad_profile", "already_online", "steam_membership", "host_not_ready"]:
		session.close()
		_disconnected(code)
	elif is_instance_valid(hud):
		var text := message(code)
		if panel == "storage":
			chest_view.set_message(text)
		else:
			hud.notify(text)
		if panel == "resident_book" and is_instance_valid(resident_book):
			resident_book.show_message(text)
		if code == "placed" and not selected_build.is_empty():
			clear_build()
		var action := code.get_slice(":", 0)
		var cue: String = {
			"wood": "gather", "stone": "gather", "dug": "gather", "crafted": "craft",
			"harvested": "gather", "harvested_crop": "gather", "planted": "ui", "healed": "ui",
			"dropped": "drop", "picked_up": "pickup", "hit": "hit", "blocked": "hit",
			"defeated": "hit", "placed": "build", "founded": "build", "fence_upgrade_started": "build", "gate_converted": "build",
			"animal_hit": "hit", "animal_killed": "hit",
			"bandit_hit": "hit", "bandit_defeated": "hit",
		}.get(action, "")
		if cue.is_empty() and not frame.has("sound_events"):
			cue = {"chopped": "wood-chop", "tree_felled": "tree-fall", "rock_hit": "stone-hit", "rock_broken": "stone-break"}.get(action, "")
		if not cue.is_empty():
			audio.play_cue(cue)

func _physics_process(delta: float) -> void:
	if frame.is_empty():
		return
	var blocked := _modal_open() or panel == "inventory" or (panel == "resident_book" and not resident_zone_selecting)
	var direction := Vector2.ZERO
	if not blocked and not get_viewport().gui_get_focus_owner() is LineEdit:
		direction = Vector2(
			float(_movement_held("move_right", KEY_RIGHT)) - float(_movement_held("move_left", KEY_LEFT)),
			float(_movement_held("move_down", KEY_DOWN)) - float(_movement_held("move_up", KEY_UP))
		)
	var map_direction: Vector2 = view.screen_direction_to_map(direction)
	var running := not blocked and _held("sprint")
	if strategy:
		camera_anchor += map_direction * delta * (12.0 if running else 8.0) * camera_multiplier
		camera_anchor = player_position() + (camera_anchor - player_position()).limit_length(18.0)
		view.set_focus(camera_anchor)
	else:
		camera_anchor = player_position()
		view.follow_player()
	move_time += delta
	if move_time >= 0.06:
		move_time = 0.0
		var blocking := not strategy and not blocked and selected_build.is_empty() and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		session.send_move(Vector2.ZERO if strategy else map_direction, running, blocking)
	if not selected_build.is_empty():
		var cell := cursor_cell()
		var reason := placement_code(cell)
		view.set_preview(cell, selected_build, reason.is_empty(), build_turns)
		var description := _placement_description(reason)
		hud.show_placement(selected_build, frame.get("available_materials", frame.get("inventory", {})), description, reason.is_empty())

func _held(action: String) -> bool:
	return Input.is_physical_key_pressed(settings.key(action))

func _movement_held(action: String, arrow: Key) -> bool:
	return _held(action) or (Input.is_physical_key_pressed(arrow) and arrow not in settings.values.get("keys", {}).values())

func _modal_open() -> bool:
	return settings_view.visible or pause_view.visible or panel == "storage"

func _open_settings() -> void:
	get_viewport().gui_release_focus()
	audio.play_cue("ui")
	settings_view.open()

func _pause_action(action: String) -> void:
	if action == "settings":
		_open_settings()
		return
	pause_view.hide()
	audio.play_cue("ui")
	if action == "desktop":
		_quit_client()
	elif action == "menu":
		session.close()
		steam.leave()
		show_menu()

func _quit_client() -> void:
	if quitting:
		return
	quitting = true
	session.close()
	steam.leave()
	audio.stop_playback()
	await get_tree().create_timer(0.1).timeout
	get_tree().quit()

func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		pointer_position = event.position
		return
	if not event is InputEventKey or not event.pressed or event.echo or frame.is_empty() or settings_view.visible:
		return
	if event.physical_keycode == KEY_ESCAPE:
		if pause_view.visible:
			_pause_action("resume")
		elif resident_zone_selecting:
			_finish_resident_zone()
		elif not selected_build.is_empty():
			clear_build()
		elif not panel.is_empty():
			toggle_panel("")
		else:
			get_viewport().gui_release_focus()
			pause_view.show()
			audio.play_cue("ui")
		get_viewport().set_input_as_handled()
	elif panel == "inventory" and not pause_view.visible and event.physical_keycode == settings.key("inventory"):
		toggle_panel("")
		get_viewport().set_input_as_handled()
	elif panel == "resident_book" and not pause_view.visible and event.physical_keycode in [settings.key("settlement"), settings.key("interact")]:
		if resident_zone_selecting:
			_finish_resident_zone()
		else:
			toggle_panel("")
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if frame.is_empty() or _modal_open():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if not _play_key(key):
			return
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and panel != "inventory" and (panel != "resident_book" or resident_zone_selecting):
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var factor := 1.0 / 0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.88
			view.zoom_by(factor)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			primary()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if resident_zone_selecting:
				_finish_resident_zone()
			elif not selected_build.is_empty():
				clear_build()
			elif strategy and not selected_worker.is_empty():
				session.send_action("order", [selected_worker, cursor_cell()])

func _play_key(code: int) -> bool:
	if panel in ["resident_book", "storage"]:
		return false
	if not selected_build.is_empty() and code == settings.key("rotate_build"):
		build_turns = (build_turns + 1) % 4
		return true
	for index in range(8):
		if code == settings.key("hotbar_%d" % (index + 1)):
			session.send_action("equip", [index])
			return true
	for screen in ["inventory", "build", "settlement", "map"]:
		if code == settings.key(screen):
			if screen == "settlement" and _book_available():
				_open_resident_book()
			else:
				toggle_panel(screen)
			return true
	if panel != "inventory" and code == settings.key("mode"):
		toggle_mode()
		return true
	if panel != "inventory" and code == settings.key("interact"):
		gather()
		return true
	if panel != "inventory" and code == settings.key("reset_camera"):
		camera_anchor = player_position()
		view.reset_zoom()
		view.snap_focus(camera_anchor)
		return true
	if code == settings.key("invite"):
		_invite_friends()
		return true
	return false

func primary() -> void:
	var cell := cursor_cell()
	if resident_zone_selecting:
		resident_book.set_zone(cell)
		_finish_resident_zone()
		return
	if not selected_build.is_empty():
		var reason := placement_code(cell)
		if not reason.is_empty():
			hud.notify(_placement_description(reason))
			return
		session.send_action("build", [selected_build, cell, build_turns])
		return
	var pointer := pointer_on_map()
	var fence_id: String = view.fence_at_point(pointer, own_id)
	if not fence_id.is_empty():
		_open_building_use(fence_id)
		return
	if not strategy:
		var bandit_id: String = view.bandit_at_point(pointer)
		var bandit: Dictionary = frame.get("bandits", {}).get(bandit_id, {})
		if not bandit.is_empty():
			_attack_target(bandit_id, bandit)
			return
	var building_id: String = view.building_at_point(pointer)
	if _direct_storage(frame.get("buildings", {}).get(building_id, {})):
		_open_storage(building_id)
		return
	if strategy:
		selected_worker = view.resident_at_point(pointer, own_id)
		view.set_selected(selected_worker)
		return
	var animal_id: String = view.animal_at_point(pointer)
	if not animal_id.is_empty():
		_attack_target(animal_id, frame.animals[animal_id])
		return
	var resource: Dictionary = view.resource_at_point(pointer)
	if not resource.is_empty():
		view.face_target(Vector2(resource.cell))
		session.send_action("mine" if resource.source in MINE_SOURCES else "gather", [resource.cell])
		return
	var direction := pointer - player_position()
	view.face_target(pointer)
	session.send_action("attack", [direction.normalized()])

func _attack_target(id: String, target: Dictionary) -> void:
	var direction := point(target) - player_position()
	if direction.is_zero_approx():
		direction = Vector2.DOWN
	view.face_target(point(target))
	session.send_action("attack", [direction.normalized(), id])

func gather() -> void:
	var target := _interaction_target()
	var id := str(target.get("id", ""))
	match target.action:
		"rescue", "pickup": session.send_action(target.action, [id])
		"book": _open_resident_book()
		"work": _manual_build(id)
		"storage": _open_storage(id)
		"building": _open_building_use(id)
		"resource":
			var cell: Vector2i = target.cell
			view.face_target(Vector2(cell))
			session.send_action("mine" if target.source in MINE_SOURCES else "gather", [cell])
		"feedback": hud.notify(message(target.code))

func _interaction_target() -> Dictionary:
	var captive_id: String = view.get_nearby_captive_id()
	var captive: Dictionary = frame.get("captives", {}).get(captive_id, {})
	if not captive.is_empty() and int(captive.get("remaining", 0)) == 0:
		return {"action": "rescue", "id": captive_id}
	var pointer := pointer_on_map()
	if _book_available() and Vector2i(pointer.round()) == frame.resident_book.get("altar"):
		return {"action": "book"}
	var pointed: String = view.building_at_point(pointer)
	if not pointed.is_empty() and _building_within_reach(pointed):
		var target: Dictionary = frame.buildings[pointed]
		if _building_needs_work(target):
			return {"action": "work", "id": pointed}
		if _direct_storage(target):
			return {"action": "storage", "id": pointed}
		if Placement.is_fence(str(target.get("type", ""))):
			return {"action": "building", "id": pointed}
	var building := _near_building(true)
	if not building.is_empty() and _interaction_distance_squared(frame.buildings[building]) <= 1.0:
		return {"action": "work", "id": building}
	var nearby: String = view.get_nearby_drop_id()
	if not nearby.is_empty():
		return {"action": "pickup", "id": nearby}
	if not building.is_empty():
		return {"action": "work", "id": building}
	if not hud.nearby_storage_id.is_empty():
		return {"action": "storage", "id": hud.nearby_storage_id}
	if _book_available():
		return {"action": "book"}
	if not pointed.is_empty() and _building_within_reach(pointed):
		return {"action": "building", "id": pointed}
	var resource := _near_resource(pointer)
	if not resource.is_empty():
		return resource
	building = _near_building()
	if not building.is_empty():
		return {"action": "building", "id": building}
	if not captive.is_empty():
		return {"action": "feedback", "code": "captive_guarded"}
	var held := equipped_item()
	if held in ["pickaxe", "iron_pickaxe"]:
		return {"action": "feedback", "code": "mine_control"}
	if held == "axe":
		return {"action": "feedback", "code": "no_tree_nearby"}
	return {"action": "feedback", "code": "nothing_to_pick_up"}

func _near_resource(pointer: Vector2) -> Dictionary:
	var origin := player_position()
	var held := equipped_item()
	var pointed: Dictionary = view.resource_at_point(pointer)
	if not pointed.is_empty() and origin.distance_squared_to(Vector2(pointed.cell)) <= RANGE_SQUARED \
			and _resource_tool_ready(pointed.source, held):
		return {"action": "resource", "cell": pointed.cell, "source": pointed.source}
	var cell := Vector2i(origin.round())
	var best := RANGE_SQUARED + 0.0001
	var target := {}
	for y in range(-2, 3):
		for x in range(-2, 3):
			var candidate := cell + Vector2i(x, y)
			var distance := Vector2(candidate).distance_squared_to(origin)
			if distance > RANGE_SQUARED or distance >= best:
				continue
			var source: String = world.resource_at(candidate)
			if not _resource_tool_ready(source, held):
				continue
			var key := "%d,%d" % [candidate.x, candidate.y]
			if int(frame.deposits.get(key, {}).get("left", 1)) <= 0:
				continue
			target = {"action": "resource", "cell": candidate, "source": source}
			best = distance
	return target

func _resource_tool_ready(source: String, held: String) -> bool:
	var rule: Dictionary = Resources.RULES.get(source, {})
	if rule.is_empty():
		return false
	var required: String = rule.tool
	return required.is_empty() or required == held or (required == "pickaxe" and held == "iron_pickaxe")

func _update_interaction_hint() -> void:
	var hint := ""
	if not frame.is_empty() and panel.is_empty() and not strategy and selected_build.is_empty() and not _modal_open():
		var target := _interaction_target()
		var key := OS.get_keycode_string(settings.key("interact"))
		match target.action:
			"work":
				var site: Dictionary = frame.buildings[target.id]
				var upgrading := not str(site.get("upgrade_to", "")).is_empty()
				var progress := float(site.get("upgrade_progress", 0.0)) if upgrading else float(site.progress)
				var verb := loc("Строить", "Build") if not upgrading else loc("Улучшить", "Upgrade")
				if frame.get("manual_work", "") == target.id:
					verb = loc("Остановить работу", "Stop work")
				hint = "%s · %s · %s %d%%" % [key, verb, hud.building_name(site.type), floori(progress)]
			"resource": hint = _resource_hint(target, key)
			"feedback": hint = _hover_hint()
			# Pickups and captives already display a prompt next to their sprites.
			"storage": hint = "%s · %s" % [key, loc("Открыть хранилище", "Open storage")]
			"book": hint = "%s · %s" % [key, loc("Открыть книгу поселения", "Open the settlement ledger")]
			"building": hint = "%s · %s" % [key, hud.building_name(frame.buildings[target.id].type)]
	hud.set_interaction_hint(hint)

func _resource_hint(target: Dictionary, key: String) -> String:
	var source: String = target.source
	var item: String = Resources.RULES[source].item
	var verb := loc("Собрать", "Gather")
	if source == "wood":
		verb = loc("Рубить дерево", "Chop tree")
	elif source in MINE_SOURCES:
		verb = loc("Добывать %s", "Mine %s") % InventoryUI.item_name(item, language).to_lower()
	else:
		verb = "%s · %s" % [verb, InventoryUI.item_name(item, language)]
	var cell: Vector2i = target.cell
	var deposit: Dictionary = frame.deposits.get("%d,%d" % [cell.x, cell.y], {})
	var hits := int(deposit.get("chop_hits_left", deposit.get("mine_hits_left", 0)))
	if hits > 0:
		verb += " · " + loc("Ударов осталось %d", "%d hits left") % hits
	return "%s · %s" % [key, verb]

func _hover_hint() -> String:
	var pointer := pointer_on_map()
	var site: Dictionary = frame.buildings.get(view.building_at_point(pointer), {})
	if site.get("owner") == own_id and _building_needs_work(site):
		return loc("Подойдите ко входу на стройплощадку", "Approach the construction site entrance")
	var resource: Dictionary = view.resource_at_point(pointer)
	if resource.is_empty():
		return _nearby_resident_hint()
	if player_position().distance_squared_to(Vector2(resource.cell)) > RANGE_SQUARED:
		return loc("Подойдите ближе к ресурсу", "Move closer to the resource")
	var tool: String = Resources.RULES[resource.source].tool
	if not tool.is_empty() and not _resource_tool_ready(resource.source, equipped_item()):
		return loc("Возьмите инструмент · %s", "Equip a tool · %s") % InventoryUI.item_name(tool, language)
	return ""

func _nearby_resident_hint() -> String:
	var origin := player_position()
	var nearest := 1.5 * 1.5
	var resident := {}
	for npc: Dictionary in frame.npcs.values():
		var distance := origin.distance_squared_to(point(npc))
		if distance < nearest:
			nearest = distance
			resident = npc
	if resident.is_empty():
		return ""
	var state: String = resident.get("job_status", resident.get("state", "idle"))
	var lines: Array = ResidentBookUI.STATUS.get(state, ResidentBookUI.STATUS.idle)
	var name := str(resident.get("name", loc("Житель", "Resident")))
	return "%s · %s" % [name, loc(lines[0], lines[1])]

func equipped_item() -> String:
	var slots: Array = frame.get("bag", [])
	var equipped := int(frame.get("equipped", 0))
	if equipped >= 0 and equipped < slots.size():
		return str(slots[equipped].get("item", ""))
	return ""

func placement_code(cell: Vector2i) -> String:
	if preview_cell != cell or preview_kind != selected_build or preview_serial != frame_serial or preview_turns != build_turns:
		preview_cell = cell
		preview_kind = selected_build
		preview_serial = frame_serial
		preview_turns = build_turns
		preview_code = Placement.preview(world, frame, own_id, selected_build, cell, Callable(), build_turns)
	return preview_code

func _placement_description(reason: String) -> String:
	var rotate := loc("%s повернуть", "%s rotate") % OS.get_keycode_string(settings.key("rotate_build"))
	if reason.is_empty():
		return loc("ЛКМ разместить · ПКМ отменить", "LMB place · RMB cancel") + " · " + rotate
	if reason == "prerequisite":
		var completed: Dictionary = frame.get("completed", {})
		var required := PackedStringArray()
		for kind: String in Economy.BUILDINGS[selected_build].requires:
			if int(completed.get(kind, 0)) < 1:
				required.append(hud.building_name(kind))
		if not required.is_empty():
			return loc("Сначала достройте %s.", "Complete %s first.") % ", ".join(required) + "\n" + rotate
	return message(reason) + "\n" + rotate

func valid_site(cell: Vector2i) -> bool:
	return placement_code(cell).is_empty()

func _building_within_reach(id: String) -> bool:
	var building: Dictionary = frame.get("buildings", {}).get(id, {})
	return building.get("owner") == own_id and _interaction_distance_squared(building) <= RANGE_SQUARED

func _interaction_distance_squared(building: Dictionary) -> float:
	var target := point(building) if Placement.is_fence(str(building.get("type", ""))) else Vector2(Placement.entrance_of(building))
	return player_position().distance_squared_to(target)

func _building_needs_work(building: Dictionary) -> bool:
	return float(building.get("progress", 100.0)) < 100.0 or not str(building.get("upgrade_to", "")).is_empty()

func _near_building(unfinished := false) -> String:
	var closest := RANGE_SQUARED
	var found := ""
	var buildings: Dictionary = frame.get("buildings", {})
	for id: String in buildings:
		var building: Dictionary = buildings[id]
		if building.get("owner") != own_id or (unfinished and not _building_needs_work(building)):
			continue
		var distance := _interaction_distance_squared(building)
		if distance <= closest:
			found = id
			closest = distance
	return found

func _open_building_use(id: String) -> void:
	if panel != "building_use":
		toggle_panel("building_use")
	active_building = id
	var building: Dictionary = frame.get("buildings", {}).get(id, {})
	view.set_building_selected(id if Placement.is_fence(str(building.get("type", ""))) else "")
	_refresh_building_use()

func _direct_storage(building: Dictionary) -> bool:
	return building.get("owner") == own_id and building.get("type") in ["chest", "warehouse"] \
		and float(building.get("progress", 0.0)) >= 100.0

func _storage_in_reach(id: String) -> bool:
	var storage: Dictionary = frame.get("storages", {}).get(id, {})
	return storage.get("type") in ["chest", "warehouse", "player_house"] \
		and float(storage.get("progress", 0.0)) >= 100.0 and bool(storage.get("near", false))

func _open_storage(id: String) -> void:
	if not _storage_in_reach(id):
		hud.notify(message("near_warehouse"))
		return
	active_storage_id = id
	if panel != "storage":
		toggle_panel("storage")
	_refresh_storage()

func _refresh_storage() -> void:
	if not _storage_in_reach(active_storage_id):
		toggle_panel("")
		return
	var storage: Dictionary = frame.storages[active_storage_id]
	var title: String = loc("Сундук в доме", "House chest") if storage.type == "player_house" else hud.building_name(storage.type)
	chest_view.refresh(title, frame.get("bag", []), storage.get("stock", {}), int(frame.get("equipped", 0)))

func _stock_move(entry: Array, quantity: int) -> void:
	if panel == "storage" and _storage_in_reach(active_storage_id):
		session.send_action("stock_move", [active_storage_id, entry, quantity])

func _manual_build(id: String) -> void:
	if str(frame.get("manual_work", "")) == id:
		session.send_action("work_stop")
	else:
		view.face_target(point(frame.buildings[id]))
		session.send_action("work", [id])
	_open_building_use(id)

func _refresh_building_use() -> void:
	var building: Dictionary = frame.get("buildings", {}).get(active_building, {})
	var near := _building_within_reach(active_building)
	var fence := Placement.is_fence(str(building.get("type", "")))
	if building.get("owner") != own_id or (not near and (not fence or float(building.get("progress", 0.0)) < 100.0)):
		toggle_panel("")
		return
	var kind: String = building.type
	var definition: Resource = Economy.BUILDINGS[kind]
	var function_id: String = definition.function_id
	var actions := []
	var detail := ""
	var storage: Variant = frame.get("storages", {}).get(active_building, {}).get("stock", null)
	var progress := float(building.get("progress", 100.0))
	var working := str(frame.get("manual_work", "")) == active_building
	var upgrade_to := str(building.get("upgrade_to", ""))
	if not upgrade_to.is_empty():
		detail = loc("Улучшение до уровня 2 · %s\nГотовность %d%%", "Upgrading to level 2 · %s\nProgress %d%%") % [
			hud.building_name(upgrade_to), roundi(float(building.get("upgrade_progress", 0.0)))]
		var label := loc("Остановить улучшение", "Stop upgrade") if working else loc("Продолжить улучшение", "Continue upgrade")
		actions.append([label, "work_stop" if working else "work"])
	elif progress < 100.0:
		detail = loc("Готовность %d%%. Стройте у входа.", "Progress %d%%. Work at the entrance.") % roundi(progress)
		if storage is Dictionary:
			detail += "\n" + loc("Материалы для хранения на стройплощадке", "Materials stored at the construction site")
		actions.append([loc("Остановить строительство", "Stop building") if working else loc("Строить", "Build"), "work_stop" if working else "work"])
	else:
		var max_hp := float(building.get("max_hp", definition.hit_points))
		var hp := float(building.get("hp", max_hp))
		detail = loc("Состояние %d / %d", "Condition %d / %d") % [roundi(hp), roundi(max_hp)]
		if hp < max_hp:
			actions.append([loc("Остановить ремонт", "Stop repair") if working else loc("Ремонтировать", "Repair"), "work_stop" if working else "work"])
		match function_id:
			"management": actions.append([loc("Открыть книгу поселения", "Open the settlement ledger"), "resident_book"])
			"builder": actions.append([loc("Поселение", "Settlement"), "settlement"])
			"storage":
				actions.append([loc("Открыть склад", "Open warehouse") if kind == "warehouse" else loc("Открыть сундук", "Open chest"), "open_storage"])
				storage = null
			"rest", "housing", "home":
				actions.append([loc("Отдохнуть и закрепить кровать", "Rest and claim bed") if function_id == "home" else loc("Отдохнуть", "Rest"), "rest"])
				if function_id == "home":
					actions.append([loc("Открыть сундук", "Open chest"), "open_storage"])
					storage = null
			"water": actions.append([loc("Набрать воду", "Draw water"), "draw_water"])
			"hygiene": actions.append([loc("Помыться за 1 воду", "Wash with 1 water"), "wash"])
			"hearth", "light":
				actions.append([loc("Согреться", "Warm up"), "warm"])
			"guard": actions.append([loc("Занять пост", "Take watch"), "watch"])
			"tavern": actions.append([loc("Угостить жителей блюдом", "Serve a meal to residents"), "feast"])
			"morale": actions.append([loc("Поднять мораль жителей", "Raise resident morale"), "pray"])
			"sanitation": actions.append([loc("Провести санитарные работы за дрова", "Improve sanitation with firewood"), "sanitize"])
			"livestock":
				detail += "\n" + loc("Куры %d", "Hens %d") % int(building.get("population", 0))
				var fed_until := float(building.get("fed_until", 0.0))
				if fed_until > float(frame.get("game_time", 0.0)):
					detail += " · " + loc("Накормлены", "Fed")
				elif fed_until > 0.0:
					detail += " · " + loc("Яйца готовы", "Eggs ready")
				actions.append([loc("Накормить семенами", "Feed with seeds"), "feed"])
				actions.append([loc("Собрать яйца", "Collect eggs"), "collect"])
			"marker":
				actions.append([loc("Убрать отметку", "Hide marker") if building.get("marked", true) else loc("Показать отметку", "Show marker"), "mark"])
		if Pack.is_workstation(kind):
			actions.append([loc("Открыть грядку", "Open plot") if kind == "garden" else loc("Открыть рецепты", "Open recipes"), "recipes"])
		if kind == "wood_fence":
			var stone_fence: Resource = Economy.BUILDINGS.get("stone_fence")
			if stone_fence != null:
				var pocket: Dictionary = frame.get("available_materials", frame.get("inventory", {}))
				detail += "\n" + loc("Улучшение до уровня 2 · есть / нужно\n%s", "Upgrade to level 2 · have / need\n%s") % hud.cost_text(stone_fence.cost(), pocket)
				for required: String in stone_fence.requires:
					if not bool(frame.get("completed", {}).get(required, false)):
						detail += "\n" + loc("Сначала достройте: %s", "Complete first: %s") % hud.building_name(required)
				actions.append([loc("Улучшить до каменного забора", "Upgrade to stone fence"), "upgrade_fence"])
	var title := ""
	if fence:
		var level := 1 if kind == "wood_fence" else 2
		detail = loc("Уровень %d", "Level %d") % level + "\n" + detail
		if Placement.is_gate(building):
			title = loc("Деревянные ворота", "Wooden gate") if kind == "wood_fence" else loc("Каменные ворота", "Stone gate")
			var open := Placement.gate_open(building)
			detail = (loc("Открыто", "Open") if open else loc("Закрыто", "Closed")) + "\n" + detail
			var caption := loc("Закрыть", "Close") if open else loc("Открыть", "Open")
			actions.push_front([caption, "gate_toggle"])
		elif progress >= 100.0 and upgrade_to.is_empty():
			if view.fence_gate_axis(active_building).is_empty():
				detail += "\n" + message("gate_straight_required")
			else:
				var cost: Dictionary = Placement.GATE_COSTS[kind]
				var materials: Dictionary = frame.get("available_materials", frame.get("inventory", {}))
				detail += "\n" + loc("Ворота · есть / нужно\n%s", "Gate · have / need\n%s") % hud.cost_text(cost, materials)
				var missing := false
				for item: String in cost:
					missing = missing or int(materials.get(item, 0)) < int(cost[item])
				actions.push_front([loc("Превратить в ворота", "Convert to gate"), "convert_gate", missing])
		if not near:
			detail += "\n" + loc("Подойдите к секции забора.", "Approach the fence segment.")
			for action: Array in actions:
				if action.size() < 3:
					action.append(true)
				else:
					action[2] = true
	hud.update_interaction(kind, detail, actions, storage, title)

func _building_action(action: String) -> void:
	if active_building.is_empty():
		return
	match action:
		"recipes":
			var station_id := active_building
			if not frame.get("craft_stations", {}).has(station_id):
				hud.notify(message("station_required"))
				return
			toggle_panel("inventory")
			inventory_view.open_station(station_id, frame, own_id)
		"settlement": toggle_panel("settlement")
		"resident_book": _open_resident_book()
		"open_storage": _open_storage(active_building)
		"work": session.send_action("work", [active_building])
		"work_stop": session.send_action("work_stop")
		"upgrade_fence": session.send_action("upgrade_fence", [active_building])
		"convert_gate": session.send_action("convert_gate", [active_building])
		"gate_toggle":
			var building: Dictionary = frame.get("buildings", {}).get(active_building, {})
			if Placement.is_gate(building):
				session.send_action("set_gate", [active_building, not Placement.gate_open(building)])
		_: session.send_action("use_building", [active_building, action])

func cursor_cell() -> Vector2i:
	return Vector2i(pointer_on_map().round())

func pointer_on_map() -> Vector2:
	var screen := pointer_position if pointer_position.is_finite() else get_viewport().get_mouse_position()
	return view.pick_map(screen)

func clear_build() -> void:
	selected_build = ""
	build_turns = 0
	preview_kind = ""
	view.clear_preview()
	hud.show_placement("", {}, "", false)

func toggle_mode() -> void:
	strategy = not strategy
	camera_anchor = player_position()
	get_viewport().gui_release_focus()
	hud.refresh(frame, own_id, strategy)

func toggle_panel(which: String) -> void:
	audio.play_cue("ui")
	if resident_zone_selecting:
		_finish_resident_zone()
	panel = "" if panel == which else which
	if panel != "building_use" and not active_building.is_empty():
		active_building = ""
		view.set_building_selected("")
		hud.close_interaction()
	if panel != "storage":
		active_storage_id = ""
	if panel in ["inventory", "resident_book", "storage"] and not selected_build.is_empty():
		clear_build()
	hud.show_panel(panel)
	inventory_view.show_inventory(panel == "inventory")
	chest_view.visible = panel == "storage"
	resident_book.visible = panel == "resident_book"

func _book_available() -> bool:
	return bool(frame.get("resident_book", {}).get("available", false))

func _refresh_resident_book() -> void:
	resident_book.refresh(frame.get("resident_book", {}), frame.get("drops", {}))

func _open_resident_book() -> void:
	if not _book_available():
		hud.notify(message("near_altar"))
		return
	if panel == "resident_book":
		return
	_refresh_resident_book()
	if not selected_worker.is_empty():
		resident_book.select_resident(selected_worker)
	resident_book.show_message("")
	toggle_panel("resident_book")

func _resident_action(action: String, arguments: Array) -> void:
	if panel == "resident_book" and _book_available():
		session.send_action(action, arguments)

func _start_resident_zone() -> void:
	if resident_zone_selecting or panel != "resident_book":
		return
	strategy_before_zone = strategy
	strategy = true
	resident_zone_selecting = true
	resident_book.hide()
	get_viewport().gui_release_focus()
	_update_starter_hint()

func _finish_resident_zone() -> void:
	if not resident_zone_selecting:
		return
	resident_zone_selecting = false
	strategy = strategy_before_zone
	resident_book.show()
	_update_starter_hint()

func _inventory_action(action: String, args: Array) -> void:
	if not frame.is_empty():
		session.send_action(action, args)

func _ui_action(action: String, value: String) -> void:
	match action:
		"mode": toggle_mode()
		"panel": toggle_panel(value)
		"resident_book": _open_resident_book()
		"open_storage": _open_storage(hud.nearby_storage_id)
		"select_build":
			var definition: Resource = Economy.BUILDINGS.get(value)
			if definition == null or definition.function_id == "fence_upgrade":
				return
			if not Placement.progression_code(frame, definition).is_empty():
				return
			selected_build = value
			build_turns = 0
			toggle_panel("")
			hud.notify(_placement_description(""))
		"found": session.send_action(action)
		"job":
			var parts := value.split(":", false, 1)
			if parts.size() == 2:
				session.send_action("job", [parts[0], parts[1]])
		"building_action": _building_action(value)
		"deposit", "withdraw":
			if not active_building.is_empty():
				session.send_action("transfer", [value, action == "deposit", active_building])
		"steam_invite": _invite_friends()
		"steam_copy_lobby": _copy_lobby()
		"pause_menu":
			get_viewport().gui_release_focus()
			pause_view.show()
			audio.play_cue("ui")
		"exit":
			session.close()
			steam.leave()
			show_menu()

func player_record() -> Dictionary:
	return frame.get("players", {}).get(own_id, {})

func player_position() -> Vector2:
	return point(player_record())

static func point(record: Dictionary) -> Vector2:
	return Vector2(float(record.get("x", 0.0)), float(record.get("y", 0.0)))

func message(code: String) -> String:
	var parts := code.split(":", false, 2)
	var keys: Array = RESULTS.get(parts[0], RESULTS.denied)
	var value: String = keys[0 if language == "ru" else 1]
	if parts.size() <= 1 or not value.contains("%s"):
		return value
	if parts[0] == "crafted":
		var item := InventoryUI.item_name(parts[1], language)
		var amount := Pack.output_amount(parts[1])
		return value % ("%s ×%d" % [item, amount] if amount > 1 else item)
	if parts[0] in ["harvested", "harvested_crop", "rock_broken"] and parts.size() == 3:
		return value % [InventoryUI.item_name(parts[1], language), parts[2]]
	if parts[0] == "planted":
		return value % InventoryUI.item_name(parts[1], language)
	return value % parts[1]

func loc(ru: String, en: String) -> String:
	return ru if language == "ru" else en
