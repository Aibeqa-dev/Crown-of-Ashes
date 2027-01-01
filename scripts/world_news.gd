extends RefCounted
## Watches what the host tells and lets the player know when something new has happened.

const Tutorial = preload("res://scripts/tutorial.gd")
const Fallen = preload("res://scripts/fallen_heroes.gd")
const MapEvents = preload("res://scripts/map_events.gd")
const Newcomers = preload("res://scripts/newcomers.gd")
const Prologue = preload("res://scripts/prologue.gd")
const Drifts = preload("res://scripts/snow_drifts.gd")
const Clans = preload("res://scripts/clans.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Bosses = preload("res://scripts/raid_bosses.gd")
const Engines = preload("res://scripts/siege_engines.gd")
const Warriors = preload("res://scripts/raid_warriors.gd")
const RaidRules = preload("res://scripts/raid_rules.gd")
const RiverSites = preload("res://scripts/river_sites.gd")
const Places = preload("res://scripts/rare_places.gd")
const Village = preload("res://scripts/lost_village.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Items = preload("res://scripts/inventory_system.gd")

const TORCH_LAST_SECONDS := 2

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
# Seconds of calendar time before a raid when the lookouts speak up. Six hours of a game day.
const RAID_WARNING := 120.0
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
## What has been told about the black winter: it comes tomorrow, it is here, its wolves, it is over.
var black_told := {}
var storm_seen := -1
var house_burning := false
## The slot of the torch in the hand and the seconds of light it had left.
var torch_seen := Vector2i(-1, 0)
var observed_raid_id := ""
var observed_raid_state := ""
var observed_bosses: Array[String] = []
var observed_engines := {}
## The results of a victory: whether this player chose to play on, and whether somebody else already did.
var play_on_wanted := false
var others_play_on := false
# A victory whose results wait until the farewell to the fallen is over.
var _victory_waits := {}
var final_told := ""
# How close the camera was before the farewell.
var _zoom_before := 0.0
var _client: Node

func _init(client: Node) -> void:
	_client = client

## In the next world everything is news again.
func forget() -> void:
	observed_raid_id = ""
	observed_raid_state = ""
	observed_bosses.clear()
	observed_engines.clear()
	raid_warned = ""
	final_told = ""
	play_on_wanted = false
	others_play_on = false
	_victory_waits = {}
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
	black_told.clear()
	storm_seen = -1
	house_burning = false
	torch_seen = Vector2i(-1, 0)

## A hero who has just been created falls asleep, unless the game was started for a quick look from the command line.
func _observe_prologue(hero: Dictionary, initial: bool) -> void:
	_client.prologue_view.stage = str(hero.get("snow", ""))
	if not initial:
		return
	var known: String = Tutorial.progress(_client.own_id)
	var asleep: bool = hero.get("snow", "") == Drifts.SLEEP
	var quick: bool = (_client.options.has("local") or _client.options.has("connect") or _client.options.has("skip-prologue")) and not _client.options.has("prologue")
	if asleep or (hero.get("fresh", false) and not quick):
		if not asleep:
			_client.session.send_action("begin_prologue")
		_client.prologue_view.reduced_motion = _client.settings.values.reduce_motion
		_client.hud.hide()
		_client.view.quiet = true
		_client.view.close_up(_client.prologue_view.zoom())
		_client.prologue_view.begin(known.is_empty())
	else:
		_resume_training()
		# Keep the existing loading cover until the first occlusion pass is complete.
		var arriving: Node3D = _client.view
		await arriving.rehearsal.prepare_occlusion()
		if is_instance_valid(arriving) and _client.view == arriving and not _client.prologue_view.active:
			_client.prologue_view.cancel()

func _training_answered(wanted: bool) -> void:
	Tutorial.remember(_client.own_id, Tutorial.STEPS[0] if wanted else Tutorial.DECLINED)
	_client.audio.play_cue("ui")

func _prologue_finished() -> void:
	if not is_instance_valid(_client.view) or _client.frame.is_empty():
		return
	_client.view.back_away()
	_client.view.quiet = false
	_client.hud.show()
	_resume_training()

## Goes on with the task where the hero has left it. Whoever declined only gets the way to the shorts.
func _resume_training() -> void:
	var known: String = Tutorial.progress(_client.own_id)
	if known in Tutorial.STEPS:
		_client.tutorial.start(known)
	elif _client.frame.get("drops", {}).has(Prologue.DROP_ID):
		_client.tutorial.point_to_shorts()
	_client._update_starter_hint()

func _observe_fallen(before: Dictionary, players: Dictionary, initial: bool) -> void:
	var now: Dictionary = _client.frame.get("fallen", {})
	_client.fallen_view.give_up_key = OS.get_keycode_string(_client.settings.key("interact"))
	_client.fallen_view.refresh(now, _client.own_id, _client.player_position())
	if now.has(_client.own_id) and not before.has(_client.own_id):
		_client._end_bow_draw()
		_close_world_panels()
		if _client.strategy:
			_client.toggle_mode()
	for id: String in now:
		if id != _client.own_id and not before.has(id) and not initial:
			_client.audio.play_cue("hit")
			_client.hud.notify(_client.loc("Нужна помощь: %s. Подойдите и поднимите (%s).", "%s needs help. Come close and help them up (%s).") % [now[id].name, _client.fallen_view.give_up_key])
	for id: String in before:
		if not now.has(id) and before[id].has("wait") and not _client.frame.get("residents", {}).has(id):
			_client.audio.play_cue("bell")
			_client.hud.notify(_client.loc("Боец не дождался помощи: %s. Могила будет за деревней.", "%s died of the wounds. The grave is behind the village.") % before[id].name)
		if now.has(id) or not players.has(id) or not _client.frame.players.has(id):
			continue
		if _client._lies_dead(_client.frame.players[id]) or int(_client.frame.players[id].get("respawns", 0)) > int(players[id].get("respawns", 0)):
			continue
		_client.hud.notify(_client.loc("Вас подняли! Отойдите и подлечитесь.", "You are back on your feet! Step back and heal.") if id == _client.own_id
			else _client.loc("%s снова в бою.", "%s is back in the fight.") % before[id].name)

func _is_down() -> bool:
	return _client.frame.get("fallen", {}).has(_client.own_id)

func _fallen_friend() -> String:
	var lifted := str(_client.player_record().get("lifting", ""))
	if not lifted.is_empty():
		return lifted
	var nearest := Fallen.REACH
	var result := ""
	var carried := str(_client.player_record().get("carrying", ""))
	for id: String in _client.frame.get("fallen", {}):
		if _client.frame.fallen[id].get("carried", false) and id != carried:
			continue
		var distance: float = _client.player_position().distance_to(_client.point(_client.frame.fallen[id]))
		if id != _client.own_id and distance <= nearest:
			nearest = distance
			result = id
	return result

func _show_game_over() -> void:
	var defeat: Dictionary = _client.frame.get("game_over", {})
	if not defeat.is_empty():
		_show_results(defeat, false)
	elif _client.farewell.active:
		_victory_waits = _client.frame.victory
	else:
		_show_results(_client.frame.victory, true)

func _show_results(record: Dictionary, victory: bool) -> void:
	_victory_waits = {}
	if not _client.game_over_screen.visible:
		_close_world_panels()
		_client._end_bow_draw()
		_client.death_screen.dismiss()
		_client.pause_view.hide()
		_client.prologue_view.cancel()
		_client.farewell.cancel()
		_client.tutorial.dismiss()
		if _client.settings_view.visible:
			_client.settings_view.dismiss()
	if victory and not _client.game_over_screen.visible:
		_client.audio.play_cue("level-up")
		play_on_wanted = false
		others_play_on = false
	_client.game_over_screen.present(_client.language, record, _client.own_id, victory)

func _play_on() -> void:
	if others_play_on:
		_client.game_over_screen.dismiss()
		return
	play_on_wanted = true
	_client.session.send_action("play_on")

## The world goes on. Whoever asked for it is back at once, the others may still read the results.
func _observe_play_on() -> void:
	if not _victory_waits.is_empty() and not _client.farewell.active:
		_show_results(_victory_waits, true)
	if not _client.game_over_screen.visible or others_play_on:
		return
	if play_on_wanted:
		_client.game_over_screen.dismiss()
	else:
		others_play_on = true
		_client.game_over_screen.let_go_on(_client.language)

## The camera stays with the body until the player asks to return to the village.
func _observe_death() -> void:
	var hero: Dictionary = _client.player_record()
	if not _client._lies_dead(hero):
		_client.death_screen.leave()
	elif not _client.death_screen.is_open and not _client.game_over_screen.visible:
		_close_world_panels()
		_client._end_bow_draw()
		if _client.strategy:
			_client.toggle_mode()
		_client.death_screen.present(_client.language, not _client.frame.get("own_settlement", {}).is_empty(), hero.fallen.things)

func _close_world_panels() -> void:
	_client._cancel_strategy_drag()
	if _client._pointer_builds():
		_client.clear_build()
	if not _client.panel.is_empty():
		_client.toggle_panel("")
	_client.pause_view.hide()
	_client.settings_view.dismiss()
	_client.get_viewport().gui_release_focus()

## Calendar seconds before the raiders come out of the forest.
func _raid_countdown(raid: Dictionary) -> float:
	return maxf(0.0, float(raid.get("due_at", 0.0)) - float(_client.frame.get("calendar_time", 0.0)))

## The lookouts have seen the raiders, but they are not here yet.
func _raid_nears(raid: Dictionary) -> bool:
	return raid.get("state") == "scheduled" and not _client.frame.get("own_settlement", {}).is_empty() and _raid_countdown(raid) <= RAID_WARNING

func _observe_raid(raid: Dictionary) -> void:
	var id := str(raid.get("id", ""))
	var state := str(raid.get("state", ""))
	if state == "scheduled" and RaidRules.is_final(raid) and id != final_told and not _client.frame.get("own_settlement", {}).is_empty():
		final_told = id
		_client.hud.notify(_client.loc("Следующий набег будет большим штурмом: на %d-й день придут все вожди сразу. Выстоите, и деревня победит.",
			"The next raid is the great assault: on day %d all the leaders come at once. Stand your ground, and the village wins.") % int(raid.day))
	if id != raid_warned and _raid_nears(raid):
		raid_warned = id
		_client.audio.play_cue("war-horn")
		var omens := PackedStringArray([_client.loc("Дозорные видят дым чужих костров: Серые Плащи близко.", "Smoke of strange campfires on the horizon: Greycloaks are near.")])
		var scenario := str(raid.get("scenario", ""))
		if not scenario.is_empty():
			var name := RaidRules.Scenarios.title(scenario, _client.language)
			_client.hud.notify(name)
			omens.append(name + ". " + RaidRules.Scenarios.warning(scenario, _client.language))
		if raid.get("post", false):
			omens.append(_client.loc("Они идут на Вороний пост.", "They march on the Crow outpost."))
		if RaidRules.is_army(int(raid.get("day", 1))):
			omens.append(_client.loc("Идёт целая армия.", "A whole army is coming."))
		var fronts := int(raid.get("front_count", 1))
		if fronts > 1:
			omens.append(_client.loc("Готовься к атаке с нескольких сторон. Направления появятся на карте.",
				"Prepare for attacks from several sides. See the map as they arrive."))
		match raid.get("way", {}).get("kind", ""):
			RiverSites.BRIDGE: omens.append(_client.loc("Они пойдут через мост. Он отмечен на карте.", "They will come over a bridge. It is marked on the map."))
			RiverSites.FORD: omens.append(_client.loc("Они пойдут через брод. Он отмечен на карте.", "They will come through a ford. It is marked on the map."))
		for boss in Bosses.leaders(int(raid.get("wave", 1)), scenario):
			omens.append(str(Clans.text(Bosses.BOSSES[boss], "omen", _client.language)))
		for engine in _kinds_of(Engines.train(int(raid.get("wave", 1)), scenario)):
			omens.append(Engines.text(engine, "omen", _client.language))
		for kind in Warriors.newcomers(int(raid.get("wave", 1))):
			omens.append(Warriors.text(kind, "omen", _client.language))
		_client.hud.notify("\n".join(omens))
	var bosses: Array[String] = []
	for boss: Dictionary in raid.get("bosses", []):
		bosses.append(str(boss.variant))
	if id == observed_raid_id:
		for boss in observed_bosses:
			if boss not in bosses and (state == "active" or raid.get("repelled", false)):
				_client.hud.notify(_client.loc("%s: вождь повержен! Серые Плащи дрогнули.", "%s has fallen! The Greycloaks waver.") % Bosses.title(boss, _client.language))
	observed_bosses = bosses
	var engines := {}
	for engine: Dictionary in raid.get("engines", []):
		engines[str(engine.id)] = str(engine.variant)
	if id == observed_raid_id:
		for engine: String in observed_engines:
			if not engines.has(engine) and (state == "active" or raid.get("repelled", false)):
				_client.hud.notify(Engines.text(observed_engines[engine], "broken", _client.language))
	observed_engines = engines
	if id.is_empty() or (id == observed_raid_id and state == observed_raid_state):
		return
	if state == "active":
		var calls := PackedStringArray([_client.loc("Серые Плащи нападают на Вороний пост!", "Greycloaks are attacking the Crow outpost!") if raid.get("post", false)
			else _client.loc("Серые Плащи нападают на поселение!", "Greycloaks are attacking the settlement!")])
		for boss in bosses:
			calls.append("%s. %s." % [Bosses.title(boss, _client.language), Clans.text(Bosses.BOSSES[boss], "tip", _client.language)])
		for engine in _kinds_of(engines.values()):
			calls.append("%s. %s." % [Engines.text(engine, "", _client.language), Engines.text(engine, "tip", _client.language)])
		for kind in Warriors.newcomers(int(raid.get("wave", 1))):
			calls.append("%s. %s." % [Warriors.text(kind, "", _client.language), Warriors.text(kind, "tip", _client.language)])
		_client.hud.notify("\n".join(calls))
		if not bosses.is_empty():
			_client.audio.play_cue("war-horn")
	elif state == "completed" and id == observed_raid_id:
		_client.hud.notify(_repelled_news(raid) if raid.get("repelled", true)
			else _client.loc("Серые Плащи разорили поселение и ушли.", "The Greycloaks ravaged the settlement and left."))
		if _client.frame.get("game_over", {}).is_empty():
			_client.farewell.remember(raid.get("lost", []), _client.language)
	observed_raid_id = id
	observed_raid_state = state

func _repelled_news(raid: Dictionary) -> String:
	if RaidRules.is_final(raid):
		return _client.loc("Большой штурм отбит! Деревня выстояла.", "The great assault is beaten! The village stands.")
	var news: String = _client.loc("Набег отражён. Следующий будет сильнее.", "Raid repelled. The next one will be stronger.")
	var left := RaidRules.FINAL_DAY - int(raid.get("day", 1))
	if left > RaidRules.INTERVAL_DAYS and not raid.get("won", false):
		news += " " + _client.loc("До большого штурма дней: %d.", "Days until the great assault: %d.") % left
	return news

## The farewell waits until the hero stands safely and no window covers the world.
func _may_mourn() -> bool:
	return is_instance_valid(_client.view) and not _client.frame.is_empty() and _client.frame.get("game_over", {}).is_empty() \
		and not _client._modal_open() and not _is_down() and _client.frame.raid.get("state") != "active"

func _farewell_began() -> void:
	_close_world_panels()
	_client._end_bow_draw()
	_zoom_before = _client.view.camera_pose().x
	_client.audio.mourn(true)
	_client.hud.hide()

func _look_at_grave() -> void:
	var gaze: Vector3 = _client.farewell.gaze()
	if not gaze.is_finite():
		return
	var place := Vector2(gaze.x, gaze.y)
	if not _client.view.quiet:
		# The screen is black at this moment.
		_client.view.quiet = true
		_client.view.light_candles(_client.farewell.lost)
		_client.view.set_focus(place)
		_client.view.snap_focus(place)
	_client.view.set_focus(place)
	_client.view.close_up(gaze.z)

func _farewell_ended() -> void:
	_client.audio.mourn(false)
	if not is_instance_valid(_client.view):
		return
	_client.hud.show()
	if _client.view.quiet:
		_client.view.quiet = false
		_client.view.light_candles([])
		_client.view.close_up(_zoom_before)
		_client.camera_anchor = _client.player_position()
		_client.view.follow_player()
		_client.view.snap_focus(_client.camera_anchor)

static func _kinds_of(engines: Array) -> Array[String]:
	var kinds: Array[String] = []
	for kind: String in engines:
		if kind not in kinds:
			kinds.append(kind)
	return kinds

## Tells when the ice bears people, when it melts, and that it cracks under the hero.
func _captive_camps() -> Array:
	var camps: Dictionary = _client.frame.get("camps", {})
	return camps.keys().filter(func(id: String) -> bool: return int(camps[id].captives) > 0)

## A new captive appears every four days, so the hero hears of a camp that was not there before.
func _observe_captives(initial: bool) -> void:
	for id: String in _captive_camps():
		if id in known_captive_camps:
			continue
		known_captive_camps.append(id)
		if not initial and int(_client.frame.camps[id].remaining) > 0:
			var craft: Dictionary = Newcomers.CRAFTS.get(_client.frame.camps[id].get("craft", ""), {})
			var key := OS.get_keycode_string(_client.settings.key("map"))
			if craft.is_empty():
				_client.hud.notify(_client.loc("Серые Плащи держат пленного неподалёку. Лагерь отмечен на карте (%s).",
					"Greycloaks hold a captive nearby. The camp is marked on the map (%s).") % key)
			else:
				_client.hud.notify(_client.loc("Серые Плащи держат пленного с ремеслом: %s. %s Лагерь отмечен на карте (%s).",
					"Greycloaks hold a captive who knows a craft: %s. %s The camp is marked on the map (%s).")
					% [_client.loc(craft.ru, craft.en).to_lower(), _client.loc(craft.about_ru, craft.about_en), key])

## Everybody hears when refugees come to the gate and when they give up.
func _observe_refugees() -> void:
	var refugees: Dictionary = _client.frame.get("refugees", {})
	if refugees.is_empty():
		known_refugees = {}
		return
	if known_refugees.is_empty() and not refugees.leaving:
		var news: String = _client.loc("К деревне пришли беженцы: %d. Подойдите и примите их, они ждут до вечера. Метка на карте (%s).",
			"Refugees have come to the village: %d. Go and take them in, they wait until the evening. See the map (%s).") \
			% [int(refugees.count), OS.get_keycode_string(_client.settings.key("map"))]
		if refugees.get("couple", false):
			news = _client.loc("К деревне пришли супруги Асылбек и Гульжан. Он уже жалуется, она уже ругается. Им нужна одна изба на двоих, ждут до вечера. Метка на карте (%s).",
				"Asylbek and his wife Gulzhan have come to the village. He is complaining, she is scolding. They need one cottage for two and wait until the evening. See the map (%s).") \
				% OS.get_keycode_string(_client.settings.key("map"))
			if int(refugees.count) > 2:
				news += " " + _client.loc("С ними ещё беженцы: %d.", "Other refugees with them: %d.") % (int(refugees.count) - 2)
			if int(refugees.room) < int(refugees.count) - 1:
				news += " " + _client.loc("Свободных изб: %d.", "Free cottages: %d.") % int(refugees.room)
		elif int(refugees.room) < int(refugees.count):
			news += " " + _client.loc("Свободных изб: %d.", "Free cottages: %d.") % int(refugees.room)
		_client.hud.notify(news)
	elif refugees.leaving and not known_refugees.get("leaving", true):
		_client.hud.notify(_client.loc("Беженцам не нашлось места, они уходят.", "There was no place for the refugees, and they are leaving."))
	known_refugees = refugees

## Everybody hears what one of the heroes has found in a rare place.
func _observe_places(initial: bool) -> void:
	var places: Dictionary = _client.frame.get("places", {})
	var boons: Dictionary = _client.frame.get("boons", {})
	if not initial:
		for id: String in places:
			var kind: String = places[id].kind
			if not kind.is_empty() and str(known_places.get(id, {}).get("kind", "")).is_empty() and not places[id].taken:
				_client.hud.notify("%s. %s" % [Places.text(kind, "title", _client.language), _client.loc(PLACE_HINTS[kind][0], PLACE_HINTS[kind][1])])
			elif kind == "den" and known_places.get(id, {}).get("taken", false) and not places[id].taken:
				_client.hud.notify(_client.loc("В Медвежьем распадке снова лежит мех, и его стережёт медведь.", "There are furs in Bear hollow again, and a bear guards them."))
		for boon: String in boons:
			if not known_boons.has(boon):
				_client.hud.notify(_client.loc(BOON_NEWS[boon][0], BOON_NEWS[boon][1]))
				_client.audio.play_cue("level-up")
	known_places = places
	known_boons = boons

## The abandoned village: found, taken from the barbarians, or lost again.
func _observe_village(initial: bool) -> void:
	var village: Dictionary = _client.frame.get("village", {})
	if not initial and not village.is_empty() and not known_village.is_empty():
		if village.held and not known_village.held:
			var news: String = _client.loc("Воронья слобода теперь ваш пост. Там есть дома, амбар и вышка. Почините их и отправьте туда жителей через книгу.",
				"The village is yours! It is a Crow outpost with houses, a warehouse and a tower. Repair them and send residents there with the ledger.")
			if int(village.settlers) > 0 and int(known_village.settlers) == 0:
				news += " " + _client.loc("Прежние жители вернулись: %d.", "Its people are back: %d.") % int(village.settlers)
			_client.hud.notify(news)
			_client.audio.play_cue("level-up")
		elif known_village.held and not village.held:
			_client.hud.notify(_client.loc("Серые Плащи снова заняли Вороний пост.", "Greycloaks hold the Crow outpost again."))
		elif village.seen and not known_village.seen:
			_client.hud.notify("%s. %s" % [Village.text(Village.TITLE, _client.language), _client.loc("Её держат Серые Плащи. Победите всех, и деревня станет вашим Вороньим постом.",
				"Greycloaks hold it. Defeat them all, and the village becomes your Crow outpost.")])
	known_village = village

## An event comes unexpectedly and does not wait long, so the hero hears of it at once and of its end as well.
func _observe_events(initial: bool) -> void:
	var events: Dictionary = _client.frame.get("events", {})
	for id: String in known_events.keys():
		if not events.has(id):
			known_events.erase(id)
	for id: String in events:
		var event: Dictionary = events[id]
		var result: String = event.result
		if known_events.get(id) == result:
			continue
		var heard: bool = known_events.has(id)
		known_events[id] = result
		if initial and not result.is_empty() or not EVENT_NEWS.has(event.kind):
			continue
		var news: Array = EVENT_NEWS[event.kind].get("start" if result.is_empty() else result, [])
		if news.is_empty() or (not heard and not result.is_empty()):
			continue
		var text: String = _client.loc(news[0], news[1])
		if result.is_empty():
			text = text % [MapEvents.side(event.side_from, Vector2(event.x, event.y), _client.language), OS.get_keycode_string(_client.settings.key("map"))]
		_client.hud.notify(text)

func _observe_ice(hero: Dictionary) -> void:
	var elapsed := float(_client.frame.get("calendar_time", 0.0))
	var ice: RefCounted = _client.view.motion.ice
	var state: String = "" if Calendar.ice(elapsed) <= 0.0 else observed_ice
	if ice.firm:
		state = "melts" if Calendar.season_left(elapsed) < 60.0 else "bears"
	if state != observed_ice:
		observed_ice = state
		if state == "bears":
			_client.hud.notify(_client.loc("Река замёрзла, по льду можно перейти. Четверых рядом он не выдержит.", "The river has frozen and you can cross it. The ice will not bear four people side by side."))
		elif state == "melts":
			_client.hud.notify(_client.loc("Лёд тает! Уходите на берег.", "The ice is melting! Get to the bank."))
	if hero.is_empty():
		return
	var cell := Vector2i(roundi(float(hero.x)), roundi(float(hero.y)))
	var now := float(_client.frame.get("game_time", 0.0))
	var damage := float(ice.cells.get(cell, 0.0))
	if damage >= 1.0 and ice.is_open_water(cell):
		if ice_warned_at != INF:
			ice_warned_at = INF
			_client.hud.notify(_client.loc("Лёд проломился! Плывите к краю и выбирайтесь к огню.", "The ice broke! Swim to the edge and get to a fire."))
	elif ice_warned_at == INF:
		ice_warned_at = now
	elif damage >= 0.25 and now - ice_warned_at > 12.0:
		ice_warned_at = now
		_client.hud.notify(_client.loc("Лёд трещит! Разойдитесь.", "The ice is cracking! Spread out."))

## Tells about the turn of the seasons, the first blizzard of the day and the moment when stores run out.
func _observe_season() -> void:
	var elapsed := float(_client.frame.get("calendar_time", 0.0))
	var season := Calendar.season(elapsed)
	var winter: Dictionary = _client.frame.get("winter", {})
	var previous := observed_winter
	observed_winter = winter
	var mild: bool = winter.get("mild", false)
	var feeds := int(winter.get("firewood_need", 0)) > 0
	var stores := ""
	if feeds:
		stores = _client.loc("\nДрова %d из %d, еда %d из %d.", "\nFirewood %d of %d, food %d of %d.") % [
			int(winter.firewood), int(winter.firewood_need), int(winter.food), int(winter.food_need)]
	if _observe_black_winter(elapsed, stores):
		observed_season = season
		return
	if season != observed_season:
		var opening: bool = observed_season.is_empty()
		observed_season = season
		match season:
			"spring":
				if not opening:
					_client.hud.notify(_client.loc("Весна! Зима позади, земля оттаяла: пора сеять.", "Spring! Winter is over and the ground has thawed: time to sow."))
			"summer":
				if not opening:
					_client.hud.notify(_client.loc("Лето. Ночи тёплые и без снега.", "Summer. The nights are warm and free of snow."))
			"autumn":
				_client.hud.notify(_client.loc("Осень. Скоро зима: сложите в мирской амбар дрова и готовую еду.", "Autumn. Winter is near: put firewood and cooked food into the village storehouse.") + stores)
			"winter":
				if mild:
					_client.hud.notify(_client.loc("Зима в этом году мягкая. Следующая потребует дров и еды.", "This winter is mild. The next one will ask for firewood and food."))
				else:
					_client.hud.notify(_client.loc("Зима! Мороз не отпускает и днём, грядки замёрзли. Держитесь ближе к огню и носите одежду.", "Winter! The frost holds even by day and the gardens are frozen. Stay near a fire and wear clothes.") + stores)
		return
	var day := floori(elapsed / Calendar.DAY_SECONDS)
	if season == "autumn" and feeds and not mild and winter_warned != Calendar.year(elapsed) and Calendar.until_winter(elapsed) <= Calendar.DAY_SECONDS:
		winter_warned = Calendar.year(elapsed)
		_client.hud.notify(_client.loc("Завтра зима!", "Winter comes tomorrow!") + stores)
	elif season == "winter" and not Calendar.is_black_winter(elapsed) and blizzard_seen != day and _client.view.weather.kind == "blizzard":
		blizzard_seen = day
		_client.hud.notify(_client.loc("Метель! Идти труднее, холод сильнее, а дров уходит вдвое больше.", "A blizzard! Walking is harder, the cold bites and fires burn twice the wood."))
	elif storm_seen != day and _client.view.weather.kind == "storm":
		storm_seen = day
		_client.hud.notify(_client.loc("Гроза! Против ветра идти труднее. Держитесь дальше от деревьев: их валит ветер и поджигает молния.", "A thunderstorm! Walking into the wind is harder. Keep away from trees: the wind fells them and lightning sets them on fire."))
	elif winter.get("cold", false) and not previous.get("cold", false):
		_client.hud.notify(_client.loc("Дрова кончились! Жители мёрзнут, слабеют и болеют.", "The firewood has run out! Residents are freezing, weakening and falling ill."))
	elif winter.get("hungry", false) and not previous.get("hungry", false):
		_client.hud.notify(_client.loc("Еда кончилась! Жители голодают, слабеют и болеют.", "The food has run out! Residents are starving, weakening and falling ill."))

## The long blizzard is announced a day ahead, so that there is time to cut firewood and cook. True when something was told.
func _observe_black_winter(elapsed: float, stores: String) -> bool:
	var stage := ""
	var text := ""
	if Calendar.is_black(elapsed):
		if not black_told.has("here"):
			stage = "here"
			text = _client.loc("Чёрная зима! Буран на два дня. Не видно дальше нескольких шагов, еды и дров уходит вдвое больше. Держитесь у огня и не теряйте друг друга.",
				"The black winter! A blizzard for two days. You see only a few steps ahead, food and firewood go twice as fast. Stay by the fire and keep together.") + stores
		elif not black_told.has("wolves") and _storm_wolf_near():
			stage = "wolves"
			text = _client.loc("Волки вышли из бурана! Они заходят и в деревню. К горящему костру они не подойдут.",
				"Wolves come out of the blizzard! They enter the village too. They will not come near a burning fire.")
	elif Calendar.is_black_winter(elapsed):
		if black_told.has("here") and not black_told.has("over"):
			stage = "over"
			text = _client.loc("Буран стихает. Вы пережили чёрную зиму!", "The blizzard dies down. You have lived through the black winter!")
	elif Calendar.is_black_winter(elapsed + Calendar.DAY_SECONDS) and not black_told.has("tomorrow"):
		stage = "tomorrow"
		text = _client.loc("Птицы улетели, небо почернело. Завтра придёт чёрная зима: буран на два дня. Запасите дрова и готовую еду, поставьте костры.",
			"The birds are gone and the sky has turned black. The black winter comes tomorrow: a blizzard for two days. Store firewood and cooked food, build campfires.") + stores
	if stage.is_empty():
		return false
	black_told[stage] = true
	_client.hud.notify(text)
	return true

func _storm_wolf_near() -> bool:
	return _client.frame.get("animals", {}).values().any(func(animal: Dictionary) -> bool: return animal.has("storm") and float(animal.hp) > 0.0)

## The work stops by itself when the materials run out, so the player has to hear why.
func _observe_repair(worked_on: String) -> void:
	if worked_on.is_empty() or not str(_client.frame.get("manual_work", "")).is_empty() or not _client._building_within_reach(worked_on):
		return
	var building: Dictionary = _client.frame.buildings[worked_on]
	if _client._building_needs_repair(building) and not _client._can_pay_repair(building):
		_client.hud.notify(_client.message("repair_cost"))

func _observe_torch() -> void:
	var before := torch_seen
	var slot := int(_client.frame.get("equipped", 0))
	var entry: Dictionary = _client.frame.bag[slot]
	var left := Pack.remaining_durability(entry) if entry.get("item", "") == Items.TORCH else 0
	torch_seen = Vector2i(slot, left)
	if before.x != slot or before.y == 0:
		return
	if before.y > Items.TORCH_LOW and left > 0 and left <= Items.TORCH_LOW:
		_client.hud.notify(_client.loc("Факел догорает.", "The torch is burning low."))
	# A snapshot may miss the very last seconds. A torch with more light than before is the next one of the stack.
	elif before.y <= TORCH_LAST_SECONDS and left == 0:
		_client.hud.notify(_client.loc("Факел догорел.", "The torch has burned out."))
	elif before.y <= TORCH_LAST_SECONDS and left > before.y:
		_client.hud.notify(_client.loc("Факел догорел, вы зажгли следующий.", "The torch has burned out, you light the next one."))

func _observe_house_fire() -> void:
	var owner: String = _client.settlement_owner()
	var burning: bool = _client.frame.get("buildings", {}).values().any(func(building: Dictionary) -> bool:
		return building.has("burning") and building.get("owner") == owner)
	if burning and not house_burning:
		_client.hud.notify(_client.loc("Пожар! В поселении горит здание. После огня его нужно починить.", "Fire! A building in the settlement is burning. It will need repairs."))
	house_burning = burning
