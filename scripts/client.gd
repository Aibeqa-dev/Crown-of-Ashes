extends Node

const World = preload("res://scripts/world_system.gd")
const WorldScene = preload("res://World3D.tscn")
const GraphicsOverhaul = preload("res://GraphicsOverhaul/graphics_overhaul.gd")
const LaunchMenu = preload("res://scripts/launch_menu.gd")
const PortholeTunnel = preload("res://scripts/porthole_tunnel.gd")
const SteamLink = preload("res://scripts/steam_link.gd")
const Fortifications = preload("res://scripts/fortifications.gd")
const GateDefenses = preload("res://scripts/gate_defenses.gd")
const PlayerPrediction = preload("res://scripts/player_prediction.gd")
const PortholeSetup = preload("res://scripts/porthole_setup.gd")
const LastServer = preload("res://scripts/last_server.gd")
const QUIET_LINK_SECONDS := 3.0
const Settings = preload("res://scripts/settings_system.gd")
const SettingsMenu = preload("res://scripts/settings_ui.gd")
const PauseMenu = preload("res://scripts/pause_menu.gd")
const PrologueUI = preload("res://scripts/prologue_ui.gd")
const Tutorial = preload("res://scripts/tutorial.gd")
const DeathScreen = preload("res://scripts/death_screen.gd")
const GameOverScreen = preload("res://scripts/game_over_screen.gd")
const FallenUI = preload("res://scripts/fallen_ui.gd")
const Fallen = preload("res://scripts/fallen_heroes.gd")
const MapEvents = preload("res://scripts/map_events.gd")
const Newcomers = preload("res://scripts/newcomers.gd")
const MapChart = preload("res://scripts/map_chart.gd")
const EVENT_NEWS := {
	"caravan": {
		"start": ["Обоз Серых Плащей встал на отдых %s от деревни. Через день он уйдёт. Метка на карте (%s).",
			"A Greycloak convoy full of plunder rests to the %s of the village. It leaves in a day. See the map (%s)."],
		"won": ["Обоз разграблен. Все герои получили опыт.", "The convoy is plundered. All heroes gain experience."],
		"lost": ["Обоз Серых Плащей ушёл вместе с добычей.", "The Greycloak convoy has left with its plunder."]},
	"trader": {
		"start": ["Раненый коробейник ждёт помощи %s от деревни. Возьмите бинт, у вас один день. Метка на карте (%s).",
			"A wounded peddler waits for help to the %s of the village. Bring a bandage within a day. See the map (%s)."],
		"won": ["Коробейник спасён, все герои получили опыт. Есть свободный дом? Подойдите к нему ещё раз и позовите жить в деревню.",
			"The peddler is saved, all heroes gain experience. Is there a free house? Go up to him again and invite him to live in the village."],
		"lost": ["Коробейник не дождался помощи.", "Nobody came in time to help the peddler."]},
	"wolves": {
		"start": ["Стая с пустошей устроила логово %s от деревни. Через два дня она уйдёт. Метка на карте (%s).",
			"A wasteland pack has settled to the %s of the village. It leaves in two days. See the map (%s)."],
		"won": ["Стая с пустошей перебита. Заберите добычу из логова. Все герои получили опыт.", "The wasteland pack is slain. Take the spoils from the den. All heroes gain experience."],
		"lost": ["Стая с пустошей ушла от деревни.", "The wasteland pack has left the village."]},
}
const Prologue = preload("res://scripts/prologue.gd")
const Drifts = preload("res://scripts/snow_drifts.gd")
const GameAudio = preload("res://scripts/game_audio.gd")
const InventoryUI = preload("res://scripts/inventory_ui.gd")
const ChestUI = preload("res://scripts/chest_ui.gd")
const ResidentBookUI = preload("res://scripts/resident_book_ui.gd")
const ResidentInventoryUI = preload("res://scripts/resident_inventory_ui.gd")
const ClanUI = preload("res://scripts/clan_ui.gd")
const RaidRewardUI = preload("res://scripts/raid_reward_ui.gd")
const Clans = preload("res://scripts/clans.gd")
const HeroUI = preload("res://scripts/hero_ui.gd")
const Heroes = preload("res://scripts/heroes.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Bosses = preload("res://scripts/raid_bosses.gd")
const Engines = preload("res://scripts/siege_engines.gd")
const Warriors = preload("res://scripts/raid_warriors.gd")
const RaidRules = preload("res://scripts/raid_rules.gd")
# Seconds of calendar time before a raid when the lookouts speak up. Six hours of a game day.
const RAID_WARNING := 120.0
const RIVER_NEWS_DISTANCE := 16.0
const Pack = preload("res://scripts/pack_inventory.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Demolition = preload("res://scripts/demolition.gd")
const RepairCost = preload("res://scripts/repair_cost.gd")
const Profiles = preload("res://scripts/character_profiles.gd")
const Resources = preload("res://scripts/resource_rules.gd")
const Trenches = preload("res://scripts/trench_system.gd")
const Drawbridge = preload("res://scripts/drawbridge.gd")
const RiverSites = preload("res://scripts/river_sites.gd")
const RiverWorks = preload("res://scripts/river_works.gd")
const Obstacles = preload("res://scripts/obstacles.gd")
const Places = preload("res://scripts/rare_places.gd")
const Village = preload("res://scripts/lost_village.gd")
const PLACE_HINTS := {
	"smithy": ["Серые Плащи стерегут сундук с чертежом баллисты.", "Greycloaks guard a chest with the drawing of a ballista."],
	"mine": ["Серые Плащи стерегут клинок, который не выковать в деревне.", "Greycloaks guard a blade that no village smith can forge."],
	"shrine": ["Духов берёт только огонь. Зажгите все жаровни.", "Only fire hurts the spirits. Light all the braziers."],
	"den": ["Медведь стережёт тёплый мех. Ночью и зимой он спит: подкрадитесь на корточках.", "A bear guards warm furs. It sleeps at night and in winter: creep up to it crouching."],
}
const BOON_NEWS := {
	"ballista": ["Найден чертёж баллисты «Стриж»! Постройте Кузницу угольщиков и откройте раздел «Забор и охрана».", "You found the Swift ballista plan! Build a Charcoal forge and open Fence and lookout."],
	"blade": ["Найден клинок «Угасший венец»! Он сильнее любого оружия из кузницы.", "You found the Blade of the Fallen Crown! It is stronger than any forged weapon."],
	"walls": ["Святилище очищено! Заборы, ворота, башни и баллисты теперь в полтора раза прочнее.", "The shrine is clean! Fences, gates, towers and ballistas are now half again as strong."],
}
const BOW_DRAW_SECONDS := preload("res://scripts/simulation.gd").BOW_DRAW_SECONDS
const RANGE_SQUARED := 2.25 * 2.25
const FOE_NEAR := 6.0
const FAR_HINT := 10.0
const DEMOLISH_ASK_MSEC := 4000
# A nervous double click is not an answer.
const DEMOLISH_PAUSE_MSEC := 350
const SELECTION_DRAG_THRESHOLD := 6.0
const MINE_SOURCES := ["stone", "iron_ore"]
const RESULTS := {
	"td_reward_chosen": ["Улучшение применено.", "Upgrade applied."],
	"td_vote_waiting": ["Голос учтён.", "Vote counted."],
	"oil_installed": ["Котёл установлен.", "Cauldron installed."],
	"oil_poured": ["Масло вылито.", "Oil poured."],
	"oil_no_targets": ["У ворот нет целей.", "No targets at the gate."],
	"oil_reloading": ["Котёл перезаряжается.", "Cauldron is reloading."],
	"oil_guard_set": ["Дежурный стражник будет выливать масло.", "A nearby guard will pour the oil."],
	"oil_guard_removed": ["Котёл переведён на ручное управление.", "The cauldron is set to manual control."],
	"fort_climbed": ["Вы на укреплении.", "On the fortification."],
	"fort_ladder_near": ["Подойдите ближе к лестнице или стене.", "Approach the stairs or wall."],
	"fort_ladder_missing": ["На этом участке стены нужна лестница.", "This wall section needs stairs."],
	"fort_ladder_blocked": ["Подход к лестнице загорожен.", "The foot of the stairs is blocked."],
	"fort_ladder_busy": ["Лестница занята.", "The stairs are in use."],
	"fort_ladder_installed": ["Лестница установлена.", "Stairs built."],
	"fort_ladder_removed": ["Лестница снята.", "Stairs removed."],
	"fort_ladder_ascending": ["Вы поднимаетесь по лестнице.", "Walking up the stairs."],
	"fort_ladder_descending": ["Вы спускаетесь по лестнице.", "Walking down the stairs."],
	"fort_descended": ["Спустились с укрепления.", "Off the fortification."],
	"fort_guard_order": ["Лучник идёт на укрепление.", "An archer is heading to the fortification."],
	"fort_guard_recalled": ["Лучник отозван.", "Archer recalled."],
	"fort_guard_full": ["На эту секцию уже назначены два лучника.", "Two archers are already assigned to this section."],
	"fort_guard_empty": ["На эту секцию никто не назначен.", "No archers are assigned to this section."],
	"fort_guard_busy": ["Сначала отзовите лучников со стены.", "Recall the wall archers first."],
	"fort_guard_armed": ["На этой секции место занимает баллиста.", "A ballista occupies this section."],
	"fort_needs_guard": ["Нужен свободный лучник.", "An available archer is required."],
	"fort_guard_unreachable": ["Лучники не могут пройти к этой секции.", "The archers cannot reach this section."],
	"ladder_hit": ["Лестница повреждена.", "Ladder damaged."],
	"ladder_broken": ["Лестница сломана.", "Ladder broken."],
	"porthole_unavailable": ["Установите Porthole для подключения через интернет.", "Install Porthole to connect over the internet."],
	"porthole_unsupported": ["Porthole доступен в сборке Windows x64. Можно подключиться по IP.", "Porthole is available on Windows x64. You can connect by IP."],
	"porthole_invalid_invite": ["Проверьте приглашение. Скопируйте его целиком из лобби хоста.", "Copy the entire invitation from the host's lobby."],
	"porthole_start_failed": ["Не удалось запустить Porthole. Проверьте установку и попробуйте снова.", "Could not start Porthole. Check the installation and try again."],
	"porthole_timeout": ["Porthole не ответил. Проверьте интернет и попросите хоста проверить лобби.", "Porthole did not respond. Check your internet and ask the host to check the lobby."],
	"porthole_closed": ["Туннель Porthole закрылся.", "The Porthole tunnel closed."],
	"porthole_installing": ["Скачиваем Porthole…", "Downloading Porthole…"],
	"porthole_install_failed": ["Не удалось установить Porthole. Попробуйте скачать его ещё раз.", "Could not install Porthole. Try the download again."],
	"porthole_installed": ["Porthole готов. Создайте сервер или вставьте приглашение.", "Porthole is ready. Create a server or paste an invitation."],
	"porthole_opening": ["Создаём приглашение через интернет…", "Creating the internet invitation…"],
	"porthole_connecting": ["Подключаемся через Porthole…", "Connecting through Porthole…"],
	"steam_unsupported": ["Вход через Steam есть только в сборке для Windows.", "Steam multiplayer is only in the Windows build."],
	"steam_not_running": ["Запустите Steam, чтобы играть с друзьями без Porthole и IP.", "Start Steam to play with friends without Porthole or an IP address."],
	"steam_start_failed": ["Не удалось подключиться к Steam. Перезапустите Steam и войдите в аккаунт.", "Could not connect to Steam. Restart Steam and sign in."],
	"steam_lobby_failed": ["Steam не открыл лобби. Проверьте интернет.", "Steam did not open a lobby. Check your internet."],
	"steam_lobby_closed": ["Этот мир уже закрыт или доступен только друзьям хоста.", "That world is closed or only open to the host's friends."],
	"steam_no_answer": ["Хост не ответил через Steam. Проверьте, что его мир ещё открыт.", "The host did not answer through Steam. Check that their world is still open."],
	"steam_no_worlds": ["Друзей с открытым миром пока нет. Попросите друга создать сервер при запущенном Steam.", "No friend has a world open. Ask a friend to create a server with Steam running."],
	"steam_opening": ["Открываем лобби Steam…", "Opening the Steam lobby…"],
	"steam_open": ["Друзья в Steam видят ваш мир на странице «Сетевая игра».", "Your Steam friends can see your world on the Multiplayer page."],
	"steam_invited": ["Приглашение отправлено в Steam.", "The invitation was sent on Steam."],
	"steam_connecting": ["Подключаемся через Steam…", "Connecting through Steam…"],
	"unreachable": ["Сервер недоступен. Проверьте адрес и порт.", "Server unavailable. Check the address and port."],
	"local_port_in_use": ["UDP-порт занят. Закройте старый сервер или выберите порт в сетевой игре.", "The UDP port is busy. Close the old server or choose a port in Multiplayer."],
	"local_old_server": ["На локальном порту работает сервер другой версии. Закройте его и снова нажмите «Играть».", "A different version is running locally. Close the old server and select Play again."],
	"local_save_error": ["Не удалось открыть сохранение локального мира.", "The local world save could not be opened."],
	"connection_lost": ["Связь с сервером потеряна.", "Connection to the server was lost."],
	"version": ["Версии сервера и клиента различаются.", "Server and client versions differ."],
	"bad_profile": ["Введите имя персонажа длиной от 1 до 28 символов.", "Enter a character name from 1 to 28 characters."],
	"profile_write_failed": ["Не удалось сохранить профиль персонажа.", "Could not save the character profile."],
	"world_missing": ["Сохранение мира недоступно.", "The world save is unavailable."],
	"bad_server_name": ["Введите название сервера.", "Enter a server name."],
	"invalid_bind_address": ["Выбранный IP-адрес недоступен на этом компьютере.", "That IP address is unavailable on this computer."],
	"bad_server_port": ["Введите порт от 1 до 65535.", "Enter a port from 1 to 65535."],
	"clothing_on": ["Одежда надета.", "Clothing equipped."],
	"clothing_off": ["Одежда возвращена в сумку.", "Clothing returned to the bag."],
	"already_clothed": ["Одежда уже надета.", "Clothing is already equipped."],
	"nothing_worn": ["Снимать нечего.", "No clothing is equipped."],
	"gear_on": ["Снаряжение надето.", "Equipment is on."],
	"gear_off": ["Снаряжение возвращено в сумку.", "Equipment returned to the bag."],
	"wrong_gear_slot": ["Эта вещь надевается в другой слот.", "This item belongs in another slot."],
	"already_worn": ["Такая вещь уже надета.", "You already wear one of these."],
	"server_full": ["На сервере нет свободных мест. Попросите хоста освободить место или зайдите позже.", "The server is full. Ask the host to free a slot or try again later."],
	"replaced": ["Этот персонаж вошёл в мир из другого окна или с другого компьютера.", "This character joined the world from another window or computer."],
	"already_online": ["Этот профиль уже в игре. Выберите другой профиль.", "This profile is already in use. Choose another profile."],
	"denied": ["Команда отклонена.", "Command rejected."],
	"too_far": ["Подойдите ближе.", "Move closer."],
	"demolished": ["Постройка снесена.", "The building is demolished."],
	"demolished_spilled": ["Постройка снесена. Часть вещей лежит на её месте.", "The building is demolished. Some things lie where it stood."],
	"demolish_under_raid": ["Во время набега вечевой двор снести нельзя.", "The council yard cannot be demolished during a raid."],
	"game_over": ["Игра окончена.", "The game is over."],
	"demolish_not_yours": ["Это чужой дом. Снести его может только хозяин.", "This is someone else’s house. Only its keeper can demolish it."],
	"no_resource": ["Рядом нет доступного источника.", "No available source nearby."],
	"no_tree_nearby": ["Рядом нет дерева, которое можно срубить.", "No tree close enough to chop."],
	"nothing_to_pick_up": ["Рядом нечего подобрать.", "Nothing nearby to pick up."],
	"axe_required": ["Выберите топор первопроходца на панели быстрого доступа.", "Select a trail axe on the hotbar."],
	"pickaxe_required": ["Для добычи из залежи выберите кирку на панели быстрого доступа.", "Select a pickaxe on the hotbar to mine the deposit."],
	"mine_control": ["Подойдите к залежи с киркой и разбейте её, затем подберите добычу.", "Approach a deposit with a pickaxe, break it, then pick up the drops."],
	"chopped": ["Ударов до падения дерева — %s.", "Hits left before the tree falls: %s."],
	"tree_felled": ["Дерево упало. Подберите брёвна на месте сруба (×%s).", "The tree fell. Pick up the logs at the felling site (×%s)."],
	"rock_hit": ["До разрушения залежи осталось ударов: %s.", "Hits left to break the deposit: %s."],
	"rock_broken": ["Залежь разбита. Подберите с земли: %s ×%s.", "Deposit broken. Pick up from the ground: %s ×%s."],
	"depleted": ["Источник истощён.", "This deposit is depleted."],
	"full": ["Инвентарь заполнен.", "Your inventory is full."],
	"settled": ["Поселение уже основано. Оно одно на всех игроков.", "A settlement already exists. All players share it."],
	"overlap": ["Слишком близко к другому поселению.", "Too close to another settlement."],
	"terrain": ["На воде, льду и скалах строить нельзя.", "You cannot build on water, ice or rocks."],
	"founded": ["Поселение основано. Теперь можно строить.", "Settlement founded. You can now build here."],
	"found_first": ["Сначала основайте поселение (O).", "Found a settlement first (O)."],
	"rebuild_center_first": ["Сначала полностью восстановите вечевой двор.", "Finish rebuilding the council yard first."],
	"territory": ["Участок за пределами доступной территории.", "This tile is outside your available territory."],
	"occupied": ["На участке кто-то стоит.", "Someone is standing on the tile."],
	"repair_cost": ["Для ремонта не хватает материалов.", "You need more materials for the repair."],
	"cost": ["Недостаточно доступных материалов.", "You need more available materials."],
	"fence_line_too_long": ["В одной линии может быть до 16 секций забора.", "A fence line can contain up to 16 sections."],
	"fence_placed": ["Секций заложено: %s. Подойдите к забору и начните строительство.", "Sections placed: %s. Approach the fence and start building."],
	"weapon_upgraded": ["Оружие улучшено до уровня %s.", "Weapon upgraded to level %s."],
	"placed": ["Стройплощадка заложена. Подойдите ко входу и нажмите клавишу взаимодействия.", "Site placed. Approach the entrance and press the interact key to build."],
	"fence_upgrade_started": ["Материалы внесены. Нажмите «Продолжить улучшение» и работайте у забора.", "Materials paid. Select ‘Continue upgrade’ and work beside the fence."],
	"gate_converted": ["Три секции объединены в большие ворота.", "Three fence sections were combined into one wide gate."],
	"gate_widened": ["Ворота расширены до трёх секций.", "The gate now spans three fence sections."],
	"gate_opened": ["Ворота открыты.", "Gate opened."],
	"gate_closed": ["Ворота закрыты.", "Gate closed."],
	"bridge_breaking": ["Ломаем мост. Стойте на берегу и не отходите.", "Breaking the bridge. Stay on the bank."],
	"bridge_mending": ["Чиним мост. Не отходите от берега.", "Mending the bridge. Stay on the bank."],
	"bridge_materials": ["Для моста нужно 6 древесины.", "The bridge takes 6 wood."],
	"bridge_step_off": ["Сойдите с моста на берег.", "Step off the bridge first."],
	"dam_mending": ["Чиним старую плотину. Не отходите от неё.", "Mending the old dam. Stay beside it."],
	"dam_materials": ["Для плотины нужно 10 древесины и 6 камня.", "The dam takes 10 wood and 6 stone."],
	"dam_filling": ["Плотина ещё набирает воду.", "The dam is still filling up."],
	"dam_opened": ["Плотина открыта! Вода пошла вниз по реке.", "The dam is open! The water runs down the river."],
	"dam_flooding": ["Вода ещё идёт. Плотину можно будет чинить, когда она спадёт.", "The water is still running. Mend the dam when it has fallen."],
	"bridge_lowered": ["Ворота открыты, мост опущен.", "The gate is open and the bridge is down."],
	"bridge_raised": ["Ворота закрыты, мост поднят.", "The gate is closed and the bridge is up."],
	"gate_armed": ["Для ворот выберите три секции без баллист.", "Choose three sections without ballistas for the gate."],
	"gate_deck_busy": ["Попросите героев освободить все три секции стены.", "Wait for the heroes to clear all three wall sections."],
	"gate_occupied": ["Дождитесь, пока в воротах и на мосту никого не будет.", "Wait until nobody is in the gate or on the bridge."],
	"gate_straight_required": ["Для ворот нужны три готовые секции вашего забора в прямом ряду без ответвлений.", "A gate needs three finished sections of your fence in a straight row without branches."],
	"build_in_progress": ["Улучшение уже начато. Продолжите работу у забора.", "The upgrade has started. Continue working beside the fence."],
	"needs_home": ["Сначала достройте избу поселенца.", "Finish a settler’s cottage first."],
	"post_missing": ["Вороньего поста пока нет. Отбейте Воронью слободу у Серых Плащей.", "There is no Crow outpost yet. Take the Vale of Crows from the Greycloaks."],
	"post_same": ["Житель уже там.", "The resident is already there."],
	"post_raid": ["Во время набега никто не выйдет в дорогу.", "Nobody sets out during a raid."],
	"post_beds": ["На Вороньем посту нет свободного дома. Постройте там ещё одну избу поселенца.", "The Crow outpost has no free house. Build another settler’s cottage there."],
	"post_no_way": ["До Вороньего поста не дойти.", "There is no way between the village and the post."],
	"post_sent": ["Житель отправился на Вороний пост. Он будет жить и работать там.", "The resident is on the way to the Crow outpost, to live and work there."],
	"post_left": ["Житель возвращается в деревню.", "The resident is coming back to the village."],
	"beds": ["Нет свободных мест для жителей.", "There are no free beds."],
	"rescued": ["Человек спасён и идёт в поселение. После прибытия он появится в книге у алтаря.", "The rescued person is on the way. They will appear in the altar ledger on arrival."],
	"captive_guarded": ["Сначала победите охрану лагеря.", "Defeat the camp guards first."],
	"captive_missing": ["Этот человек уже покинул лагерь.", "That person has already left the camp."],
	"captive_claimed": ["Спасённого ждут в другом поселении.", "The rescued person is waiting for another settlement."],
	"chest_opened": ["Сундук открыт. Соберите добычу.", "The chest is open. Gather the loot."],
	"boon_found": ["", ""],
	"bear_guards": ["Медведь не подпустит к меху. Убейте его, отманите или дождитесь, пока он уснёт.", "The bear will not let you near its furs. Kill it, lure it away or wait until it sleeps."],
	"furs_taken": ["Мех ваш! Подберите шкуры: из двух портной сошьёт плащ медвежатника. Если медведь жив, бегите.", "The furs are yours! Pick up the pelts: a tailor makes a bear hunter’s cloak from two. If the bear is alive, run."],
	"shrine_haunted": ["Духи не подпускают к сундуку. Зажгите все жаровни святилища.", "The spirits guard the chest. Light all the braziers of the shrine."],
	"spirit_unharmed": ["Оружие проходит сквозь духа. Заманите его к горящей жаровне.", "Your weapon passes through the spirit. Lure it to a burning brazier."],
	"brazier_burns": ["Эта жаровня уже горит.", "This brazier is already burning."],
	"place_stands": ["Здесь стоит старая постройка. Её не снести.", "An old building stands here. It cannot be removed."],
	"chest_empty": ["Этот сундук уже пуст.", "This chest is already empty."],
	"chest_no_room": ["На земле слишком много вещей. Соберите что-нибудь и откройте сундук снова.", "Too many things lie on the ground. Pick some up and open the chest again."],
	"trader_tended": ["Коробейник спасён. Он отдал вам товары и украшение, подберите их с земли.", "The peddler is saved. Pick up the goods and the trinket he gave you."],
	"trader_needs_bandage": ["Коробейнику нужен бинт или снадобье. Бинт делается в инвентаре: 2 волокна и 1 трава.", "The peddler needs a bandage or a remedy. Craft a bandage in the inventory: 2 fiber and 1 herb."],
	"trader_joined": ["Коробейник идёт жить в деревню. Каждое утро он будет приносить товар на общий склад.", "The peddler is on his way to live in the village. He will bring goods to the shared warehouse every morning."],
	"refugee_welcomed": ["Беженец принят и идёт к своему дому. Он появится в книге у алтаря.", "The refugee is taken in and walks to the new home. You will find them in the altar ledger."],
	"refugee_gone": ["Беженцы уже уходят.", "The refugees are already leaving."],
	"guest_beds": ["Нет свободной избы. Достройте избу поселенца и позовите снова.", "There is no free cottage. Finish a settler’s cottage and ask again."],
	"guest_limit": ["Деревня больше никого не вместит.", "The village cannot hold any more people."],
	"guest_no_yard": ["Сначала достройте вечевой двор.", "Finish the council yard first."],
	"guest_no_path": ["К свободной избе не пройти. Откройте ворота или освободите проход.", "There is no way to the free cottage. Open the gate or clear a passage."],
	"trader_gone": ["Помощь здесь уже не нужна.", "Nobody needs help here any more."],
	"rescue_found_first": ["Человек свободен. Он ждёт, когда вы достроите вечевой двор.", "The person is free and will wait for your council yard to be completed."],
	"rescue_needs_home": ["Человек свободен. Достройте избу поселенца, чтобы он смог поселиться.", "The person is free. Finish a settler’s cottage to give them a home."],
	"rescue_beds": ["Человек свободен и ждёт свободного места в поселении.", "The person is free and waiting for housing to become available."],
	"rescue_no_path": ["Человек свободен. Освободите проход в поселение.", "The person is free. Clear a route to the settlement."],
	"near_altar": ["Подойдите вплотную к книге у входа на вечевой двор.", "Move next to the ledger at the council yard entrance."],
	"near_resident": ["Подойдите ближе к жителю.", "Move closer to the resident."],
	"task_assigned": ["Поручение назначено.", "Assignment set."],
	"task_pending": ["Житель разгрузит припасы перед сменой поручения.", "The resident will unload their supplies before changing tasks."],
	"task_cancelled": ["Поручение отменено.", "Assignment cancelled."],
	"gear_enabled": ["Житель будет самостоятельно пополнять снаряжение.", "The resident will maintain their own equipment."],
	"gear_disabled": ["Самостоятельное пополнение снаряжения отключено.", "Automatic equipment maintenance is off."],
	"task_active": ["Сначала измените или отмените поручение в книге поселения.", "Change or cancel the assignment in the settlement ledger first."],
	"invalid_task": ["Проверьте параметры поручения и выберите доступную цель.", "Check the assignment and choose an available target."],
	"needs_warehouse": ["Постройте мирской амбар.", "Build a village storehouse first."],
	"not_your_house": ["Это чужой дом. Вещи в нём берёт только хозяин.", "This is someone else’s house. Only its keeper can take things."],
	"near_warehouse": ["Подойдите к своему хранилищу.", "Move closer to your storage."],
	"nothing_moved": ["Ресурсы закончились или нет места.", "No resources available or storage is full."],
	"tired": ["Не хватает выносливости.", "Not enough stamina."],
	"in_water": ["В воде это не получится.", "This does not work in water."],
	"skill_gained": ["Умение изучено.", "Skill learned."],
	"skill_learned": ["Это умение уже изучено полностью.", "This skill is already complete."],
	"skill_locked": ["Сначала вложите два очка в эту ветвь.", "Spend two points in this branch first."],
	"skill_points": ["Нет очков умений. Они приходят с новым уровнем.", "No skill points. They come with a new level."],
	"skill_unknown": ["Герой ещё не изучил это умение.", "The hero has not learned this skill yet."],
	"skill_resting": ["Умение ещё не готово.", "The skill is not ready yet."],
	"skills_forgotten": ["Умения забыты, очки вернулись.", "Skills forgotten. The points are back."],
	"no_skills": ["Забывать пока нечего.", "There is nothing to forget yet."],
	"in_combat": ["Сначала выйдите из боя.", "Leave the fight first."],
	"whirl_weapon": ["Для вихря возьмите в руки оружие ближнего боя.", "Hold a melee weapon to use the whirlwind."],
	"fallen": ["Вы ранены. Дождитесь друга.", "You are down. Wait for a friend."],
	"lifting": ["Вы поднимаете друга. Стойте рядом.", "You are helping a friend up. Stay close."],
	"lift_stopped": ["Вы отпустили друга.", "You let go of your friend."],
	"lift_far": ["Подойдите к другу ближе.", "Move closer to your friend."],
	"lift_late": ["Друга уже не нужно поднимать.", "Your friend no longer needs help."],
	"in_snow": ["Сначала выберитесь из сугроба.", "Get out of the snowdrift first."],
	"miss": ["Промах.", "Miss."],
	"tar_lit": ["Смола загорелась. Не подходите к огню.", "The tar is on fire. Stay away from the flames."],
	"tar_burns": ["Эта смола уже горит.", "This tar is already burning."],
	"building_allied": ["Это постройка вашего поселения.", "This structure belongs to your settlement."],
	"no_arrows": ["У вас нет стрел.", "You have no arrows."],
	"bow_not_ready": ["Удерживайте ЛКМ до полного натяжения.", "Hold LMB until the bow is fully drawn."],
	"animal_hit": ["Животное ранено.", "The animal is wounded."],
	"animal_killed": ["Животное добыто. Подберите припасы с земли.", "Animal hunted. Pick up its drops."],
	"bandit_hit": ["Серый Плащ ранен.", "The Greycloak is wounded."],
	"bandit_blocked": ["Щит принял удар. Зайдите ему за спину.", "The shield took the blow. Get behind him."],
	"elshibek_beaten": ["Елшибек сел отдохнуть. Через час он снова встанет.", "Elshibek sits down to rest. In an hour he will be up again."],
	"elshibek_up": ["Елшибек уже на ногах.", "Elshibek is already on his feet."],
	"elshibek_talks": ["", ""],
	"bandit_defeated": ["Серый Плащ повержен.", "The Greycloak has fallen."],
	"engine_hit": ["Щепки летят от осадной машины.", "Splinters fly from the siege engine."],
	"engine_broken": ["Осадная машина разбита.", "The siege engine is broken."],
	"clan_joined": ["Поселение вступило в клан.", "The settlement has joined the clan."],
	"clan_taken": ["Поселение уже выбрало клан.", "The settlement already has a clan."],
	"clan_required": ["Сначала выберите клан.", "Choose a clan first."],
	"fighter_hired": ["Боец клана пришёл в поселение.", "A clan fighter has come to the settlement."],
	"fighter_limit": ["Новый боец придёт, когда вы отобьёте больше набегов.", "Another fighter will come once you repel more raids."],
	"no_path": ["К участку нет прохода.", "No path leads to that tile."],
	"ordered": ["Приказ принят.", "Order received."],
	"invalid_slot": ["Выберите ячейку с предметом.", "Select a slot containing an item."],
	"invalid_amount": ["Укажите допустимое количество.", "Enter a valid amount."],
	"bag_full": ["В сумке не хватает свободных ячеек или места в стопках этого предмета.", "There is not enough room in empty slots or stacks of this item."],
	"ground_full": ["Здесь слишком много предметов. Подберите часть и попробуйте снова.", "Too many items on the ground. Pick some up and try again."],
	"not_your_pack": ["Это чужой рюкзак. Забрать его может только хозяин.", "This backpack belongs to someone else. Only its owner can take it."],
	"drop_missing": ["Предмет уже подобрали.", "The item has already been picked up."],
	"tool_required": ["Выберите лопату на панели быстрого доступа.", "Select the shovel on the hotbar."],
	"already_dug": ["Здесь уже копали. Выберите другую клетку.", "This tile has been dug. Try another one."],
	"trench_started": ["Копаем ров. Одна клетка — 30 секунд, вдвоём 15.", "Digging a trench. One tile takes 30 seconds, or 15 for two."],
	"trench_filling": ["Засыпаем ров. Это займёт 30 секунд, вдвоём 15.", "Filling in the trench. This takes 30 seconds, or 15 for two."],
	"dig_dry": ["Начните у воды: копать можно рядом с водой, готовым рвом или его разметкой.", "Start at the water: dig a tile next to water or next to a finished trench."],
	"trench_marked": ["Размечено клеток рва: %s. Свободные жители выкопают их сами, а рядом с разметкой с лопатой в руках копаете и вы.", "Trench tiles marked: %s. Free residents will dig them, and so will you when you stand beside them with a shovel."],
	"trench_fill_marked": ["Размечено клеток на засыпку: %s. Свободные жители засыпают их сами, а рядом с разметкой с лопатой в руках помогаете и вы.", "Trench tiles marked for filling: %s. Free residents will fill them in, and so will you when you stand beside them with a shovel."],
	"trench_unmarked": ["Разметка рва убрана.", "The trench marks are gone."],
	"trench_line_too_long": ["За один раз можно разметить до 16 клеток рва.", "One line can mark up to 16 trench tiles."],
	"dig_ground": ["Здесь ров не выкопать.", "A trench cannot be dug here."],
	"dig_underfoot": ["Вы стоите на этой клетке. Отойдите на соседнюю.", "You are standing on this tile. Step off it first."],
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
	"stored": ["В хранилище перенесено %s ед.", "Stored %s items."],
	"withdrawn": ["Из хранилища получено %s ед.", "Withdrew %s items."],
	"out_of_bounds": ["Площадка выходит за границу мира.", "The footprint extends beyond the world."],
	"overlap_building": ["Площадка пересекает постройку или стройплощадку.", "The footprint overlaps a building or construction site."],
	"blocked_entrance": ["Оставьте свободный проход ко входу.", "Leave a walkable route to the entrance."],
	"fence_in_doorway": ["Здесь дверь постройки. Поставьте забор на клетку дальше.", "This is the doorway of a building. Put the fence one tile further."],
	"fence_no_side": ["К этой секции не подойти ни с одной стороны.", "This section has no free side to work from."],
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
	"meal_eaten": ["Еда восполняет сытость и восстанавливает силы.", "Food replenishes satiety and stamina."],
}

class BowReticle extends Control:
	const CENTER := Vector2(28, 28)
	var tension := 0.0

	func show_tension(cursor: Vector2, amount: float) -> void:
		position = cursor - CENTER
		if tension != amount:
			tension = amount
			queue_redraw()
		show()

	func _draw() -> void:
		var color := Color("ffe4a6") if tension >= 1.0 else Color("e5eddf")
		var shadow := Color("161912ee")
		var outer := 17.0
		draw_arc(CENTER, outer, 0.0, TAU, 40, shadow, 4.5, true)
		if tension > 0.0:
			draw_arc(CENTER, outer, -PI / 2.0, TAU * tension - PI / 2.0, 40, color, 2.5, true)
		for axis: Vector2 in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
			var inner := CENTER + axis * lerpf(10.0, 5.0, tension)
			var tip := CENTER + axis * 13.0
			draw_line(inner, tip, shadow, 4.0, true)
			draw_line(inner, tip, color, 2.0, true)
		draw_circle(CENTER, 2.5, shadow, true, -1.0, true)
		draw_circle(CENTER, 1.25, color, true, -1.0, true)


var session: Node
var options: Dictionary
var language := "ru"
var own_id := ""
var frame := {}
var world: RefCounted
var view: Node3D
var hud: Control
var raid_reward_view: Control
## The tree with the arrow on the ground.
var felling := Vector2i.MAX
var inventory_view: Control
var chest_view: Control
var resident_book: Control
var resident_inventory_view: Control
var clan_view: Control
var hero_view: Control
var clan_offered := false
## The clan is being chosen from the ledger, which opens again afterwards.
var clan_from_book := false
var raid_warned := ""
var known_captive_camps: Array[String] = []
var known_refugees := {}
var known_places := {}
var known_village := {}
var known_boons := {}
## Results of the map events that the player has heard of, empty while an event lasts.
var known_events := {}
var observed_season := ""
# What the client last told about the ice: that it bears people or that it melts.
var observed_ice := ""
var ice_warned_at := -INF
var observed_winter := {}
var winter_warned := -1
var blizzard_seen := -1
var storm_seen := -1
var house_burning := false
var resident_zone_selecting := false
var strategy_before_zone := false
var layer: CanvasLayer
var menu: Control
var camera_anchor := Vector2.ZERO
var strategy := false
var panel := ""
var selected_build := ""
var demolishing := false
var demolish_asked := ""
var demolish_asked_msec := 0
var build_turns := 0
var selection_start := Vector2.INF
var selection_box: Panel
var bow_reticle: BowReticle
var bow_gesture := 0
var bow_started_msec := -1
var bow_slot := -1
var bow_cancelled_right := false
var active_building := ""
var active_storage_id := ""
var active_resident_id := ""
var observed_raid_id := ""
var observed_raid_state := ""
var observed_bosses: Array[String] = []
var observed_engines := {}
var pointer_position := Vector2.INF
var interaction_mark: Array[String] = ["", ""]
var preview_cell := Vector2i(1000000, 1000000)
var preview_kind := ""
var preview_turns := -1
var preview_code := ""
var fence_drag_start := Vector2i.MAX
var fence_drag_id := 0
var fence_horizontal_first := true
var fence_preview_stamp := []
var fence_preview_reason := ""
var frame_serial := 0
var preview_serial := -1
var trench_drag_start := Vector2i.MAX
var trench_drag_id := 0
var trench_line_stamp := []
var trench_line_code := ""
var trench_cell := Vector2i.MAX
var trench_serial := -1
var trench_code := ""
var move_time := 0.0
var move_sent := []
var prediction := PlayerPrediction.new()
var joining := false
var connecting_after_bind_failure := false
var join_timeout: Timer
var settings: Node
var settings_view: Control
var pause_view: Control
var prologue_view: Control
var tutorial: Control
var audio: Node
var overlay: CanvasLayer
var death_screen := DeathScreen.new()
var game_over_screen := GameOverScreen.new()
var fallen_view: Control
var fps_label: Label
var fps_elapsed := 0.0
var camera_multiplier := 1.0
# The wheel button is held and the pointer turns the camera.
var turning := false
var quitting := false
var starter_hint_active := true
var profiles := Profiles.new()
var after_character: Callable
var retry_guest: Callable
var guest_target := {}
var rejoining := false
var quiet_link := 0.0
var quiet_notice_at := QUIET_LINK_SECONDS
var guest_needs_character := false
var pending_host := {}
var discovery_active := false
var porthole := PortholeTunnel.new()
var porthole_setup := PortholeSetup.new()
var porthole_role := ""
var porthole_bind_ip := ""
var porthole_join_invite := ""
var porthole_host_invite := ""
var porthole_host_status := ""
var steam := SteamLink.new()
var steam_status := ""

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
	session.lobby_updated.connect(_lobby_updated)
	add_child(porthole)
	porthole.ready_to_host.connect(_porthole_host_ready)
	porthole.ready_to_join.connect(_porthole_guest_ready)
	porthole.failed.connect(_porthole_failed)
	add_child(steam)
	steam.ready_to_join.connect(_steam_guest_ready)
	steam.failed.connect(_steam_failed)
	steam.invited.connect(_steam_invited)
	steam.join_asked.connect(_steam_join_asked)
	steam.friends_changed.connect(_update_steam_menu)
	add_child(porthole_setup)
	porthole_setup.finished.connect(_porthole_setup_finished)
	join_timeout = Timer.new()
	join_timeout.one_shot = true
	join_timeout.wait_time = 10.0
	join_timeout.timeout.connect(func() -> void:
		if joining:
			session.close()
			_disconnected("unreachable")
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
	show_menu()
	var local := options.has("local")
	if local or options.has("connect"):
		start_join(str(options.get("address", "127.0.0.1")), int(options.get("port", session.default_port())),
			str(options.get("name", loc("Выживший", "Survivor"))), str(options.get("profile", "default")), local)

func _build_overlays() -> void:
	overlay = CanvasLayer.new()
	overlay.layer = 10
	add_child(overlay)
	selection_box = Panel.new()
	selection_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var selection_style := StyleBoxFlat.new()
	selection_style.bg_color = Color("eac87928")
	selection_style.border_color = Color("eac879")
	selection_style.set_border_width_all(1)
	selection_style.set_corner_radius_all(6)
	selection_box.add_theme_stylebox_override("panel", selection_style)
	selection_box.hide()
	overlay.add_child(selection_box)
	bow_reticle = BowReticle.new()
	bow_reticle.name = "BowReticle"
	bow_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bow_reticle.size = BowReticle.CENTER * 2.0
	bow_reticle.hide()
	overlay.add_child(bow_reticle)
	prologue_view = PrologueUI.new()
	overlay.add_child(prologue_view)
	prologue_view.setup(language)
	prologue_view.answered.connect(_training_answered)
	prologue_view.wake_requested.connect(func() -> void: session.send_action("wake_up"))
	prologue_view.finished.connect(_prologue_finished)
	tutorial = Tutorial.new()
	layer.add_child(tutorial)
	tutorial.setup(self, language)
	tutorial.finished.connect(_update_starter_hint)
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
	fps_label.offset_left = -200.0
	fps_label.offset_top = 80.0
	fps_label.offset_right = 200.0
	fps_label.offset_bottom = 105.0
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps_label.add_theme_color_override("font_outline_color", Color("#111711"))
	fps_label.add_theme_constant_override("outline_size", 5)
	overlay.add_child(death_screen)
	overlay.add_child(game_over_screen)
	game_over_screen.menu_requested.connect(_pause_action.bind("menu"))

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
		hero_view.set_bindings(key_labels)
		_update_starter_hint()
	if is_instance_valid(view):
		view.set_display_preferences(prefs.effects, prefs.reduce_motion, key_labels.interact, prefs.merged({"world_share": settings.world_share()}))

func _settings_changed(prefs: Dictionary) -> void:
	var next_language: String = prefs.language
	if next_language != language:
		language = next_language
		pause_view.set_language(language)
		prologue_view.set_language(language)
		tutorial.set_language(language)
		if is_instance_valid(menu):
			menu.set_language(language)
			_update_porthole_menu()
			_update_steam_menu()
		if is_instance_valid(view):
			view.set_language(language)
			_build_hud()
	_sync_preferences()

func _process(delta: float) -> void:
	fps_elapsed += delta
	if fps_elapsed >= 0.35:
		fps_elapsed = 0.0
		fps_label.text = "%d FPS" % Engine.get_frames_per_second() + _link_summary()

func _link_summary() -> String:
	var ping: int = session.ping_ms() if not frame.is_empty() else -1
	if ping < 0:
		return ""
	var text := loc(" · пинг %d мс", " · ping %d ms") % ping
	if porthole.relayed:
		text += loc(" · через ретранслятор", " · relayed")
	return text

func _key_labels(keys: Dictionary) -> Dictionary:
	var labels := {}
	for action in keys:
		labels[action] = OS.get_keycode_string(int(keys[action]))
	return labels

func show_menu(reason := "") -> void:
	_stop_tunnels()
	_cancel_strategy_drag()
	_end_bow_draw()
	death_screen.dismiss()
	game_over_screen.dismiss()
	bow_cancelled_right = false
	pause_view.hide()
	prologue_view.cancel()
	tutorial.dismiss()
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
		fallen_view = null
		chest_view = null
		resident_book = null
		resident_inventory_view = null
		clan_view = null
		hero_view = null
	if not is_instance_valid(menu):
		menu = LaunchMenu.new()
		menu.setup(language)
		layer.add_child(menu)
		menu.character_requested.connect(_start_game_mode)
		menu.network_page_requested.connect(_show_network_setup)
		menu.character_edit_requested.connect(_edit_character)
		menu.character_confirmed.connect(_character_confirmed)
		menu.world_requested.connect(_world_requested)
		menu.world_delete_requested.connect(_delete_world)
		menu.continue_requested.connect(_show_saved_worlds)
		menu.rejoin_requested.connect(_rejoin)
		menu.server_requested.connect(_reserve_server)
		menu.lobby_enter_requested.connect(_enter_lobby_world)
		menu.lobby_left.connect(_leave_lobby)
		menu.network_join_requested.connect(_join_from_creator)
		menu.porthole_join_requested.connect(_join_porthole)
		menu.porthole_download_requested.connect(_setup_porthole)
		menu.steam_join_requested.connect(_join_steam)
		menu.steam_invite_requested.connect(_invite_steam_friend)
		menu.discovery_requested.connect(_refresh_discovery)
		menu.page_changed.connect(_menu_page_changed)
		menu.language_changed.connect(change_language)
		menu.settings_requested.connect(_open_settings)
		menu.exit_requested.connect(_quit_client)
	menu.set_continue_available(not profiles.list_worlds("continue").is_empty())
	menu.set_rejoin_available(not LastServer.recall().is_empty())
	menu.show_title_screen()
	menu.set_status(reason, false)
	frame = {}
	own_id = ""
	panel = ""
	selected_build = ""
	demolishing = false
	resident_zone_selecting = false
	active_building = ""
	active_storage_id = ""
	active_resident_id = ""
	observed_raid_id = ""
	observed_raid_state = ""
	observed_bosses.clear()
	observed_engines.clear()
	raid_warned = ""
	known_captive_camps.clear()
	known_refugees = {}
	known_places = {}
	known_village = {}
	known_boons = {}
	known_events.clear()
	observed_season = ""
	observed_ice = ""
	ice_warned_at = -INF
	observed_winter = {}
	winter_warned = -1
	blizzard_seen = -1
	storm_seen = -1
	house_burning = false
	clan_offered = false
	preview_kind = ""
	fence_drag_start = Vector2i.MAX
	trench_drag_start = Vector2i.MAX
	strategy = false
	starter_hint_active = true

## A new game starts with the hero. The world is chosen after that.
func _start_game_mode(mode: String) -> void:
	_edit_character(mode, _open_game_mode.bind(mode))

func _open_game_mode(mode: String) -> void:
	if joining:
		return
	if mode == "solo":
		stop_discovery()
		menu.show_worlds("solo", profiles.list_worlds("solo"))
	elif mode == "network":
		_show_network_setup()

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
	if page != "network" and porthole_role.is_empty():
		porthole_join_invite = ""
	_update_porthole_menu()
	if page == "network" and DisplayServer.get_name() != "headless":
		steam.start()
	_update_steam_menu()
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
	stop_discovery()
	var error_text: String = session.host_named(record.title, bind_ip, port, details.name, details.token, details.appearance,
		Profiles.world_path(record), int(record.seed))
	if not error_text.is_empty():
		menu.set_status(message(error_text), false)
		_refresh_discovery()
		return
	pending_host = record
	porthole_bind_ip = bind_ip
	_start_porthole_host()
	if steam.active():
		steam_status = "steam_opening"
		steam.start_host(record.title, bind_ip, port)
	_update_steam_menu()

func _update_porthole_menu() -> void:
	if not is_instance_valid(menu):
		return
	menu.set_porthole_available(porthole.available() or not PortholeTunnel.supported())
	var status := "" if porthole_host_status.is_empty() else message(porthole_host_status)
	menu.set_porthole_invite(porthole_host_invite, status)

func _setup_porthole() -> void:
	if not PortholeTunnel.supported():
		menu.set_status(message("porthole_unsupported"), false)
		return
	if menu.page == "lobby" and session.server_mode:
		porthole_host_status = "porthole_installing"
		_update_porthole_menu()
	else:
		menu.set_status(message("porthole_installing"), false)
	if not porthole_setup.is_installing():
		porthole_setup.install()

func _porthole_setup_finished(success: bool) -> void:
	if quitting or not is_instance_valid(menu):
		return
	if menu.page == "lobby" and session.server_mode:
		if success:
			_start_porthole_host()
		else:
			porthole_host_status = "porthole_install_failed"
			_update_porthole_menu()
	elif menu.page == "network" and not joining:
		_update_porthole_menu()
		if success and not porthole_join_invite.is_empty():
			_connect_porthole_invite()
		else:
			porthole_join_invite = ""
			menu.set_status(message("porthole_installed" if success else "porthole_install_failed"), false)

func _start_porthole_host() -> void:
	if not porthole_role.is_empty() or not PortholeTunnel.supported() or session.hosted_server.is_empty():
		return
	if not porthole.available():
		porthole_host_status = "porthole_installing" if porthole_setup.is_installing() else "porthole_unavailable"
		_update_porthole_menu()
		return
	porthole_role = "host"
	porthole_host_status = "porthole_opening"
	_update_porthole_menu()
	porthole.start_host(porthole_bind_ip, int(session.hosted_server.port))

func _porthole_host_ready(invite: String) -> void:
	if porthole_role == "host":
		porthole_host_invite = invite
		porthole_host_status = ""
		_update_porthole_menu()

func _join_porthole(invite: String) -> void:
	if joining:
		return
	if not PortholeTunnel.valid_invite(invite):
		menu.set_status(message("porthole_invalid_invite"), false)
		return
	porthole_join_invite = invite
	if porthole.available():
		_connect_porthole_invite()
	else:
		_setup_porthole()

func _connect_porthole_invite() -> void:
	porthole_role = "guest"
	joining = true
	stop_discovery()
	menu.set_status(message("porthole_connecting"), true)
	porthole.start_join(porthole_join_invite)

func _porthole_guest_ready(port: int) -> void:
	if porthole_role != "guest" or porthole_join_invite.is_empty():
		return
	joining = false
	_join_from_creator("127.0.0.1", port, porthole_join_invite)

func _porthole_failed(reason: String) -> void:
	var role := porthole_role
	_stop_porthole()
	if quitting:
		return
	if role == "host":
		porthole_host_status = reason
		if is_instance_valid(hud):
			hud.notify(message(reason))
		_update_porthole_menu()
	elif role == "guest":
		session.close(false)
		_disconnected(reason)

func _update_steam_menu() -> void:
	if not is_instance_valid(menu):
		return
	menu.set_steam_worlds(steam.worlds())
	menu.set_steam_note("" if steam.problem.is_empty() else message(steam.problem))
	var open: bool = steam.role == "host" and steam.lobby != 0
	if open and steam_status == "steam_opening":
		steam_status = "steam_open"
	var status: String = steam_status if not steam_status.is_empty() else steam.problem
	menu.set_steam_friends(steam.friends(), open, "" if status.is_empty() else message(status))

func _invite_steam_friend(friend: int) -> void:
	menu.set_status(message("steam_invited" if steam.invite(friend) else "steam_lobby_failed"), false)

func _join_steam(id: String) -> void:
	if joining:
		return
	if not steam.start():
		rejoining = false
		_update_steam_menu()
		menu.set_status(message(steam.problem), false)
		return
	if not SteamLink.valid_lobby(id):
		menu.set_status(message("steam_no_worlds" if id.is_empty() else "steam_lobby_closed"), false)
		return
	joining = true
	stop_discovery()
	guest_target = {"steam": id}
	menu.set_status(message("steam_connecting"), true)
	steam.start_join(id.to_int())

func _steam_guest_ready(port: int) -> void:
	if steam.role != "guest":
		return
	joining = false
	_join_from_creator(SteamLink.LOCAL_ADDRESS, port, "", str(steam.lobby))

func _steam_failed(reason: String) -> void:
	if quitting:
		return
	if session.server_mode:
		steam_status = reason
		_update_steam_menu()
	else:
		session.close(false)
		_disconnected(reason)

func _steam_invited(friend: String, id: int) -> void:
	if is_instance_valid(menu) and menu.page == "network" and not joining:
		menu.address.text = SteamLink.INVITE_PREFIX + str(id)
		menu.set_status(loc("%s зовёт вас в свой мир. Нажмите «Подключиться».", "%s invites you to their world. Press Connect.") % friend, false)
	elif is_instance_valid(hud):
		hud.notify(loc("%s зовёт вас в свой мир через Steam.", "%s invites you to their world on Steam.") % friend)

# The player has already agreed in the Steam window.
func _steam_join_asked(id: int) -> void:
	if is_instance_valid(menu) and menu.page != "lobby" and not joining:
		menu.show_network_page()
		_join_steam(str(id))
	elif is_instance_valid(hud):
		hud.notify(loc("Выйдите в главное меню, чтобы войти в мир друга.", "Leave to the main menu to join your friend's world."))

func _stop_tunnels() -> void:
	_stop_porthole()
	steam.stop()
	steam_status = ""

func _stop_porthole() -> void:
	porthole.stop()
	porthole_role = ""
	porthole_bind_ip = ""
	porthole_join_invite = ""
	porthole_host_invite = ""
	porthole_host_status = ""

func _lobby_updated(state: Dictionary) -> void:
	if not is_instance_valid(menu):
		return
	if menu.page != "lobby":
		join_timeout.stop()
		joining = false
	var endpoint := ""
	if bool(state.host) and not session.hosted_server.is_empty():
		var server: Dictionary = session.hosted_server
		endpoint = "%s:%d" % [server.address, server.port]
	menu.show_lobby(state, endpoint)
	_update_porthole_menu()
	if rejoining:
		rejoining = false
		if bool(state.started):
			_enter_lobby_world()

func _enter_lobby_world() -> void:
	if joining or session.lobby_state.is_empty():
		return
	if session.server_mode:
		if not pending_host.is_empty() and not save_new_world(pending_host):
			return
		if not session.confirm_host_start():
			_disconnected("unreachable")
			return
		pending_host = {}
	elif session.lobby_state.started:
		session.enter_running_world()
	else:
		return
	joining = true
	menu.set_status(loc("Открываем сетевой мир…", "Opening the multiplayer world…"), true)
	join_timeout.start(10.0)

func _leave_lobby() -> void:
	_stop_tunnels()
	session.close(false)
	join_timeout.stop()
	pending_host = {}
	retry_guest = Callable()
	guest_target = {}
	rejoining = false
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

func _join_from_creator(address: String, port: int, invite := "", steam_lobby := "") -> void:
	if joining:
		return
	address = address.strip_edges()
	if address.is_empty() or port < 1 or port > 65535:
		menu.set_status(message("unreachable"), false)
		return
	porthole_join_invite = ""
	if not steam_lobby.is_empty():
		retry_guest = _join_steam.bind(steam_lobby)
		guest_target = {"steam": steam_lobby}
	elif invite.is_empty():
		retry_guest = _join_from_creator.bind(address, port)
		guest_target = {"address": address, "port": port}
	else:
		retry_guest = _join_porthole.bind(invite)
		guest_target = {"invite": invite}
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

func _rejoin() -> void:
	var target := LastServer.recall()
	if joining:
		return
	if target.is_empty():
		menu.set_rejoin_available(false)
		return
	rejoining = true
	if target.has("steam"):
		_join_steam(target.steam)
	elif target.has("invite"):
		_join_porthole(target.invite)
	else:
		_join_from_creator(target.address, target.port)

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

func _exit_tree() -> void:
	if is_instance_valid(session) and session.is_inside_tree() and session.server_mode:
		session.close()

func _welcomed(id: String, seed: int) -> void:
	join_timeout.stop()
	stop_discovery()
	joining = false
	retry_guest = Callable()
	rejoining = false
	quiet_link = 0.0
	quiet_notice_at = QUIET_LINK_SECONDS
	if session.server_mode:
		LastServer.forget()
	elif not guest_target.is_empty():
		LastServer.remember(guest_target)
	guest_needs_character = false
	connecting_after_bind_failure = false
	own_id = id
	world = World.new(seed, int(session.world_layout))
	var overview := MapChart.Overview.new(world)
	prediction.setup(world)
	if is_instance_valid(menu):
		layer.remove_child(menu)
		menu.queue_free()
		menu = null
	view = WorldScene.instantiate() as Node3D
	add_child(view)
	view.setup(world, language, not session.multiplayer.multiplayer_peer is OfflineMultiplayerPeer)
	GraphicsOverhaul.apply(view)
	view.prepare_battle()
	audio.set_in_world(true)
	audio.field = view.sounds
	_build_hud()
	hud.main_map.install_overview(world, overview.finish())
	_sync_preferences()
	prologue_view.cover()
	inventory_view.prepare_pages()

func _build_hud() -> void:
	if is_instance_valid(hud):
		layer.remove_child(hud)
		hud.queue_free()
	var hud_script: Script = load("res://scripts/game_ui.gd")
	hud = Control.new()
	hud.set_script(hud_script)
	layer.add_child(hud)
	layer.move_child(tutorial, -1)
	hud.visible = not prologue_view.active
	hud.setup(language)
	hud.ui_action.connect(_ui_action)
	fallen_view = FallenUI.new()
	hud.add_child(fallen_view)
	hud.move_child(fallen_view, 0)
	fallen_view.setup(language)
	fallen_view.place_of = view.above_fallen
	fallen_view.camera = view.camera
	fallen_view.gave_up.connect(func() -> void: session.send_action("give_up"))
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
	chest_view.home_store_requested.connect(_home_store)
	chest_view.rest_requested.connect(func() -> void: session.send_action("use_building", [active_storage_id, "rest"]))
	chest_view.closed.connect(func() -> void:
		if panel == "storage":
			toggle_panel(""))
	resident_book = ResidentBookUI.new()
	hud.add_child(resident_book)
	resident_book.setup(language)
	resident_book.action_requested.connect(_resident_action)
	resident_book.close_requested.connect(func() -> void: toggle_panel(""))
	resident_book.zone_requested.connect(_start_resident_zone)
	resident_book.fighter_requested.connect(_resident_action.bind("hire_fighter", []))
	resident_book.clan_requested.connect(func() -> void:
		toggle_panel("clan")
		clan_from_book = true)
	resident_inventory_view = ResidentInventoryUI.new()
	hud.add_child(resident_inventory_view)
	resident_inventory_view.setup(language)
	resident_inventory_view.action_requested.connect(_resident_inventory_action)
	resident_inventory_view.close_requested.connect(func() -> void:
		if panel == "resident_inventory":
			toggle_panel(""))
	hero_view = HeroUI.new()
	hud.add_child(hero_view)
	hero_view.setup(language)
	hero_view.learned.connect(func(skill: String) -> void: session.send_action("learn_skill", [skill]))
	hero_view.forgotten.connect(func() -> void: session.send_action("forget_skills"))
	hero_view.close_requested.connect(func() -> void:
		if panel == "hero":
			toggle_panel(""))
	raid_reward_view = RaidRewardUI.new()
	hud.add_child(raid_reward_view)
	raid_reward_view.setup(language)
	raid_reward_view.selected.connect(func(id: String, perk: String) -> void: session.send_action("choose_raid_reward", [id, perk]))
	if not frame.is_empty():
		raid_reward_view.refresh(frame.get("raid_reward", {}), own_id, frame.get("raid_report", {}))
	clan_view = ClanUI.new()
	hud.add_child(clan_view)
	clan_view.setup(language)
	clan_view.chosen.connect(func(clan: String) -> void: session.send_action("choose_clan", [clan]))
	clan_view.close_requested.connect(func() -> void:
		if panel == "clan":
			_close_clan())
	if not frame.is_empty():
		clan_view.refresh(frame)
		clan_view.visible = panel == "clan"
		hero_view.refresh(player_record())
		hero_view.visible = panel == "hero"
		hud.refresh(frame, own_id)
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
		if panel == "resident_inventory":
			_refresh_resident_inventory()
			resident_inventory_view.visible = panel == "resident_inventory"

func _snapshot(next: Dictionary) -> void:
	if own_id.is_empty() or not next.get("players", {}).has(own_id):
		return
	var initial := frame.is_empty()
	var previous := player_record()
	var previous_owner := settlement_owner()
	var was_rebuilding := bool(frame.get("center_rebuild_required", false))
	var lay: Dictionary = frame.get("fallen", {})
	var stood: Dictionary = frame.get("players", {})
	var worked_on := str(frame.get("manual_work", ""))
	frame = next
	frame_serial += 1
	if quiet_notice_at > QUIET_LINK_SECONDS:
		hud.notify(loc("Связь восстановлена.", "The connection is back."))
	quiet_link = 0.0
	quiet_notice_at = QUIET_LINK_SECONDS
	var rebuilding := bool(frame.get("center_rebuild_required", false))
	var same_settlement := previous_owner == settlement_owner()
	if rebuilding and not selected_build.is_empty():
		var design: Resource = Economy.BUILDINGS.get(selected_build)
		if design != null and not Placement.progression_code(frame, design).is_empty():
			clear_build()
	var current := player_record()
	var respawned := int(current.get("respawns", 0)) > int(previous.get("respawns", 0))
	if bow_started_msec >= 0 and (respawned or not _can_draw_bow() or int(frame.get("equipped", -1)) != bow_slot):
		_end_bow_draw()
	var took_damage := not initial and (respawned or float(current.get("health", 100)) < float(previous.get("health", 100)))
	var took_hit := took_damage
	if not initial and current.has("combat_hits"):
		took_hit = int(current.combat_hits) > int(previous.get("combat_hits", current.combat_hits))
	# Hunger and cold hurt too, but only a blow is heard.
	if took_hit and not (current.get("block", false) and not respawned):
		audio.play_cue("hit")
	if initial or respawned:
		camera_anchor = player_position()
		view.snap_focus(camera_anchor)
		if not initial:
			_show_death(current)
	var dug: Dictionary = previous.get("digging", {})
	var was_trench: bool = not dug.is_empty() and world.is_trench(dug.cell)
	var river: Dictionary = view.river.states
	view.set_snapshot(frame, own_id)
	_observe_river(river, frame.get("river", {}))
	if not dug.is_empty() and world.is_trench(dug.cell) != was_trench:
		hud.notify(loc("Ров засыпан.", "The trench is filled in.") if was_trench \
			else loc("Клетка выкопана, вода пошла. Копайте следующую рядом.", "The tile is dug and water flows in. Dig the next one beside it."))
	if frame.get("game_over", {}).is_empty():
		_observe_prologue(current, initial)
	if not session.server_mode:
		prediction.observe(frame, current)
	_observe_house_fire()
	_observe_repair(worked_on)
	hud.set_weather(view.weather.kind, Calendar.is_night(float(frame.get("calendar_time", 0.0))))
	audio.observe_world_sounds(frame.get("sound_events", []), player_position(), initial)
	hud.refresh(frame, own_id)
	_observe_fallen(lay, stood, initial)
	var raid: Dictionary = frame.get("raid", {})
	var over: bool = not frame.get("game_over", {}).is_empty()
	var raid_on_our_settlement: bool = not over and raid.get("state") == "active" and raid.get("owner") == settlement_owner()
	# A host of an older version does not tell when the fight begins.
	var fighting: bool = raid_on_our_settlement and raid.get("engaged", true)
	audio.observe_danger(_raid_nears(raid) or (raid_on_our_settlement and not fighting), fighting, took_hit, float(frame.get("game_time", 0.0)))
	hud.warn_of_raid(_raid_countdown(raid) if _raid_nears(raid) else -1.0, raid.get("post", false))
	_observe_raid(raid)
	if is_instance_valid(raid_reward_view):
		raid_reward_view.refresh(frame.get("raid_reward", {}), own_id, frame.get("raid_report", {}))
	_observe_season()
	_observe_ice(current)
	_observe_captives(initial)
	_observe_refugees()
	_observe_events(initial)
	hud.set_map(world, frame, own_id, view.fog)
	inventory_view.refresh(frame, own_id)
	clan_view.refresh(frame)
	hero_view.refresh(current)
	if not initial and Heroes.level(current) > Heroes.level(previous):
		hud.notify(loc("Уровень %d! Здоровье и силы восстановлены. Новое очко умений ждёт вас (%s).",
			"Level %d! Health and stamina are restored. A new skill point is waiting (%s).") % [Heroes.level(current), OS.get_keycode_string(settings.key("hero"))])
	# A treasure is rarer than a new level, so its notice comes last and stays.
	_observe_places(initial)
	_observe_village(initial)
	if over:
		_show_game_over()
		return
	if frame.has("clan") and not clan_offered and not prologue_view.active and not tutorial.active:
		clan_offered = true
		if frame.clan.is_empty() and panel.is_empty():
			toggle_panel("clan")
	if not active_building.is_empty() and panel == "building_use":
		_refresh_building_use()
	if panel == "storage":
		_refresh_storage()
	if panel == "resident_book":
		if _book_available():
			_refresh_resident_book()
		else:
			toggle_panel("")
	if panel == "resident_inventory":
		_refresh_resident_inventory()
	_update_starter_hint()
	_update_interaction_hint()
	felling = _tree_to_fell()
	if rebuilding and (not same_settlement or not was_rebuilding):
		hud.notify(loc("Вечевой двор разрушен. Восстановите его, чтобы снова строить.",
			"The council yard was destroyed. Rebuild it to resume construction."))
	elif not rebuilding and was_rebuilding and same_settlement:
		hud.notify(loc("Вечевой двор восстановлен. Строительство снова доступно.",
			"The council yard has been rebuilt. Construction can resume."))

## A hero who has just been created falls asleep, unless the game was started for a quick look from the command line.
func _observe_prologue(hero: Dictionary, initial: bool) -> void:
	prologue_view.stage = str(hero.get("snow", ""))
	if not initial:
		return
	var known: String = Tutorial.progress(own_id)
	var asleep: bool = hero.get("snow", "") == Drifts.SLEEP
	var quick := (options.has("local") or options.has("connect") or options.has("skip-prologue")) and not options.has("prologue")
	if asleep or (hero.get("fresh", false) and not quick):
		if not asleep:
			session.send_action("begin_prologue")
		prologue_view.reduced_motion = settings.values.reduce_motion
		hud.hide()
		view.quiet = true
		view.close_up(prologue_view.zoom())
		prologue_view.begin(known.is_empty())
	else:
		_resume_training()
		# Keep the existing loading cover until the first occlusion pass is complete.
		var arriving := view
		await arriving.prepare_occlusion()
		if is_instance_valid(arriving) and view == arriving and not prologue_view.active:
			prologue_view.cancel()

func _training_answered(wanted: bool) -> void:
	Tutorial.remember(own_id, Tutorial.STEPS[0] if wanted else Tutorial.DECLINED)
	audio.play_cue("ui")

func _prologue_finished() -> void:
	if not is_instance_valid(view) or frame.is_empty():
		return
	view.back_away()
	view.quiet = false
	hud.show()
	_resume_training()

## Goes on with the task where the hero has left it. Whoever declined only gets the way to the shorts.
func _resume_training() -> void:
	var known: String = Tutorial.progress(own_id)
	if known in Tutorial.STEPS:
		tutorial.start(known)
	elif frame.get("drops", {}).has(Prologue.DROP_ID):
		tutorial.point_to_shorts()
	_update_starter_hint()

func _observe_fallen(before: Dictionary, players: Dictionary, initial: bool) -> void:
	var now: Dictionary = frame.get("fallen", {})
	fallen_view.give_up_key = OS.get_keycode_string(settings.key("interact"))
	fallen_view.refresh(now, own_id, player_position())
	if now.has(own_id) and not before.has(own_id):
		_end_bow_draw()
		_close_world_panels()
		if strategy:
			toggle_mode()
	for id: String in now:
		if id != own_id and not before.has(id) and not initial:
			audio.play_cue("hit")
			hud.notify(loc("Нужна помощь: %s. Подойдите и поднимите (%s).", "%s needs help. Come close and help them up (%s).") % [now[id].name, fallen_view.give_up_key])
	for id: String in before:
		if now.has(id) or not players.has(id) or not frame.players.has(id):
			continue
		if int(frame.players[id].get("respawns", 0)) > int(players[id].get("respawns", 0)):
			continue
		hud.notify(loc("Вас подняли! Отойдите и подлечитесь.", "You are back on your feet! Step back and heal.") if id == own_id
			else loc("%s снова в бою.", "%s is back in the fight.") % before[id].name)

func _is_down() -> bool:
	return frame.get("fallen", {}).has(own_id)

func _fallen_friend() -> String:
	var lifted := str(player_record().get("lifting", ""))
	if not lifted.is_empty():
		return lifted
	var nearest := Fallen.REACH
	var result := ""
	for id: String in frame.get("fallen", {}):
		var distance := player_position().distance_to(point(frame.fallen[id]))
		if id != own_id and distance <= nearest:
			nearest = distance
			result = id
	return result

func _show_game_over() -> void:
	if not game_over_screen.visible:
		_close_world_panels()
		_end_bow_draw()
		death_screen.dismiss()
		pause_view.hide()
		prologue_view.cancel()
		tutorial.dismiss()
		if settings_view.visible:
			settings_view.dismiss()
	game_over_screen.present(language, frame.game_over)

func _show_death(player: Dictionary) -> void:
	_close_world_panels()
	death_screen.present(language, not frame.get("own_settlement", {}).is_empty(),
		bool(player.get("respawn_dropped_bag", false)))

func _close_world_panels() -> void:
	_cancel_strategy_drag()
	if _pointer_builds():
		clear_build()
	if not panel.is_empty():
		toggle_panel("")
	pause_view.hide()
	settings_view.dismiss()
	get_viewport().gui_release_focus()

## Calendar seconds before the raiders come out of the forest.
func _raid_countdown(raid: Dictionary) -> float:
	return maxf(0.0, float(raid.get("due_at", 0.0)) - float(frame.get("calendar_time", 0.0)))

## The lookouts have seen the raiders, but they are not here yet.
func _raid_nears(raid: Dictionary) -> bool:
	return raid.get("state") == "scheduled" and not frame.get("own_settlement", {}).is_empty() and _raid_countdown(raid) <= RAID_WARNING

func _observe_raid(raid: Dictionary) -> void:
	var id := str(raid.get("id", ""))
	var state := str(raid.get("state", ""))
	if id != raid_warned and _raid_nears(raid):
		raid_warned = id
		audio.play_cue("war-horn")
		var omens := PackedStringArray([loc("Дозорные видят дым чужих костров: Серые Плащи близко.", "Smoke of strange campfires on the horizon: Greycloaks are near.")])
		var scenario := str(raid.get("scenario", ""))
		if not scenario.is_empty():
			var name := RaidRules.Scenarios.title(scenario, language)
			hud.notify(name)
			omens.append(name + ". " + RaidRules.Scenarios.warning(scenario, language))
		if raid.get("post", false):
			omens.append(loc("Они идут на Вороний пост.", "They march on the Crow outpost."))
		if RaidRules.is_army(int(raid.get("day", 1))):
			omens.append(loc("Идёт целая армия.", "A whole army is coming."))
		var fronts := int(raid.get("front_count", 1))
		if fronts > 1:
			omens.append(loc("Готовься к атаке с нескольких сторон. Направления появятся на карте.",
				"Prepare for attacks from several sides. See the map as they arrive."))
		match raid.get("way", {}).get("kind", ""):
			RiverSites.BRIDGE: omens.append(loc("Они пойдут через мост. Он отмечен на карте.", "They will come over a bridge. It is marked on the map."))
			RiverSites.FORD: omens.append(loc("Они пойдут через брод. Он отмечен на карте.", "They will come through a ford. It is marked on the map."))
		for boss in Bosses.leaders(int(raid.get("wave", 1))):
			omens.append(str(Clans.text(Bosses.BOSSES[boss], "omen", language)))
		for engine in _kinds_of(Engines.train(int(raid.get("wave", 1)))):
			omens.append(Engines.text(engine, "omen", language))
		for kind in Warriors.newcomers(int(raid.get("wave", 1))):
			omens.append(Warriors.text(kind, "omen", language))
		hud.notify("\n".join(omens))
	var bosses: Array[String] = []
	for boss: Dictionary in raid.get("bosses", []):
		bosses.append(str(boss.variant))
	if id == observed_raid_id:
		for boss in observed_bosses:
			if boss not in bosses and (state == "active" or raid.get("repelled", false)):
				hud.notify(loc("%s: вождь повержен! Серые Плащи дрогнули.", "%s has fallen! The Greycloaks waver.") % Bosses.title(boss, language))
	observed_bosses = bosses
	var engines := {}
	for engine: Dictionary in raid.get("engines", []):
		engines[str(engine.id)] = str(engine.variant)
	if id == observed_raid_id:
		for engine: String in observed_engines:
			if not engines.has(engine) and (state == "active" or raid.get("repelled", false)):
				hud.notify(Engines.text(observed_engines[engine], "broken", language))
	observed_engines = engines
	if id.is_empty() or (id == observed_raid_id and state == observed_raid_state):
		return
	if state == "active":
		var calls := PackedStringArray([loc("Серые Плащи нападают на Вороний пост!", "Greycloaks are attacking the Crow outpost!") if raid.get("post", false)
			else loc("Серые Плащи нападают на поселение!", "Greycloaks are attacking the settlement!")])
		for boss in bosses:
			calls.append("%s. %s." % [Bosses.title(boss, language), Clans.text(Bosses.BOSSES[boss], "tip", language)])
		for engine in _kinds_of(engines.values()):
			calls.append("%s. %s." % [Engines.text(engine, "", language), Engines.text(engine, "tip", language)])
		for kind in Warriors.newcomers(int(raid.get("wave", 1))):
			calls.append("%s. %s." % [Warriors.text(kind, "", language), Warriors.text(kind, "tip", language)])
		hud.notify("\n".join(calls))
		if not bosses.is_empty():
			audio.play_cue("war-horn")
	elif state == "completed" and id == observed_raid_id:
		hud.notify(loc("Набег отражён. Следующий будет сильнее.", "Raid repelled. The next one will be stronger.") if raid.get("repelled", true)
			else loc("Серые Плащи разорили поселение и ушли.", "The Greycloaks ravaged the settlement and left."))
	observed_raid_id = id
	observed_raid_state = state

static func _kinds_of(engines: Array) -> Array[String]:
	var kinds: Array[String] = []
	for kind: String in engines:
		if kind not in kinds:
			kinds.append(kind)
	return kinds

## Tells when the ice bears people, when it melts, and that it cracks under the hero.
func _captive_camps() -> Array:
	var camps: Dictionary = frame.get("camps", {})
	return camps.keys().filter(func(id: String) -> bool: return int(camps[id].captives) > 0)

## A new captive appears every four days, so the hero hears of a camp that was not there before.
func _observe_captives(initial: bool) -> void:
	for id: String in _captive_camps():
		if id in known_captive_camps:
			continue
		known_captive_camps.append(id)
		if not initial and int(frame.camps[id].remaining) > 0:
			var craft: Dictionary = Newcomers.CRAFTS.get(frame.camps[id].get("craft", ""), {})
			var key := OS.get_keycode_string(settings.key("map"))
			if craft.is_empty():
				hud.notify(loc("Серые Плащи держат пленного неподалёку. Лагерь отмечен на карте (%s).",
					"Greycloaks hold a captive nearby. The camp is marked on the map (%s).") % key)
			else:
				hud.notify(loc("Серые Плащи держат пленного с ремеслом: %s. %s Лагерь отмечен на карте (%s).",
					"Greycloaks hold a captive who knows a craft: %s. %s The camp is marked on the map (%s).")
					% [loc(craft.ru, craft.en).to_lower(), loc(craft.about_ru, craft.about_en), key])

## Everybody hears when refugees come to the gate and when they give up.
func _observe_refugees() -> void:
	var refugees: Dictionary = frame.get("refugees", {})
	if refugees.is_empty():
		known_refugees = {}
		return
	if known_refugees.is_empty() and not refugees.leaving:
		var news := loc("К деревне пришли беженцы: %d. Подойдите и примите их, они ждут до вечера. Метка на карте (%s).",
			"Refugees have come to the village: %d. Go and take them in, they wait until the evening. See the map (%s).") \
			% [int(refugees.count), OS.get_keycode_string(settings.key("map"))]
		if int(refugees.room) < int(refugees.count):
			news += " " + loc("Свободных изб: %d.", "Free cottages: %d.") % int(refugees.room)
		hud.notify(news)
	elif refugees.leaving and not known_refugees.get("leaving", true):
		hud.notify(loc("Беженцам не нашлось места, они уходят.", "There was no place for the refugees, and they are leaving."))
	known_refugees = refugees

## Everybody hears what one of the heroes has found in a rare place.
func _observe_places(initial: bool) -> void:
	var places: Dictionary = frame.get("places", {})
	var boons: Dictionary = frame.get("boons", {})
	if not initial:
		for id: String in places:
			var kind: String = places[id].kind
			if not kind.is_empty() and str(known_places.get(id, {}).get("kind", "")).is_empty() and not places[id].taken:
				hud.notify("%s. %s" % [Places.text(kind, "title", language), loc(PLACE_HINTS[kind][0], PLACE_HINTS[kind][1])])
			elif kind == "den" and known_places.get(id, {}).get("taken", false) and not places[id].taken:
				hud.notify(loc("В Медвежьем распадке снова лежит мех, и его стережёт медведь.", "There are furs in Bear hollow again, and a bear guards them."))
		for boon: String in boons:
			if not known_boons.has(boon):
				hud.notify(loc(BOON_NEWS[boon][0], BOON_NEWS[boon][1]))
				audio.play_cue("level-up")
	known_places = places
	known_boons = boons

## The abandoned village: found, taken from the barbarians, or lost again.
func _observe_village(initial: bool) -> void:
	var village: Dictionary = frame.get("village", {})
	if not initial and not village.is_empty() and not known_village.is_empty():
		if village.held and not known_village.held:
			var news := loc("Воронья слобода теперь ваш пост. Там есть дома, амбар и вышка. Почините их и отправьте туда жителей через книгу.",
				"The village is yours! It is a Crow outpost with houses, a warehouse and a tower. Repair them and send residents there with the ledger.")
			if int(village.settlers) > 0 and int(known_village.settlers) == 0:
				news += " " + loc("Прежние жители вернулись: %d.", "Its people are back: %d.") % int(village.settlers)
			hud.notify(news)
			audio.play_cue("level-up")
		elif known_village.held and not village.held:
			hud.notify(loc("Серые Плащи снова заняли Вороний пост.", "Greycloaks hold the Crow outpost again."))
		elif village.seen and not known_village.seen:
			hud.notify("%s. %s" % [Village.text(Village.TITLE, language), loc("Её держат Серые Плащи. Победите всех, и деревня станет вашим Вороньим постом.",
				"Greycloaks hold it. Defeat them all, and the village becomes your Crow outpost.")])
	known_village = village

## An event comes unexpectedly and does not wait long, so the hero hears of it at once and of its end as well.
func _observe_events(initial: bool) -> void:
	var events: Dictionary = frame.get("events", {})
	for id: String in known_events.keys():
		if not events.has(id):
			known_events.erase(id)
	for id: String in events:
		var event: Dictionary = events[id]
		var result: String = event.result
		if known_events.get(id) == result:
			continue
		var heard := known_events.has(id)
		known_events[id] = result
		if initial and not result.is_empty() or not EVENT_NEWS.has(event.kind):
			continue
		var news: Array = EVENT_NEWS[event.kind].get("start" if result.is_empty() else result, [])
		if news.is_empty() or (not heard and not result.is_empty()):
			continue
		var text := loc(news[0], news[1])
		if result.is_empty():
			text = text % [MapEvents.side(event.side_from, Vector2(event.x, event.y), language), OS.get_keycode_string(settings.key("map"))]
		hud.notify(text)

func _observe_ice(hero: Dictionary) -> void:
	var elapsed := float(frame.get("calendar_time", 0.0))
	var ice: RefCounted = view.motion.ice
	var state := "" if Calendar.ice(elapsed) <= 0.0 else observed_ice
	if ice.firm:
		state = "melts" if Calendar.season_left(elapsed) < 60.0 else "bears"
	if state != observed_ice:
		observed_ice = state
		if state == "bears":
			hud.notify(loc("Река замёрзла, по льду можно перейти. Четверых рядом он не выдержит.", "The river has frozen and you can cross it. The ice will not bear four people side by side."))
		elif state == "melts":
			hud.notify(loc("Лёд тает! Уходите на берег.", "The ice is melting! Get to the bank."))
	if hero.is_empty():
		return
	var cell := Vector2i(roundi(float(hero.x)), roundi(float(hero.y)))
	var now := float(frame.get("game_time", 0.0))
	var damage := float(ice.cells.get(cell, 0.0))
	if damage >= 1.0 and ice.is_open_water(cell):
		if ice_warned_at != INF:
			ice_warned_at = INF
			hud.notify(loc("Лёд проломился! Плывите к краю и выбирайтесь к огню.", "The ice broke! Swim to the edge and get to a fire."))
	elif ice_warned_at == INF:
		ice_warned_at = now
	elif damage >= 0.25 and now - ice_warned_at > 12.0:
		ice_warned_at = now
		hud.notify(loc("Лёд трещит! Разойдитесь.", "The ice is cracking! Spread out."))

## Tells about the turn of the seasons, the first blizzard of the day and the moment when stores run out.
func _observe_season() -> void:
	var elapsed := float(frame.get("calendar_time", 0.0))
	var season := Calendar.season(elapsed)
	var winter: Dictionary = frame.get("winter", {})
	var previous := observed_winter
	observed_winter = winter
	var mild: bool = winter.get("mild", false)
	var feeds := int(winter.get("firewood_need", 0)) > 0
	var stores := ""
	if feeds:
		stores = loc("\nДрова %d из %d, еда %d из %d.", "\nFirewood %d of %d, food %d of %d.") % [
			int(winter.firewood), int(winter.firewood_need), int(winter.food), int(winter.food_need)]
	if season != observed_season:
		var opening := observed_season.is_empty()
		observed_season = season
		match season:
			"spring":
				if not opening:
					hud.notify(loc("Весна! Зима позади, земля оттаяла: пора сеять.", "Spring! Winter is over and the ground has thawed: time to sow."))
			"summer":
				if not opening:
					hud.notify(loc("Лето. Ночи тёплые и без снега.", "Summer. The nights are warm and free of snow."))
			"autumn":
				hud.notify(loc("Осень. Скоро зима: сложите в мирской амбар дрова и готовую еду.", "Autumn. Winter is near: put firewood and cooked food into the village storehouse.") + stores)
			"winter":
				if mild:
					hud.notify(loc("Зима в этом году мягкая. Следующая потребует дров и еды.", "This winter is mild. The next one will ask for firewood and food."))
				else:
					hud.notify(loc("Зима! Мороз не отпускает и днём, грядки замёрзли. Держитесь ближе к огню и носите одежду.", "Winter! The frost holds even by day and the gardens are frozen. Stay near a fire and wear clothes.") + stores)
		return
	var day := floori(elapsed / Calendar.DAY_SECONDS)
	if season == "autumn" and feeds and not mild and winter_warned != Calendar.year(elapsed) and Calendar.until_winter(elapsed) <= Calendar.DAY_SECONDS:
		winter_warned = Calendar.year(elapsed)
		hud.notify(loc("Завтра зима!", "Winter comes tomorrow!") + stores)
	elif season == "winter" and blizzard_seen != day and view.weather.kind == "blizzard":
		blizzard_seen = day
		hud.notify(loc("Метель! Идти труднее, холод сильнее, а дров уходит вдвое больше.", "A blizzard! Walking is harder, the cold bites and fires burn twice the wood."))
	elif storm_seen != day and view.weather.kind == "storm":
		storm_seen = day
		hud.notify(loc("Гроза! Против ветра идти труднее. Держитесь дальше от деревьев: их валит ветер и поджигает молния.", "A thunderstorm! Walking into the wind is harder. Keep away from trees: the wind fells them and lightning sets them on fire."))
	elif winter.get("cold", false) and not previous.get("cold", false):
		hud.notify(loc("Дрова кончились! Жители мёрзнут, слабеют и болеют.", "The firewood has run out! Residents are freezing, weakening and falling ill."))
	elif winter.get("hungry", false) and not previous.get("hungry", false):
		hud.notify(loc("Еда кончилась! Жители голодают, слабеют и болеют.", "The food has run out! Residents are starving, weakening and falling ill."))

## The work stops by itself when the materials run out, so the player has to hear why.
func _observe_repair(worked_on: String) -> void:
	if worked_on.is_empty() or not str(frame.get("manual_work", "")).is_empty() or not _building_within_reach(worked_on):
		return
	var building: Dictionary = frame.buildings[worked_on]
	if _building_needs_repair(building) and not _can_pay_repair(building):
		hud.notify(message("repair_cost"))

func _observe_house_fire() -> void:
	var owner := settlement_owner()
	var burning: bool = frame.get("buildings", {}).values().any(func(building: Dictionary) -> bool:
		return building.has("burning") and building.get("owner") == owner)
	if burning and not house_burning:
		hud.notify(loc("Пожар! В поселении горит здание. После огня его нужно починить.", "Fire! A building in the settlement is burning. It will need repairs."))
	house_burning = burning

func _update_starter_hint() -> void:
	if resident_zone_selecting:
		hud.set_starter_hint(loc("ЛКМ — выбрать центр рабочей зоны · ПКМ или Esc — назад", "LMB — choose the work zone center · RMB or Esc — back"))
		return
	if not starter_hint_active or frame.is_empty() or tutorial.active:
		hud.set_starter_hint("")
		return
	var materials: Dictionary = frame.get("inventory", {})
	var bag: Array = frame.get("bag", [])
	var interact_key := OS.get_keycode_string(settings.key("interact"))
	var inventory_key := OS.get_keycode_string(settings.key("inventory"))
	if not frame.get("own_settlement", {}).is_empty() or bag.any(func(slot: Dictionary) -> bool: return slot.get("item") in ["pickaxe", "iron_pickaxe"]):
		starter_hint_active = false
		hud.set_starter_hint("")
		if int(frame.get("population", 0)) == 0 and not _captive_camps().is_empty():
			var map_key := OS.get_keycode_string(settings.key("map"))
			hud.notify(loc("Неподалёку Серые Плащи держат пленного. Их лагерь отмечен на карте (%s).",
				"Greycloaks hold a captive nearby. Their camp is marked on the map (%s).") % map_key)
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
		if Items.base_item(bag[index].get("item", "")) != "axe":
			continue
		if index < Pack.HOTBAR_COUNT:
			var hotbar_key := OS.get_keycode_string(settings.key("hotbar_%d" % (index + 1)))
			hud.set_starter_hint(loc("%s — взять топор в руки", "%s — equip the axe") % hotbar_key)
		else:
			hud.set_starter_hint(loc("%s — открыть инвентарь и перенести топор на нижнюю панель", "%s — open the inventory and move the axe to the hotbar") % inventory_key)
		return
	if Pack.can_craft(bag, "axe"):
		hud.set_starter_hint(loc("%s — открыть инвентарь и создать топор первопроходца", "%s — open the inventory and craft a trail axe") % inventory_key)
	else:
		hud.set_starter_hint(loc("Подойдите к веткам и камням. %s — подобрать", "Move close to branches and stones. %s — pick up") % interact_key)

func _disconnected(reason: String) -> void:
	_stop_tunnels()
	pending_host = {}
	if connecting_after_bind_failure:
		if reason == "unreachable":
			reason = "local_port_in_use"
		elif reason == "version":
			reason = "local_old_server"
		connecting_after_bind_failure = false
	join_timeout.stop()
	joining = false
	var create_guest := guest_needs_character and reason == "bad_profile"
	guest_needs_character = false
	var reconnect := retry_guest
	retry_guest = Callable()
	guest_target = {}
	rejoining = false
	if is_instance_valid(menu):
		if create_guest and reconnect.is_valid():
			_edit_character("network", reconnect)
			return
		if menu.page == "lobby":
			menu.show_network_page()
		menu.set_status(message(reason), false)
		if menu.page == "network":
			_refresh_discovery()
	else:
		show_menu(message(reason))

func _feedback(code: String) -> void:
	if code == "replaced":
		LastServer.forget()
		session.close()
		_disconnected(code)
	elif joining and code in ["version", "bad_profile", "already_online", "server_full"]:
		session.close()
		_disconnected(code)
	elif is_instance_valid(hud):
		tutorial.observe(code)
		var text := message(code)
		var action := code.get_slice(":", 0)
		if panel == "storage":
			chest_view.set_message(text)
		elif panel == "resident_inventory":
			if action == "stored":
				text = loc("Передано жителю: %s.", "Given to the resident: %s.") % code.get_slice(":", 1)
			elif action == "withdrawn":
				text = loc("Взято у жителя: %s.", "Taken from the resident: %s.") % code.get_slice(":", 1)
			resident_inventory_view.set_message(text)
		else:
			hud.notify(text)
		if action == "clan_joined" and panel == "clan" and clan_from_book:
			_close_clan()
		if panel == "building_use" and code in ["fort_ladder_ascending", "fort_ladder_descending"]:
			toggle_panel("")
		if panel == "resident_book" and is_instance_valid(resident_book):
			resident_book.show_message(text)
		if code.get_slice(":", 0) in ["placed", "fence_placed"] and not selected_build.is_empty():
			clear_build()
		var cue: String = {
			"wood": "gather", "stone": "gather", "dug": "gather", "crafted": "craft", "weapon_upgraded": "craft",
			"harvested": "gather", "harvested_crop": "gather", "planted": "gather", "healed": "eat",
			"dropped": "drop", "picked_up": "pickup",
			"clan_joined": "build", "skill_gained": "craft", "fighter_hired": "build", "placed": "build", "fence_placed": "build", "founded": "build", "fence_upgrade_started": "build", "gate_converted": "build",
			"engine_hit": "wood-chop", "engine_broken": "tree-fall",
		}.get(action, "")
		if cue.is_empty() and not frame.has("sound_events"):
			cue = {"chopped": "wood-chop", "tree_felled": "tree-fall", "rock_hit": "stone-hit", "rock_broken": "stone-break"}.get(action, "")
		if action == "crafted" and Pack.RECIPE_STATIONS.get(code.get_slice(":", 1), "") == "smith":
			cue = "anvil"
		if not cue.is_empty():
			audio.play_cue(cue)

func _watch_link(delta: float) -> void:
	# Physics steps are capped after a freeze, so a stop of this computer alone does not count as silence.
	quiet_link += delta
	if quiet_link >= quiet_notice_at:
		quiet_notice_at = quiet_link + QUIET_LINK_SECONDS
		hud.notify(loc("Хост не отвечает. Ждём, игра продолжится сама.", "The host is not responding. Waiting for it to come back."))

func _physics_process(delta: float) -> void:
	if frame.is_empty():
		return
	if not session.server_mode:
		_watch_link(delta)
	if bow_started_msec >= 0:
		if _can_draw_bow():
			_update_bow_reticle()
		else:
			_end_bow_draw()
	var climbing := player_record().has("fort_climb")
	var blocked := climbing or _modal_open() or panel in ["inventory", "clan", "hero"] or (panel == "resident_book" and not resident_zone_selecting)
	var map_direction := Vector2.ZERO
	if not blocked and not get_viewport().gui_get_focus_owner() is LineEdit:
		map_direction = _movement_direction()
	if prologue_view.active:
		view.close_up(prologue_view.zoom())
	fallen_view.hold_give_up(not blocked and _held("interact"), delta)
	var running := not blocked and _held("sprint")
	if strategy:
		camera_anchor += map_direction * delta * (12.0 if running else 8.0) * camera_multiplier
		camera_anchor = player_position() + (camera_anchor - player_position()).limit_length(18.0)
		view.set_focus(camera_anchor)
	else:
		camera_anchor = player_position()
		view.follow_player()
	hud.set_heading(view.heading())
	var blows: Vector2 = view.steady_wind()
	hud.wind_plate.show_wind(blows, view.map_direction_to_screen(blows))
	move_time += delta
	var blocking := (not strategy and not blocked and not _pointer_builds() and bow_started_msec < 0
		and not bow_cancelled_right and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT))
	var crouching := (not strategy and not blocked and not get_viewport().gui_get_focus_owner() is LineEdit and _held("crouch"))
	var move := [Vector2.ZERO if strategy else map_direction, running, blocking, crouching]
	# A new direction leaves sooner than a repeated one, but turning the view must not use up the host's message budget.
	if move_time >= (0.06 if move == move_sent else 0.04):
		move_time = 0.0
		move_sent = move
		prediction.sent(session.send_move(move[0], running, blocking, crouching), move[0], running, blocking, crouching)
	if not session.server_mode:
		prediction.advance(delta)
		if prediction.active and not climbing and not player_record().has("fort_stand"):
			view.lead_player(prediction.position)
	_mark_trench(blocked)
	if felling == Vector2i.MAX or blocked:
		view.felling_arrow.clear()
	else:
		view.mark_felling(felling, player_position())
	if not selected_build.is_empty():
		var cell := build_cell()
		var dragging := fence_drag_start != Vector2i.MAX and fence_drag_start != cell
		var path := _fence_drag_path(cell) if dragging else ([] as Array[Vector2i])
		var reason := _fence_line_code(cell, path) if dragging else placement_code(cell)
		if dragging and not path.is_empty():
			view.set_fence_preview(path, selected_build, reason.is_empty())
		else:
			view.set_preview(cell, selected_build, reason.is_empty(), build_turns)
		var description := _placement_description(reason)
		hud.show_placement(selected_build, frame.get("available_materials", frame.get("inventory", {})),
			description, reason.is_empty(), maxi(1, path.size()))
	elif demolishing:
		_mark_demolition()

func _held(action: String) -> bool:
	return Input.is_physical_key_pressed(settings.key(action))

func _movement_held(action: String, arrow: Key) -> bool:
	return _held(action) or (Input.is_physical_key_pressed(arrow) and arrow not in settings.values.get("keys", {}).values())

func _modal_open() -> bool:
	return game_over_screen.visible or death_screen.visible or settings_view.visible or pause_view.visible or prologue_view.active or panel == "storage"

func _open_settings() -> void:
	_cancel_strategy_drag()
	_end_bow_draw()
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
	elif action == "tutorial" and not prologue_view.active:
		_close_world_panels()
		if strategy:
			toggle_mode()
		tutorial.start()
		_update_starter_hint()
	elif action == "menu":
		LastServer.forget()
		session.close()
		show_menu()

func _quit_client() -> void:
	if quitting:
		return
	quitting = true
	if is_instance_valid(view):
		LastServer.forget()
	_end_bow_draw()
	_stop_tunnels()
	session.close()
	audio.stop_playback()
	await get_tree().create_timer(0.1).timeout
	get_tree().quit()

func _input(event: InputEvent) -> void:
	if game_over_screen.is_visible_in_tree():
		# Only its own button answers.
		return
	if death_screen.is_visible_in_tree():
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouse:
		pointer_position = event.position
		if bow_started_msec >= 0 and event is InputEventMouseMotion:
			_update_bow_reticle()
		if turning:
			_turn_camera(event)
		if event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_RIGHT:
				if not event.pressed:
					bow_cancelled_right = false
				elif bow_started_msec >= 0:
					bow_cancelled_right = true
					_end_bow_draw()
					get_viewport().set_input_as_handled()
					return
			elif event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and bow_started_msec >= 0:
				_cancel_bow_release_over_ui.call_deferred(bow_gesture)
		if selection_start.is_finite():
			if event is InputEventMouseMotion:
				_update_selection_box(event.position)
				get_viewport().set_input_as_handled()
			elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
				var area := Rect2(selection_start, event.position - selection_start).abs()
				var dragged := selection_box.visible or area.size.length() >= SELECTION_DRAG_THRESHOLD
				_cancel_strategy_drag()
				_apply_strategy_selection(event.position, area, dragged)
				get_viewport().set_input_as_handled()
		if fence_drag_start != Vector2i.MAX and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_cancel_unhandled_drag.call_deferred(fence_drag_id)
		if trench_drag_start != Vector2i.MAX and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_cancel_unhandled_trench.call_deferred(trench_drag_id)
		return
	if not event is InputEventKey or not event.pressed or event.echo or frame.is_empty() or settings_view.visible:
		return
	if panel == "inventory" and not pause_view.visible and inventory_view.guide.visible:
		if event.physical_keycode == KEY_ESCAPE:
			inventory_view.close_guide()
			get_viewport().set_input_as_handled()
		return
	if event.physical_keycode == KEY_ESCAPE:
		if bow_started_msec >= 0:
			_end_bow_draw()
		elif trench_drag_start != Vector2i.MAX:
			trench_drag_start = Vector2i.MAX
		elif pause_view.visible:
			_pause_action("resume")
		elif selection_start.is_finite():
			_cancel_strategy_drag()
		elif resident_zone_selecting:
			_finish_resident_zone()
		elif _pointer_builds():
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
	elif panel == "hero" and not pause_view.visible and event.physical_keycode == settings.key("hero"):
		toggle_panel("")
		get_viewport().set_input_as_handled()
	elif panel == "resident_book" and not pause_view.visible and event.physical_keycode in [settings.key("settlement"), settings.key("interact")]:
		if resident_zone_selecting:
			_finish_resident_zone()
		else:
			toggle_panel("")
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if (bow_started_msec >= 0 and event is InputEventMouseButton
			and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed):
		_end_bow_draw(true)
		get_viewport().set_input_as_handled()
		return
	if frame.is_empty() or _modal_open() or panel in ["resident_inventory", "clan", "hero"]:
		return
	if panel == "inventory" and inventory_view.guide.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if not _play_key(key):
			return
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and panel != "inventory" and (panel != "resident_book" or resident_zone_selecting):
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			turning = event.pressed
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_LEFT and Placement.is_fence(selected_build):
			if event.pressed:
				fence_drag_id += 1
				fence_drag_start = cursor_cell()
			elif fence_drag_start != Vector2i.MAX:
				_place_fence_drag(cursor_cell())
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed and _can_mark_trench():
			trench_drag_id += 1
			trench_drag_start = cursor_cell()
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and trench_drag_start != Vector2i.MAX:
			_place_trench_drag(cursor_cell())
			get_viewport().set_input_as_handled()
		elif not event.pressed:
			return
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			# A pressed wheel is easy to nudge by accident.
			if turning:
				return
			var factor := 1.0 / 0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.88
			view.zoom_by(factor)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if strategy and not _pointer_builds() and not resident_zone_selecting:
				selection_start = event.position
				get_viewport().set_input_as_handled()
			else:
				primary()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if resident_zone_selecting:
				_finish_resident_zone()
			elif _pointer_builds():
				clear_build()
			elif trench_drag_start != Vector2i.MAX:
				trench_drag_start = Vector2i.MAX
			elif _is_marked_trench(cursor_cell()):
				session.send_action("dig_cancel", [cursor_cell()])
			elif selection_start.is_finite():
				_cancel_strategy_drag()
			elif strategy:
				var resident: String = view.selected_strategy_resident()
				if not resident.is_empty():
					session.send_action("order", [resident, cursor_cell()])

# The ground follows the pointer. Dragging across the whole window makes one full turn.
func _turn_camera(event: InputEventMouse) -> void:
	# A release over another window or behind a closed menu never arrives.
	if _modal_open() or not event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
		turning = false
	elif event is InputEventMouseMotion:
		view.turn_by(-event.relative.x / get_viewport().get_visible_rect().size.x * TAU * camera_multiplier)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		turning = false
		_cancel_strategy_drag()
		_end_bow_draw()
	elif what == NOTIFICATION_WM_MOUSE_EXIT:
		_end_bow_draw()
	elif what == NOTIFICATION_WM_WINDOW_FOCUS_IN and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		bow_cancelled_right = false

func _can_draw_bow() -> bool:
	return (not frame.is_empty() and is_instance_valid(view) and not strategy and not resident_zone_selecting
		and not _pointer_builds() and panel.is_empty() and not _modal_open()
		and equipped_item() == "bow" and float(player_record().get("health", 0.0)) > 0.0)

func _start_bow_draw() -> void:
	if (bow_started_msec >= 0 or not _can_draw_bow() or bow_cancelled_right
			or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or _bow_over_ui(pointer_on_screen())):
		return
	bow_gesture += 1
	bow_slot = int(frame.equipped)
	bow_started_msec = Time.get_ticks_msec()
	session.send_action("bow_draw", [bow_gesture])
	_update_bow_reticle()

func _bow_ready() -> bool:
	var draw: Dictionary = frame.get("bow_draw", {})
	return not draw.is_empty() and int(draw.id) == bow_gesture and float(frame.game_time) >= float(draw.ready_at)

func _update_bow_reticle() -> void:
	var elapsed := float(Time.get_ticks_msec() - bow_started_msec) / 1000.0
	# Keep the final segment for server-confirmed readiness, including the shot cooldown.
	var tension := 1.0 if _bow_ready() else clampf(elapsed / BOW_DRAW_SECONDS, 0.0, 0.92)
	bow_reticle.show_tension(pointer_on_screen(), tension)

func _cancel_bow_release_over_ui(gesture: int) -> void:
	if bow_started_msec >= 0 and bow_gesture == gesture:
		_end_bow_draw()

func _bow_over_ui(screen: Vector2) -> bool:
	if _ui_contains(hud.vitals, screen):
		return true
	# Solid HUD panels such as the minimap ignore mouse events.
	for plate: PanelContainer in hud.find_children("*", "PanelContainer", true, false):
		if _ui_contains(plate, screen):
			return true
	var hovered := get_viewport().gui_get_hovered_control()
	if is_instance_valid(hovered) and hovered.mouse_filter == Control.MOUSE_FILTER_STOP and _ui_contains(hovered, screen):
		return true
	# Buttons may leave an unmatched release unhandled if the press began in the world.
	for button: BaseButton in hud.find_children("*", "BaseButton", true, false):
		if button.mouse_filter != Control.MOUSE_FILTER_IGNORE and _ui_contains(button, screen):
			return true
	return false

func _ui_contains(control: Control, screen: Vector2) -> bool:
	if not control.is_visible_in_tree() or not Rect2(Vector2.ZERO, control.size).has_point(
			control.get_global_transform_with_canvas().affine_inverse() * screen):
		return false
	var parent := control.get_parent() as Control
	while parent != null:
		if parent.clip_contents and not Rect2(Vector2.ZERO, parent.size).has_point(
				parent.get_global_transform_with_canvas().affine_inverse() * screen):
			return false
		parent = parent.get_parent() as Control
	return true

func _end_bow_draw(released := false) -> void:
	if bow_started_msec < 0:
		return
	var fire := (released and _can_draw_bow() and int(frame.equipped) == bow_slot
		and _bow_ready() and not _bow_over_ui(pointer_on_screen()))
	bow_started_msec = -1
	bow_slot = -1
	bow_reticle.hide()
	if not fire:
		session.send_action("bow_cancel", [bow_gesture])
		return
	var target := _combat_target()
	var point: Vector2 = target.get("point", pointer_on_map())
	_attack_target(str(target.get("id", "")), point, true)

func _update_selection_box(screen: Vector2) -> void:
	var area := Rect2(selection_start, screen - selection_start).abs()
	if selection_box.visible or area.size.length() >= SELECTION_DRAG_THRESHOLD:
		selection_box.position = area.position
		selection_box.size = area.size
		selection_box.show()

func _cancel_strategy_drag() -> void:
	trench_drag_start = Vector2i.MAX
	selection_start = Vector2.INF
	if is_instance_valid(selection_box):
		selection_box.hide()

func _apply_strategy_selection(screen: Vector2, area: Rect2, dragged: bool) -> void:
	var building: String = view.select_strategy_targets(screen, area, dragged)
	if building.is_empty():
		if panel == "building_use":
			toggle_panel("")
	elif _direct_storage(frame.buildings[building]) and _storage_in_reach(building):
		_open_storage(building)
	else:
		_open_building_use(building)

func _play_key(code: int) -> bool:
	if panel in ["resident_book", "storage", "resident_inventory"]:
		return false
	# A fallen hero can only look at the map and wait.
	if _is_down() and code not in [settings.key("map"), settings.key("reset_camera")]:
		return false
	if code == KEY_ALT and (Placement.is_fence(selected_build) or trench_drag_start != Vector2i.MAX):
		fence_horizontal_first = not fence_horizontal_first
		return true
	if not selected_build.is_empty() and code == settings.key("rotate_build"):
		build_turns = (build_turns + 1) % 4
		return true
	if code == settings.key("demolish") and panel != "inventory":
		_toggle_demolition()
		return true
	for index in range(8):
		if code == settings.key("hotbar_%d" % (index + 1)):
			_end_bow_draw()
			session.send_action("equip", [index])
			return true
	for screen in ["inventory", "build", "settlement", "map", "hero"]:
		if code == settings.key(screen):
			if screen == "settlement" and not frame.get("center_rebuild_required", false) and _book_available():
				_open_resident_book()
			else:
				toggle_panel(screen)
			return true
	for skill: String in Heroes.ACTIVE:
		if code == settings.key(Heroes.ACTIVE[skill]):
			if panel != "inventory" and not strategy:
				_use_skill(skill)
			return true
	if panel != "inventory" and code == settings.key("mode"):
		toggle_mode()
		return true
	if panel != "inventory" and code == settings.key("interact"):
		var resident := _selected_resident_for_inspection() if strategy else ""
		if resident.is_empty():
			gather()
		else:
			_open_resident_inventory(resident)
		return true
	if panel != "inventory" and code == settings.key("reset_camera"):
		camera_anchor = player_position()
		view.reset_zoom()
		view.reset_turn()
		view.snap_focus(camera_anchor)
		return true
	return false

func _use_skill(skill: String) -> void:
	if Heroes.rank(player_record(), skill) == 0:
		hud.notify(message("skill_unknown") + " " + loc("Умения открываются клавишей %s.", "Press %s to open the skills.") % OS.get_keycode_string(settings.key("hero")))
		return
	# A dash follows the pressed keys, or the pointer when the hero stands still.
	var direction := _movement_direction()
	if direction.is_zero_approx():
		direction = pointer_on_map() - player_position()
	_end_bow_draw()
	session.send_action("use_skill", [skill, direction.normalized()])

func _movement_direction() -> Vector2:
	return view.screen_direction_to_map(Vector2(
		float(_movement_held("move_right", KEY_RIGHT)) - float(_movement_held("move_left", KEY_LEFT)),
		float(_movement_held("move_down", KEY_DOWN)) - float(_movement_held("move_up", KEY_UP))
	))

func _cancel_fence_drag() -> void:
	fence_drag_start = Vector2i.MAX

func _cancel_unhandled_drag(id: int) -> void:
	if id == fence_drag_id:
		_cancel_fence_drag()

func _fence_drag_path(cell: Vector2i) -> Array[Vector2i]:
	return Placement.land_path(world, Placement.fence_path(fence_drag_start, cell, fence_horizontal_first))

func _fence_line_code(cell: Vector2i, path: Array[Vector2i]) -> String:
	var stamp := [fence_drag_start, cell, fence_horizontal_first, selected_build, frame_serial]
	if fence_preview_stamp != stamp:
		fence_preview_stamp = stamp
		fence_preview_reason = Placement.preview_fence_line(world, frame, own_id, selected_build, path)
	return fence_preview_reason

func _place_fence_drag(cell: Vector2i) -> void:
	var first := fence_drag_start
	if first == cell:
		_cancel_fence_drag()
		primary()
		return
	var path := _fence_drag_path(cell)
	var reason := _fence_line_code(cell, path)
	_cancel_fence_drag()
	if not reason.is_empty():
		hud.notify(_placement_description(reason))
		return
	session.send_action("fence_line", [selected_build, [first, cell], fence_horizontal_first])

func primary() -> void:
	if _is_down():
		return
	if resident_zone_selecting:
		resident_book.set_zone(cursor_cell())
		_finish_resident_zone()
		return
	if not selected_build.is_empty():
		var cell := build_cell()
		var reason := placement_code(cell)
		if not reason.is_empty():
			hud.notify(_placement_description(reason))
			return
		session.send_action("build", [selected_build, cell, build_turns])
		return
	if demolishing:
		_demolish_under_pointer()
		return
	if strategy:
		_apply_strategy_selection(pointer_on_screen(), Rect2(), false)
		return
	var resident := _resident_at_pointer()
	if not resident.is_empty():
		_open_resident_inventory(resident)
		return
	var pointer := pointer_on_map()
	var sitter := _sitter_at_pointer()
	if not sitter.is_empty():
		_act_on({"action": "talk", "id": sitter})
		return
	var target := _combat_target()
	if not target.is_empty():
		if equipped_item() == "bow":
			_start_bow_draw()
		else:
			_attack_target(target.id, target.point)
		return
	if equipped_item() != "bow" and not _foe_near():
		var aimed := _aimed_target()
		if aimed.get("action") == "work" and frame.get("manual_work", "") == aimed.id:
			_open_building_use(aimed.id)
			return
		if aimed.get("action", "resource") != "resource":
			_act_on(aimed)
			return
	var fence_id: String = view.fence_at_point(pointer, settlement_owner())
	if not fence_id.is_empty():
		_open_building_use(fence_id)
		return
	var building_id: String = view.building_at_point(pointer)
	if _direct_storage(frame.get("buildings", {}).get(building_id, {})):
		_open_storage(building_id)
		return
	if equipped_item() == "bow":
		_start_bow_draw()
		return
	var resource: Dictionary = view.resource_at_point(pointer)
	if not resource.is_empty():
		view.face_target(Vector2(resource.cell))
		session.send_action("mine" if resource.source in MINE_SOURCES else "gather", [resource.cell])
		return
	if Resources.tool_matches("shovel", equipped_item()):
		_dig(cursor_cell())
		return
	var direction := pointer - player_position()
	view.face_target(pointer)
	session.send_action("attack", [direction.normalized()])

## Whether a press of the left button may begin a line of trench. Whatever stands under the pointer comes first.
func _can_mark_trench() -> bool:
	if strategy or not panel.is_empty() or resident_zone_selecting or _pointer_builds() or _is_down() \
			or not Resources.tool_matches("shovel", equipped_item()) or _foe_near():
		return false
	var pointer := pointer_on_map()
	var source: String = view.resource_at_point(pointer).get("source", "")
	return (source.is_empty() or source in Placement.COVERED_SOURCES) and _resident_at_pointer().is_empty() \
		and _combat_target().is_empty()

func _cancel_unhandled_trench(id: int) -> void:
	if id == trench_drag_id:
		trench_drag_start = Vector2i.MAX

func _is_marked_trench(cell: Vector2i) -> bool:
	return not strategy and panel.is_empty() and Resources.tool_matches("shovel", equipped_item()) \
		and Trenches.plan_cells(frame.get("trench_plan", PackedInt32Array())).has(cell)

func _trench_line_code(cell: Vector2i, cells: Array[Vector2i]) -> String:
	var stamp := [trench_drag_start, cell, fence_horizontal_first, frame_serial]
	if trench_line_stamp != stamp:
		trench_line_stamp = stamp
		trench_line_code = Trenches.line_problem(world, frame, own_id, cells, Trenches.is_too_long(trench_drag_start, cell),
			Trenches.plan_cells(frame.get("trench_plan", PackedInt32Array())), _landmarks())
	return trench_line_code

## A click digs one cell beside the hero, a drag marks a whole line.
func _place_trench_drag(cell: Vector2i) -> void:
	var first := trench_drag_start
	if first == cell:
		trench_drag_start = Vector2i.MAX
		primary()
		return
	var reason := _trench_line_code(cell, Trenches.line_cells(world, first, cell, fence_horizontal_first))
	trench_drag_start = Vector2i.MAX
	if not reason.is_empty():
		hud.notify(message(reason))
		return
	session.send_action("dig_line", [[first, cell], fence_horizontal_first])

func _dig(cell: Vector2i) -> void:
	var reason := _trench_code(cell)
	if not reason.is_empty():
		hud.notify(message(reason))
		return
	view.face_target(Vector2(cell))
	session.send_action("dig", [cell])

func _trench_code(cell: Vector2i) -> String:
	if trench_cell != cell or trench_serial != frame_serial:
		trench_cell = cell
		trench_serial = frame_serial
		trench_code = Trenches.problem(world, frame, own_id, cell, _landmarks())
	return trench_code

func _landmarks() -> Dictionary:
	return Obstacles.landmarks(frame.get("sites", {}), frame.get("camps", {}), frame.get("captives", {}))

## A hero with a shovel sees which cell the next click would dig, or the line that is being drawn.
func _mark_trench(blocked: bool) -> void:
	var cell := cursor_cell()
	if trench_drag_start != Vector2i.MAX and (blocked or strategy or not Resources.tool_matches("shovel", equipped_item())):
		trench_drag_start = Vector2i.MAX
	if trench_drag_start != Vector2i.MAX and trench_drag_start != cell:
		var too_long := Trenches.is_too_long(trench_drag_start, cell)
		var cells: Array[Vector2i] = [trench_drag_start, cell]
		if not too_long:
			cells = Trenches.line_cells(world, trench_drag_start, cell, fence_horizontal_first)
		view.trench_works.mark(cells, _trench_line_code(cell, cells).is_empty(), view.surface_revision())
		return
	if blocked or strategy or not panel.is_empty() or _pointer_builds() or _is_down() \
			or not Resources.tool_matches("shovel", equipped_item()) or not view.resource_at_point(pointer_on_map()).is_empty() \
			or player_position().distance_to(Vector2(cell)) > Trenches.REACH * 2.0 or player_record().get("digging", {}).get("cell") == cell \
			or (_is_marked_trench(cell) and not _trench_code(cell).is_empty()):
		view.trench_works.clear_mark()
		return
	view.trench_works.mark([cell] as Array[Vector2i], _trench_code(cell).is_empty(), view.surface_revision())

func _trench_hint() -> String:
	if trench_drag_start != Vector2i.MAX and trench_drag_start != cursor_cell():
		var cells := Trenches.line_cells(world, trench_drag_start, cursor_cell(), fence_horizontal_first)
		var reason := _trench_line_code(cursor_cell(), cells)
		if not reason.is_empty():
			return message(reason)
		return loc("Отпустите ЛКМ · Разметить клеток: %d\nALT · Другой угол   ПКМ · Отмена", "Release LMB · Mark tiles: %d\nALT · Other corner   RMB · Cancel") % cells.size()
	var digging: Dictionary = player_record().get("digging", {})
	if not digging.is_empty():
		var verb := loc("Засыпаем ров", "Filling in the trench") if world.is_trench(digging.cell) else loc("Копаем ров", "Digging a trench")
		return "%s · %d%%" % [verb, floori(100.0 * float(digging.share))]
	if not Resources.tool_matches("shovel", equipped_item()):
		return ""
	if _is_marked_trench(cursor_cell()):
		return loc("ПКМ · Убрать разметку рва", "RMB · Remove the trench marks")
	var line := loc("Зажмите ЛКМ и ведите · Разметить линию", "Hold LMB and drag · Mark a line")
	var reason := _trench_code(cursor_cell())
	if not reason.is_empty():
		return line if reason == "too_far" else ""
	return (loc("ЛКМ · Засыпать ров · 30 с", "LMB · Fill in the trench · 30 s") if world.is_trench(cursor_cell())
		else loc("ЛКМ · Копать ров · 30 с", "LMB · Dig a trench · 30 s")) + "\n" + line

func _combat_target() -> Dictionary:
	var pointer := pointer_on_map()
	var aim: Dictionary = view.building_attack_target(pointer_on_screen())
	var before_distance := float(aim.get("distance", INF))
	var bandit_id: String = view.bandit_at_point(pointer, before_distance)
	var bandit: Dictionary = frame.get("bandits", {}).get(bandit_id, {})
	if not bandit.is_empty() and float(bandit.get("health", 100.0)) > 0.0:
		return {"id": bandit_id, "point": point(bandit)}
	var animal_id: String = view.animal_at_point(pointer, before_distance)
	var animal: Dictionary = frame.get("animals", {}).get(animal_id, {})
	if not animal.is_empty() and animal.get("state") != "dead" and float(animal.get("health", 100.0)) > 0.0:
		return {"id": animal_id, "point": point(animal)}
	var tar_id: String = view.building_at_point(pointer) if equipped_item() == "bow" else ""
	var tar: Dictionary = frame.get("buildings", {}).get(tar_id, {})
	if tar.get("type") == "tar_patch" and float(tar.progress) >= 100.0 and not tar.has("alight"):
		return {"id": tar_id, "point": point(tar)}
	return {}

func _attack_target(id: String, target: Vector2, bow_release := false) -> void:
	var direction := target - player_position()
	if direction.is_zero_approx():
		direction = Vector2.DOWN
	view.face_target(target)
	if bow_release:
		session.send_action("bow_release", [direction.normalized(), id, bow_gesture])
	else:
		session.send_action("attack", [direction.normalized(), id])

func gather() -> void:
	_act_on(_interaction_target())

func _act_on(target: Dictionary) -> void:
	var id := str(target.get("id", ""))
	match target.action:
		"rescue", "open_chest", "tend", "welcome", "pickup", "lift", "talk": session.send_action(target.action, [id])
		"light_brazier":
			view.face_target(target.at)
			session.send_action("light_brazier", target.brazier)
		"book": _open_resident_book()
		"work": _manual_build(id)
		"storage": _open_storage(id)
		"building": _open_building_use(id)
		"resource":
			var cell: Vector2i = target.cell
			view.face_target(Vector2(cell))
			session.send_action("mine" if target.source in MINE_SOURCES else "gather", [cell])
		"river":
			view.face_target(RiverWorks.work_point(view.river.sites[id], player_position()))
			session.send_action("river", [id])
		"feedback": hud.notify(message(target.code))

func _interaction_target() -> Dictionary:
	var friend := _fallen_friend()
	if not friend.is_empty():
		return {"action": "lift", "id": friend}
	if player_record().has("river_work"):
		return {"action": "river", "id": player_record().river_work.site}
	var working: String = frame.get("manual_work", "")
	if not working.is_empty() and _building_within_reach(working) and not str(frame.buildings[working].get("fence_line", "")).is_empty():
		return {"action": "work", "id": working}
	var captive_id: String = view.get_nearby_captive_id()
	var captive: Dictionary = frame.get("captives", {}).get(captive_id, {})
	if not captive.is_empty() and int(captive.get("remaining", 0)) == 0:
		return {"action": "rescue", "id": captive_id}
	var brazier: Array = view.get_nearby_brazier()
	if not brazier.is_empty():
		return {"action": "light_brazier", "brazier": brazier, "at": Places.braziers(frame.camps[brazier[0]])[brazier[1]]}
	var chest_id: String = view.get_nearby_chest_id()
	var chest_camp: Dictionary = frame.get("camps", {}).get(chest_id, {})
	if not chest_camp.is_empty() and int(chest_camp.remaining) == 0:
		return {"action": "open_chest", "id": chest_id}
	var refugee: String = view.get_nearby_refugee_id()
	if not refugee.is_empty():
		return {"action": "welcome", "id": refugee}
	var stranger: String = view.get_nearby_stranger_id()
	if not stranger.is_empty():
		if not frame.events[stranger].has("invite"):
			return {"action": "tend", "id": stranger}
		if view.get_nearby_drop_id().is_empty():
			return {"action": "welcome", "id": stranger}
	var sitter := _sitter_at_pointer()
	if not sitter.is_empty():
		return {"action": "talk", "id": sitter}
	var target := _aimed_target()
	if target.is_empty():
		target = _target_by_pointer()
	# Whoever stands at a bridge or a dam came for it, not for the grass on the bank.
	if target.get("action", "resource") == "resource":
		var crossing := RiverWorks.nearby(view.river.sites, player_position())
		if not crossing.is_empty() and not world.is_bridged(Vector2i(player_position().round())):
			return {"action": "river", "id": crossing}
	if not target.is_empty():
		return target
	# A fence or a trap in good order answers only when nothing else is at hand.
	var building := _near_building()
	if not building.is_empty():
		return {"action": "building", "id": building}
	if not captive.is_empty() or not chest_camp.is_empty():
		return {"action": "feedback", "code": "captive_guarded"}
	var held := equipped_item()
	if held in ["pickaxe", "iron_pickaxe"]:
		return {"action": "feedback", "code": "mine_control"}
	if held == "axe":
		return {"action": "feedback", "code": "no_tree_nearby"}
	return {"action": "feedback", "code": "nothing_to_pick_up"}

## Elshibek under the pointer, while he sits and does not fight.
func _sitter_at_pointer() -> String:
	var id: String = view.bandit_at_point(pointer_on_map())
	return id if frame.get("bandits", {}).get(id, {}).get("state", "") == "sit" else ""

## What the pointer rests on, if the hero can reach it.
func _aimed_target() -> Dictionary:
	var screen := pointer_on_screen()
	if _book_available() and view.book_at_screen_point(screen):
		return {"action": "book"}
	var drop: String = view.drop_under_cursor(screen)
	if not drop.is_empty():
		return {"action": "pickup", "id": drop}
	var drawn := str(view.building_attack_target(screen).get("id", ""))
	if _building_within_reach(drawn):
		return _building_target(drawn, true)
	var pointer := pointer_on_map()
	var covered: String = view.building_at_point(pointer)
	var resource := _pointed_resource(pointer)
	# Grass and stones in front of a building do not hide it. A tree does.
	if resource.get("source", "") != "wood" and _building_within_reach(covered):
		return _building_target(covered, true)
	return resource

## With the pointer on nothing, everything within reach competes, and the closest to the pointer wins.
func _target_by_pointer() -> Dictionary:
	var pointer := pointer_on_map()
	var best := {}
	var closest := INF
	for id: String in view.drops_in_reach():
		var distance := pointer.distance_to(point(frame.drops[id]))
		if distance < closest:
			closest = distance
			best = {"action": "pickup", "id": id}
	var buildings: Dictionary = frame.get("buildings", {})
	for id: String in buildings:
		var building: Dictionary = buildings[id]
		if not _building_within_reach(id) or (Placement.is_open_sided(str(building.type)) and not Placement.is_gate(building)
				and not building.has("sprung") and not _building_needs_work(building)):
			continue
		for cell in Placement.building_cells(building):
			var distance := pointer.distance_to(Vector2(cell))
			if distance < closest:
				closest = distance
				best = _building_target(id, false)
	if _book_available() and pointer.distance_to(view.book_position()) < closest:
		best = {"action": "book"}
	# Plants grow everywhere, so they do not compete with a door or a thing on the ground.
	return best if not best.is_empty() else _near_resource()

func _building_target(id: String, aimed: bool) -> Dictionary:
	var building: Dictionary = frame.buildings[id]
	if building.has("sprung"):
		return {"action": "work", "id": id}
	# Pointing at a damaged warehouse or house offers the repair. Otherwise its door opens.
	if aimed and _building_needs_repair(building):
		return {"action": "building", "id": id}
	if _building_needs_work(building):
		return {"action": "work", "id": id}
	if _direct_storage(building) and (aimed or _storage_in_reach(id)):
		return {"action": "storage", "id": id}
	return {"action": "building", "id": id}

## In a fight a click has to strike, whatever lies under the pointer.
func _foe_near() -> bool:
	var origin := player_position()
	for foe: Dictionary in frame.get("bandits", {}).values():
		if float(foe.get("health", 100.0)) > 0.0 and origin.distance_to(point(foe)) <= FOE_NEAR:
			return true
	return false

func _pointed_resource(pointer: Vector2) -> Dictionary:
	var pointed: Dictionary = view.resource_at_point(pointer)
	if not pointed.is_empty() and player_position().distance_squared_to(Vector2(pointed.cell)) <= RANGE_SQUARED \
			and _resource_tool_ready(pointed.source, equipped_item()):
		return {"action": "resource", "cell": pointed.cell, "source": pointed.source}
	return {}

func _near_resource() -> Dictionary:
	var origin := player_position()
	var held := equipped_item()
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
	return Resources.tool_matches(rule.tool, held)

## The tree that the axe in the hand would strike now.
func _tree_to_fell() -> Vector2i:
	if strategy or not panel.is_empty() or _pointer_builds() or _modal_open() or _is_down() \
			or not Resources.tool_matches("axe", equipped_item()):
		return Vector2i.MAX
	var target := _pointed_resource(pointer_on_map())
	if target.is_empty():
		target = _near_resource()
	return target.cell if target.get("source") == "wood" else Vector2i.MAX

func _update_interaction_hint() -> void:
	interaction_mark = ["", ""]
	_refresh_interaction_hint()
	view.set_interaction_target(interaction_mark[0], interaction_mark[1], hud.interaction_hint.replace(" · ", "  ") if interaction_mark[0] == "buildings" else "")

func _refresh_interaction_hint() -> void:
	var hint := ""
	if not frame.is_empty() and panel.is_empty() and not _pointer_builds() and not _modal_open():
		if _is_down():
			hud.set_interaction_hint("")
			return
		if strategy:
			if not _selected_resident_for_inspection().is_empty():
				var key := OS.get_keycode_string(settings.key("interact"))
				hint = "%s · %s" % [key, loc("Инвентарь жителя", "Resident inventory")]
			hud.set_interaction_hint(hint)
			return
		if not _resident_at_pointer().is_empty() and _fallen_friend().is_empty():
			hud.set_interaction_hint(loc("ЛКМ · Инвентарь жителя", "LMB · Resident inventory"))
			return
		if player_record().has("digging") or trench_drag_start != Vector2i.MAX:
			hud.set_interaction_hint(_trench_hint())
			return
		var target := _interaction_target()
		var key := OS.get_keycode_string(settings.key("interact"))
		if target.action in ["work", "storage", "building"]:
			interaction_mark = ["buildings", target.id]
		elif target.action == "pickup":
			interaction_mark = ["drops", target.id]
		match target.action:
			"lift":
				var verb := loc("Отпустить", "Let go") if player_record().has("lifting") else loc("Поднять друга", "Help up")
				hint = "%s · %s · %s" % [key, verb, frame.fallen.get(target.id, {}).get("name", "")]
			"work":
				var site: Dictionary = frame.buildings[target.id]
				var upgrading := not str(site.get("upgrade_to", "")).is_empty()
				var progress := float(site.get("upgrade_progress", 0.0)) if upgrading else float(site.progress)
				var verb := loc("Строить", "Build") if not upgrading else loc("Улучшить", "Upgrade")
				if site.has("sprung"):
					verb = _rearm_label(site.type)
					progress = 100.0 * float(site.hp) / float(Economy.BUILDINGS[site.type].hit_points)
				if _is_center_rebuild_site(target.id, site):
					verb = loc("Достроить", "Finish")
				if _construction_waits_for_center(target.id, site):
					verb = loc("Осмотреть стройплощадку", "Inspect construction site")
				elif frame.get("manual_work", "") == target.id:
					verb = loc("Остановить работу", "Stop work")
				hint = "%s · %s · %s %d%%" % [key, verb, hud.building_name(site.type), floori(progress)]
			"resource": hint = _resource_hint(target, key)
			"talk": hint = loc("ЛКМ · Поговорить с Елшибеком", "LMB · Talk to Elshibek")
			"river": hint = _river_hint(target.id, key)
			"feedback": hint = _hover_hint()
			# Pickups, captives and chests already display a prompt next to their sprites.
			"storage": hint = "%s · %s" % [key, loc("Открыть амбар", "Open storehouse")
				if frame.buildings.get(target.id, {}).get("type") == "warehouse" else loc("Открыть свой дом", "Open your house")]
			"book": hint = "%s · %s" % [key, loc("Открыть книгу поселения", "Open the settlement ledger")]
			"building":
				var building: Dictionary = frame.buildings[target.id]
				var caption: String = hud.building_name(building.type)
				if _building_needs_repair(building):
					caption = loc("Осмотреть и ремонтировать · %s", "Inspect and repair · %s") % caption
				hint = "%s · %s" % [key, caption]
	hud.set_interaction_hint(hint)

func _river_hint(id: String, key: String) -> String:
	var state: Dictionary = view.river.states.get(id, {})
	var kind: String = view.river.sites[id].kind
	var work: Dictionary = player_record().get("river_work", {})
	if work.get("site") == id:
		var verb := loc("Чиним плотину", "Mending the dam")
		if kind == RiverSites.BRIDGE:
			verb = loc("Чиним мост", "Mending the bridge") if state.broken else loc("Ломаем мост", "Breaking the bridge")
		return "%s · %d%% · %s · %s" % [verb, floori(100.0 * float(work.share)), key, loc("Остановиться", "Stop")]
	var price: String = hud.cost_text(RiverWorks.price(kind))
	if kind == RiverSites.BRIDGE:
		return "%s · %s" % [key, loc("Починить мост · ", "Mend the bridge · ") + price if state.broken else loc("Сломать мост", "Break the bridge")]
	match str(state.state):
		RiverWorks.FILLING: return loc("Плотина набирает воду · %d%%", "The dam is filling up · %d%%") % floori(100.0 * float(state.share))
		RiverWorks.READY: return "%s · %s" % [key, loc("Открыть плотину", "Open the dam")]
		RiverWorks.FLOOD: return loc("Вода идёт вниз по реке", "The water runs down the river")
	return "%s · %s" % [key, loc("Починить старую плотину · ", "Mend the old dam · ") + price]

## Whoever is near hears what has become of a bridge or a dam.
func _observe_river(before: Dictionary, now: Dictionary) -> void:
	for id: String in now:
		if not before.has(id) or not view.river.sites.has(id):
			continue
		var near := player_position().distance_to(Vector2(view.river.sites[id].near)) <= RIVER_NEWS_DISTANCE
		if now[id].has("broken"):
			if near and now[id].broken != before[id].broken:
				hud.notify(loc("Мост сломан. Серым Плащам придётся идти в обход.", "The bridge is down. The Greycloaks have to go around.") if now[id].broken
					else loc("Мост снова цел.", "The bridge is whole again."))
		elif now[id].state != before[id].state:
			if near and now[id].state == RiverWorks.FILLING:
				hud.notify(loc("Плотина закрыта. Вода наберётся примерно за две минуты.", "The dam is shut. It fills up in about two minutes."))
			elif now[id].state == RiverWorks.READY:
				hud.notify(loc("Плотина полна. Откройте её, когда Серые Плащи пойдут вброд.", "The dam is full. Open it when the Greycloaks wade through the ford."))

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
	if site.get("owner") == settlement_owner() and _building_needs_work(site):
		return loc("Подойдите ко входу на стройплощадку", "Approach the construction site entrance")
	if site.get("owner") == settlement_owner() and not Placement.is_open_sided(str(site.type)) \
			and player_position().distance_to(point(site)) <= FAR_HINT:
		return loc("Подойдите ко входу · %s", "Approach the entrance · %s") % hud.building_name(site.type)
	var resource: Dictionary = view.resource_at_point(pointer)
	if resource.is_empty():
		var trench := _trench_hint()
		return trench if not trench.is_empty() else _nearby_resident_hint()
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
		return Items.base_item(slots[equipped].get("item", ""))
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
	if Placement.is_fence(selected_build):
		var controls := loc("Протяните ЛКМ · Alt меняет направление угла · ПКМ отменяет",
			"Drag with LMB · Alt changes the corner direction · RMB cancels")
		return controls if reason.is_empty() else message(reason) + "\n" + controls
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
	return building.get("owner") == settlement_owner() and _interaction_distance_squared(building) <= RANGE_SQUARED

func _interaction_distance_squared(building: Dictionary) -> float:
	if Placement.is_gate(building):
		var position := player_position()
		var closest := INF
		for cell in Placement.building_cells(building):
			closest = minf(closest, position.distance_squared_to(Vector2(cell)))
		return closest
	var target := point(building) if Placement.is_open_sided(str(building.get("type", ""))) else Vector2(Placement.entrance_of(building))
	return player_position().distance_squared_to(target)

## What has to be done with a trap that has gone off.
func _rearm_label(kind: String) -> String:
	return loc("Накрыть яму", "Cover the pit") if kind == "spike_pit" else loc("Взвести капкан", "Set the trap")

func _building_needs_work(building: Dictionary) -> bool:
	return float(building.get("progress", 100.0)) < 100.0 or not str(building.get("upgrade_to", "")).is_empty() or _fence_sections_left(building) > 0

func _building_needs_repair(building: Dictionary) -> bool:
	if float(building.get("progress", 100.0)) < 100.0:
		return false
	if not frame.get("center_rebuild_required", false) and not str(building.get("upgrade_to", "")).is_empty():
		return false
	var definition: Resource = Economy.BUILDINGS.get(str(building.get("type", "")))
	if definition == null:
		return false
	var max_hp := float(building.get("max_hp", definition.hit_points))
	return float(building.get("hp", max_hp)) < max_hp

func _can_pay_repair(building: Dictionary) -> bool:
	var materials: Dictionary = frame.get("available_materials", {})
	var price := RepairCost.price(building, minf(1.0, RepairCost.missing(building)), float(frame.get("repair_share", 1.0)))
	return price.keys().all(func(item: String) -> bool: return int(materials.get(item, 0)) >= int(price[item]))

func _is_center_rebuild_site(id: String, building: Dictionary) -> bool:
	return bool(frame.get("center_rebuild_placed", false)) and building.get("type") == "settlement_center" \
		and id == frame.get("own_settlement", {}).get("center_rebuild_site", id) and float(building.get("progress", 100.0)) < 100.0

func _construction_waits_for_center(id: String, building: Dictionary) -> bool:
	return bool(frame.get("center_rebuild_required", false)) and not _is_center_rebuild_site(id, building) \
		and not _building_needs_repair(building)

func _fence_sections_left(building: Dictionary) -> int:
	var line: String = building.get("fence_line", "")
	if line.is_empty():
		return 0
	var remaining := 0
	for section: Dictionary in frame.get("buildings", {}).values():
		if section.get("fence_line") == line and float(section.get("progress", 100.0)) < 100.0:
			remaining += 1
	return remaining

func _near_building(unfinished := false) -> String:
	var closest := RANGE_SQUARED
	var found := ""
	var buildings: Dictionary = frame.get("buildings", {})
	for id: String in buildings:
		var building: Dictionary = buildings[id]
		if building.get("owner") != settlement_owner() or (unfinished and not _building_needs_work(building)):
			continue
		var distance := _interaction_distance_squared(building)
		if distance <= closest:
			found = id
			closest = distance
		elif found.is_empty() and not unfinished and Drawbridge.is_at_far_end(view.bridges.get(id, []), player_position()):
			found = id
	return found

func _open_building_use(id: String) -> void:
	if panel != "building_use":
		toggle_panel("building_use")
	active_building = id
	var building: Dictionary = frame.get("buildings", {}).get(id, {})
	view.set_building_selected(id if not strategy and Placement.is_fence(str(building.get("type", ""))) else "")
	_refresh_building_use()

func _direct_storage(building: Dictionary) -> bool:
	return building.get("owner") == settlement_owner() and float(building.get("progress", 0.0)) >= 100.0 \
		and (building.get("type") == "warehouse" or _opens_house(building))

## The server lists a house among the storages only for the player who keeps it.
func _opens_house(building: Dictionary) -> bool:
	if building.get("type") != "player_house":
		return false
	var keeper := str(building.get("keeper", ""))
	return keeper == own_id if not keeper.is_empty() else int(frame.get("own_houses", 0)) == 0

func _storage_in_reach(id: String) -> bool:
	var storage: Dictionary = frame.get("storages", {}).get(id, {})
	return storage.get("type") in ["warehouse", "player_house"] \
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
	var home: bool = storage.type == "player_house"
	var title: String = hud.building_name(storage.type)
	chest_view.refresh(title, frame.get("bag", []), storage.get("stock", {}), int(frame.get("equipped", 0)),
		home, int(storage.get("capacity", -1)), storage.get("next_uses", {}))

func _home_store(mode: String) -> void:
	if panel == "storage" and _storage_in_reach(active_storage_id) and frame.storages[active_storage_id].type == "player_house":
		session.send_action("home_store", [active_storage_id, mode])

func _stock_move(entry: Array, quantity: int) -> void:
	if panel == "storage" and _storage_in_reach(active_storage_id):
		session.send_action("stock_move", [active_storage_id, entry, quantity])

func _manual_build(id: String) -> void:
	if str(frame.get("manual_work", "")) == id:
		session.send_action("work_stop")
	elif not _construction_waits_for_center(id, frame.buildings[id]):
		view.face_target(point(frame.buildings[id]))
		session.send_action("work", [id])
	_open_building_use(id)

func _trap_detail(building: Dictionary) -> String:
	match str(building.type):
		"log_trap":
			if building.has("sprung"):
				var wait := ceili(float(building.get("reload_at", 0.0)) - float(frame.get("game_time", 0.0)))
				if wait > 0:
					return loc("Перезарядка · ещё %d с", "Reloading · %d s left") % wait
				var pocket: Dictionary = frame.get("available_materials", {})
				if int(pocket.get("wood", 0)) < 2 and float(building.hp) <= 1.0:
					return loc("Не хватает двух единиц древесины", "Two wood are needed to reload")
				return loc("После срабатывания · зарядите брёвна повторно", "Triggered · reload the logs")
			return loc("Готово · брёвна поражают группу и отбрасывают врагов", "Ready · logs damage and knock back a group")
		"stake_trench":
			return loc("Колья замедляют и ранят врагов. Прочность %d / %d", "Stakes slow and wound enemies. Durability %d / %d") % [
				roundi(float(building.hp)), roundi(float(Economy.BUILDINGS.stake_trench.hit_points))]
		"spike_pit":
			if building.has("sprung"):
				return loc("Яма открыта, враги её обходят. Накройте её снова.", "The pit is open and enemies walk around it. Cover it again.")
			return loc("Яма накрыта ветками. Первый враг, который наступит, упадёт на колья. Свои знают о ней и не падают.",
				"The pit is covered with branches. The first enemy to step on it falls onto the stakes. Friends know about it.")
		"jaw_trap":
			if building.has("sprung"):
				return loc("Капкан захлопнулся. Взведите его снова.", "The trap has snapped shut. Set it again.")
			return loc("Капкан взведён. Он держит врага на месте, пока тот не вырвется. Своих не трогает.",
				"The trap is set. It holds an enemy in place until they break free. It does not harm friends.")
	if building.has("alight"):
		return loc("Смола горит. Огонь ранит и своих.", "The tar is burning. The fire hurts friends too.")
	return loc("Враги вязнут в смоле. Выстрелите в неё из лука, и она загорится. Соседние лужи загорятся следом. Огонь ранит и своих.",
		"Enemies get stuck in tar. Shoot it with a bow to set it on fire. Patches next to it catch fire too. The fire hurts friends as well.")

func _refresh_building_use() -> void:
	var building: Dictionary = frame.get("buildings", {}).get(active_building, {})
	var near := _building_within_reach(active_building)
	var fence := Placement.is_fence(str(building.get("type", "")))
	var finished_fence := fence and float(building.get("progress", 0.0)) >= 100.0
	if building.get("owner") != settlement_owner() or (not strategy and not near and not finished_fence):
		toggle_panel("")
		return
	var kind: String = building.type
	var definition: Resource = Economy.BUILDINGS[kind]
	var function_id: String = definition.function_id
	var actions := []
	var detail := ""
	var progress := float(building.get("progress", 100.0))
	var working := str(frame.get("manual_work", "")) == active_building
	var upgrade_to := str(building.get("upgrade_to", ""))
	var sections_left := _fence_sections_left(building)
	var needs_repair := _building_needs_repair(building)
	if not upgrade_to.is_empty() and not needs_repair:
		var project: Dictionary = building.get("fort_project", {})
		var upgrade_title := loc("Установка баллисты", "Mounting a ballista") if project.get("mount", false) else (
			loc("Улучшение до уровня %d", "Upgrading to level %d") % int(project.get("tier", 2)))
		detail = loc("%s · %s\nГотовность %d%%", "%s · %s\nProgress %d%%") % [
			upgrade_title, hud.building_name(upgrade_to), roundi(float(building.get("upgrade_progress", 0.0)))]
		var label := loc("Остановить улучшение", "Stop upgrade") if working else loc("Продолжить улучшение", "Continue upgrade")
		actions.append([label, "work_stop" if working else "work"])
	elif sections_left > 0 and not needs_repair:
		detail = loc("Осталось секций: %d. Стройте с этой клетки.", "Sections left: %d. Build from here.") % sections_left
		actions.append([loc("Остановить строительство", "Stop building") if working else loc("Строить линию", "Build fence line"),
			"work_stop" if working else "work"])
	elif progress < 100.0:
		detail = loc("Готовность %d%%. Стройте у входа.", "Progress %d%%. Work at the entrance.") % roundi(progress)
		var work_label := loc("Строить", "Build")
		if _is_center_rebuild_site(active_building, building):
			detail = loc("Восстановление вечевого двора · %d%%. Достройте его у входа.", "Rebuilding the council yard · %d%%. Work at the entrance to finish it.") % roundi(progress)
			work_label = loc("Достроить вечевой двор", "Finish the council yard")
		actions.append([loc("Остановить строительство", "Stop building") if working else work_label, "work_stop" if working else "work"])
	else:
		var max_hp := float(building.get("max_hp", definition.hit_points))
		var hp := float(building.get("hp", max_hp))
		detail = loc("Состояние %d / %d", "Condition %d / %d") % [roundi(hp), roundi(max_hp)]
		if needs_repair:
			var repair := _rearm_label(kind) if building.has("sprung") else loc("Ремонтировать", "Repair")
			actions.append([loc("Остановить ремонт", "Stop repair") if working else repair, "work_stop" if working else "work",
				not working and not _can_pay_repair(building)])
			var price := RepairCost.full_price(building, float(frame.get("repair_share", 1.0)))
			if not price.is_empty():
				detail += "\n" + loc("Ремонт · есть / нужно\n%s", "Repair · have / need\n%s") % hud.cost_text(price, frame.get("available_materials", {}))
		match function_id:
			"management":
				if _book_available() and Placement.entrance_of(building) == frame.resident_book.altar:
					actions.append([loc("Открыть книгу поселения", "Open the settlement ledger"), "resident_book"])
			"builder": actions.append([loc("Поселение", "Settlement"), "settlement"])
			"storage":
				actions.append([loc("Открыть амбар", "Open storehouse"), "open_storage"])
			"rest", "housing", "home":
				var own_house := _opens_house(building)
				actions.append([loc("Отдохнуть и закрепить кровать", "Rest and claim bed") if own_house else loc("Отдохнуть", "Rest"), "rest"])
				if own_house:
					actions.push_front([loc("Открыть свои вещи", "Open your belongings"), "open_storage"])
				elif function_id == "home":
					detail += "\n" + message("not_your_house")
			"water": actions.append([loc("Набрать воду", "Draw water"), "draw_water"])
			"hygiene": actions.append([loc("Помыться", "Wash"), "wash"])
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
			"trap":
				detail = _trap_detail(building)
			"ballista":
				detail += "\n" + loc("Сама стреляет по Серым Плащам во время набега. Достаёт на 14 клеток, перезаряжается 5 секунд.",
					"Shoots at Greycloaks by itself during a raid. It reaches 14 tiles and reloads in 5 seconds.")
			"marker":
				actions.append([loc("Убрать отметку", "Hide marker") if building.get("marked", true) else loc("Показать отметку", "Show marker"), "mark"])
		if Pack.is_workstation(kind):
			actions.append([loc("Открыть грядку", "Open plot") if kind == "garden" else loc("Открыть рецепты", "Open recipes"), "recipes"])
	if progress >= 100.0 and kind in Places.BLESSED and frame.get("boons", {}).has("walls"):
		detail += "\n" + loc("Благословение святилища: выдерживает в полтора раза больше ударов", "Blessing of the shrine: takes half again as many blows")
	var title := ""
	if kind == "player_house" and not str(building.get("keeper_name", "")).is_empty():
		title = loc("Дом хранителя · %s", "Keeper’s house · %s") % building.keeper_name
	var forts = Fortifications
	if forts.supports(building) and progress >= 100.0:
		var tier: int = forts.level(building)
		if tier < forts.MAX_LEVEL and upgrade_to.is_empty():
			var next_hp: int = roundi(forts.new_strength(building, tier + 1))
			detail += "\n" + loc("Уровень %d → %d · прочность %d → %d", "Level %d → %d · durability %d → %d") % [
				tier, tier + 1, roundi(forts.new_strength(building, tier)), next_hp]
			detail += "\n" + hud.cost_text(forts.upgrade_price(building), frame.get("available_materials", {}))
			actions.append([loc("Укрепить", "Fortify"), "fortify"])
		var archers := 0
		if forts.deck_height(building) > 0.0:
			var hero := player_record()
			var aboard: bool = hero.get("fort_stand") == active_building
			var climb_action := "descend_fort" if aboard else "ascend_fort"
			if not forts.is_wall_deck(building):
				actions.append([loc("Спуститься", "Descend") if aboard else loc("Подняться", "Climb"), climb_action])
			elif building.has("fort_ladder"):
				var at_foot: bool = player_position().distance_to(point(building) + Vector2(forts.WallLadder.direction(building))) <= forts.WallLadder.FOOT_REACH
				var label := loc("Спуститься по лестнице", "Walk down the stairs") if aboard else loc("Подняться по лестнице", "Walk up the stairs")
				actions.append([label, climb_action, strategy or (not aboard and (not at_foot or hero.has("fort_stand")))])
				if near and at_foot and not hero.has("fort_stand") and not strategy:
					actions.append([loc("Снять лестницу", "Remove stairs"), "remove_fort_ladder"])
				elif not aboard and not strategy:
					detail += "\n" + loc("Подойдите к основанию лестницы.", "Stand at the foot of the stairs.")
			else:
				detail += "\n" + loc("Лестница с разворотом · %s", "Switchback stairs · %s") % hud.cost_text(forts.LADDER_COST, frame.get("available_materials", {}))
				detail += "\n" + loc("Подойдите к стене с той стороны, где нужна лестница.", "Approach the wall from the side where you want the stairs.")
				actions.append([loc("Поставить лестницу", "Build stairs"), "install_fort_ladder", strategy or not near or hero.has("fort_stand")])
			if forts.is_wall_deck(building):
				# Residents include archers still travelling outside the player's view.
				var orders := Fortifications.guards_at(frame.get("residents", frame.get("npcs", {})), building.owner, active_building)
				archers = orders.size()
				var capacity: int = forts.WALL_GUARD_OFFSETS.size()
				if forts.wall_armed(building):
					detail += "\n" + message("fort_guard_armed")
				else:
					detail += "\n" + loc("Назначено лучников · %d/%d", "Archers assigned · %d/%d") % [archers, capacity]
					var pending := 0
					for guard: Dictionary in orders:
						if not guard.has("fort_stand"):
							pending += 1
					if pending > 0:
						detail += " · " + loc("В пути %d", "On the way %d") % pending
					actions.append([loc("Добавить лучника", "Post archer"), "post_wall_guard", archers >= capacity])
				if archers > 0:
					actions.append([loc("Отозвать лучника", "Recall archer"), "recall_wall_guard"])
			else:
				actions.append([loc("Назначить или отозвать лучника", "Post or recall archer"), "post_wall_guard"])
		if forts.can_mount(building) and upgrade_to.is_empty():
			detail += "\n" + loc("Крепление для баллисты · %s", "Ballista mount · %s") % hud.cost_text(forts.MOUNT_COST, frame.get("available_materials", {}))
			actions.append([loc("Установить баллисту", "Mount ballista"), "mount_ballista", archers > 0])
	if fence:
		var ladder: Dictionary = frame.get("raid", {}).get("ladders", {}).get(active_building, {})
		if not ladder.is_empty():
			detail += "\n" + loc("Осадная лестница · прочность %d", "Siege ladder · durability %d") % int(ladder.hp)
			actions.push_front([loc("Ударить по лестнице", "Strike ladder"), "break_ladder"])
		var level: int = Fortifications.level(building)
		detail = loc("Уровень %d", "Level %d") % level + "\n" + detail
		if Placement.is_gate(building):
			title = loc("Деревянные ворота", "Wooden gate") if kind == "wood_fence" else loc("Каменные ворота", "Stone gate")
			var span := Placement.gate_span(building)
			if span > 1:
				detail += "\n" + loc("Ширина 3 секции", "Width 3 sections")
			elif progress >= 100.0 and upgrade_to.is_empty():
				if view.fence_gate_axis(active_building).is_empty():
					detail += "\n" + message("gate_straight_required")
				else:
					actions.push_front([loc("Расширить до трёх секций", "Widen to three sections"), "convert_gate"])
			if building.get("oil_cauldron", false):
				var wait := ceili(maxf(0.0, float(building.get("oil_ready_at", 0.0)) - float(frame.get("game_time", 0.0))))
				detail += "\n" + (loc("Котёл готов", "Cauldron ready") if wait == 0 else loc("Котёл · перезарядка %d с", "Cauldron · reload %d s") % wait)
				actions.append([loc("Вылить масло", "Pour oil"), "pour_oil", wait > 0])
				actions.append([loc("Перейти на ручное управление", "Set manual control") if building.get("oil_guard", false)
					else loc("Разрешить стражнику выливать масло", "Let a guard pour oil"), "oil_guard"])
			elif GateDefenses.can_install(building):
				detail += "\n" + hud.cost_text(GateDefenses.INSTALL, frame.get("available_materials", {}))
				actions.append([loc("Установить котёл", "Install cauldron"), "install_oil"])
			var open := Placement.gate_open(building)
			if view.bridges.has(active_building):
				detail += "\n" + (loc("Мост опущен", "The bridge is down") if open else loc("Мост поднят", "The bridge is up"))
			elif Drawbridge.is_out_of_reach(world, building):
				detail += "\n" + _too_wide_for_bridge()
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
				actions.push_front([loc("Превратить три секции в ворота", "Convert three sections to a gate"), "convert_gate", missing])
				var planned := building.duplicate()
				planned.merge({"gate_axis": view.fence_gate_axis(active_building), "gate_span": Placement.WIDE_GATE_SPAN}, true)
				if not view.bridges_of(planned).is_empty():
					detail += "\n" + loc("Рядом вода: у ворот будет подъёмный мост.", "There is water beside it: the gate will have a drawbridge.")
				elif Drawbridge.is_out_of_reach(world, planned):
					detail += "\n" + _too_wide_for_bridge()
	if frame.get("center_rebuild_required", false):
		var locked := false
		for action: Array in actions:
			if action[1] in ["upgrade_fence", "convert_gate"] \
					or (action[1] == "work" and _construction_waits_for_center(active_building, building)):
				if action.size() < 3:
					action.append(true)
				else:
					action[2] = true
				locked = true
		if locked:
			detail += "\n" + message("rebuild_center_first")
	# A gate can also be opened from the far end of its bridge.
	var across := Drawbridge.is_at_far_end(view.bridges.get(active_building, []), player_position())
	if not near:
		if not across:
			detail += "\n" + (loc("Подойдите к секции забора.", "Approach the fence segment.") if fence
				else loc("Подойдите ко входу.", "Approach the entrance."))
		for action: Array in actions:
			if across and action[1] == "gate_toggle":
				continue
			if action.size() < 3:
				action.append(true)
			else:
				action[2] = true
	hud.update_interaction(kind, detail, actions, title)

func _too_wide_for_bridge() -> String:
	return loc("Мост не достанет до другого берега: он длиной до %d клеток.",
		"A bridge cannot reach the other bank: it is up to %d tiles long.") % Drawbridge.LONGEST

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

## The corner of the plot when the pointer holds a building by its middle.
func build_cell() -> Vector2i:
	var size := Placement.rotated_size(Economy.BUILDINGS[selected_build].footprint, build_turns)
	return cursor_cell() - (size - Vector2i.ONE) / 2

func pointer_on_map() -> Vector2:
	return view.pick_map(pointer_on_screen())

func pointer_on_screen() -> Vector2:
	return pointer_position if pointer_position.is_finite() else get_viewport().get_mouse_position()

## The left button places or takes down buildings instead of its usual work.
func _pointer_builds() -> bool:
	return demolishing or not selected_build.is_empty()

func _toggle_demolition() -> void:
	var start := not demolishing
	clear_build()
	if not start:
		return
	if resident_zone_selecting:
		_finish_resident_zone()
	if not panel.is_empty():
		toggle_panel("")
	_cancel_strategy_drag()
	_end_bow_draw()
	demolishing = true
	audio.play_cue("ui")

func _demolition_code(id: String) -> String:
	return Demolition.problem(frame.get("buildings", {}).get(id, {}), settlement_owner(), own_id, player_position())

func _waits_for_second_click(id: String) -> bool:
	return demolish_asked == id and Time.get_ticks_msec() - demolish_asked_msec < DEMOLISH_ASK_MSEC

func _mark_demolition() -> void:
	var controls := loc("ЛКМ снести · ПКМ выйти", "LMB demolish · RMB leave")
	var id: String = "" if _bow_over_ui(pointer_on_screen()) else view.building_under_cursor(pointer_on_screen())
	var building: Dictionary = frame.get("buildings", {}).get(id, {})
	if building.is_empty():
		view.clear_preview()
		hud.show_demolition(loc("Снос построек", "Demolition"), {}, loc("Наведите мышь на постройку · ПКМ выйти", "Point at a building · RMB leave"), true)
		return
	var problem := _demolition_code(id)
	view.set_demolition(id, problem.is_empty())
	var status := controls
	if not problem.is_empty():
		status = message(problem)
	elif _waits_for_second_click(id):
		status = loc("Нажмите ещё раз, чтобы снести.", "Click again to demolish.")
	hud.show_demolition(_demolition_title(building), Demolition.refund(building) if problem.is_empty() else {},
		status, problem.is_empty() and not _waits_for_second_click(id))

func _demolition_title(building: Dictionary) -> String:
	var kind: String = building.type
	if Placement.is_gate(building):
		return loc("Деревянные ворота", "Wooden gate") if kind == "wood_fence" else loc("Каменные ворота", "Stone gate")
	return hud.building_name(kind)

func _demolish_under_pointer() -> void:
	var id: String = view.building_under_cursor(pointer_on_screen())
	var building: Dictionary = frame.get("buildings", {}).get(id, {})
	if building.is_empty():
		return
	var problem := _demolition_code(id)
	if not problem.is_empty():
		hud.notify(message(problem))
		return
	if building.type in Demolition.PRECIOUS and not _waits_for_second_click(id):
		demolish_asked = id
		demolish_asked_msec = Time.get_ticks_msec()
		return
	if demolish_asked == id and Time.get_ticks_msec() - demolish_asked_msec < DEMOLISH_PAUSE_MSEC:
		return
	demolish_asked = ""
	session.send_action("demolish", [id])

func clear_build() -> void:
	selected_build = ""
	demolishing = false
	demolish_asked = ""
	build_turns = 0
	preview_kind = ""
	_cancel_fence_drag()
	view.clear_preview()
	hud.show_placement("", {}, "", false)

func toggle_mode() -> void:
	_cancel_strategy_drag()
	_end_bow_draw()
	view.clear_strategy_selection()
	if panel == "building_use":
		toggle_panel("")
	strategy = not strategy
	camera_anchor = player_position()
	get_viewport().gui_release_focus()
	hud.refresh(frame, own_id)
	if strategy:
		hud.notify(loc("Режим стратегии: камера движется отдельно. %s — вернуться к персонажу.", "Strategy mode: the camera moves on its own. %s — back to the character.") % OS.get_keycode_string(settings.key("mode")))

func toggle_panel(which: String) -> void:
	_cancel_strategy_drag()
	_end_bow_draw()
	audio.play_cue("page" if which in ["resident_book", "hero", "clan"] else "ui")
	if resident_zone_selecting:
		_finish_resident_zone()
	var was_inspecting_resident := panel == "resident_inventory"
	panel = "" if panel == which else which
	if panel != "building_use" and not active_building.is_empty():
		active_building = ""
		view.set_building_selected("")
	if panel != "storage":
		active_storage_id = ""
	if panel != "resident_inventory":
		active_resident_id = ""
		if was_inspecting_resident:
			get_viewport().gui_release_focus()
	clan_from_book = false
	if panel in ["inventory", "resident_book", "storage", "resident_inventory"] and _pointer_builds():
		clear_build()
	hud.show_panel(panel)
	inventory_view.show_inventory(panel == "inventory")
	chest_view.visible = panel == "storage"
	resident_book.visible = panel == "resident_book"
	resident_inventory_view.visible = panel == "resident_inventory"
	clan_view.visible = panel == "clan"
	hero_view.visible = panel == "hero"

func _resident_inventories() -> Dictionary:
	return frame.get("resident_inventories", {})

func _resident_at_pointer() -> String:
	return view.resident_under_cursor(pointer_on_screen(), _resident_inventories())

func _selected_resident_for_inspection() -> String:
	var id: String = view.selected_strategy_resident()
	return id if _resident_inventories().has(id) else ""

func _open_resident_inventory(id: String) -> void:
	var resident: Dictionary = _resident_inventories().get(id, {})
	if resident.is_empty():
		return
	active_resident_id = id
	resident_inventory_view.refresh(id, resident, frame.get("bag", []))
	if panel != "resident_inventory":
		toggle_panel("resident_inventory")

func _refresh_resident_inventory() -> void:
	var resident: Dictionary = _resident_inventories().get(active_resident_id, {})
	if resident.is_empty():
		toggle_panel("")
		return
	resident_inventory_view.refresh(active_resident_id, resident, frame.get("bag", []))

func _resident_inventory_action(action: String, args: Array) -> void:
	if panel == "resident_inventory" and action == "resident_item_move" and args.size() == 5 \
			and args[0] == active_resident_id and _resident_inventories().has(active_resident_id):
		session.send_action(action, args)

func _book_available() -> bool:
	var book: Dictionary = frame.get("resident_book", {})
	var entrance: Variant = book.get("altar")
	return bool(book.get("available", false)) and entrance is Vector2i \
		and Placement.ledger_in_reach(player_position(), entrance)

func _refresh_resident_book() -> void:
	resident_book.refresh(frame.get("resident_book", {}), frame.get("drops", {}))
	resident_book.refresh_clan(frame.get("clan", {}), frame.get("available_materials", {}))

func _close_clan() -> void:
	if clan_from_book and _book_available():
		_open_resident_book()
	else:
		toggle_panel("")

func _open_resident_book() -> void:
	if not _book_available():
		hud.notify(message("near_altar"))
		return
	if panel == "resident_book":
		return
	_refresh_resident_book()
	var resident: String = view.selected_strategy_resident()
	if not resident.is_empty():
		resident_book.select_resident(resident)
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
		_end_bow_draw()
		session.send_action(action, args)

func _ui_action(action: String, value: String) -> void:
	match action:
		"panel": toggle_panel(value)
		"resident_book": _open_resident_book()
		"open_storage": _open_storage(hud.nearby_storage_id)
		"select_build":
			var definition: Resource = Economy.BUILDINGS.get(value)
			if definition == null or definition.function_id == "fence_upgrade":
				return
			if not Placement.progression_code(frame, definition).is_empty():
				return
			clear_build()
			selected_build = value
			toggle_panel("")
			hud.notify(_placement_description(""))
		"demolish": _toggle_demolition()
		"found": session.send_action(action)
		"job":
			var parts := value.split(":", false, 1)
			if parts.size() == 2:
				session.send_action("job", [parts[0], parts[1]])
		"building_action": _building_action(value)
		"pause_menu":
			_cancel_strategy_drag()
			_end_bow_draw()
			get_viewport().gui_release_focus()
			pause_view.show()
			audio.play_cue("ui")
		"exit":
			LastServer.forget()
			session.close()
			show_menu()

func settlement_owner() -> String:
	return str(frame.get("settlement_owner", own_id))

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
