extends RefCounted
## What can be done with the building in front of the hero, and the words and buttons for it.

const Fortifications = preload("res://scripts/fortifications.gd")
const GateDefenses = preload("res://scripts/gate_defenses.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Placement = preload("res://scripts/building_placement.gd")
const RepairCost = preload("res://scripts/repair_cost.gd")
const Drawbridge = preload("res://scripts/drawbridge.gd")
const Places = preload("res://scripts/rare_places.gd")

var _client: Node

func _init(client: Node) -> void:
	_client = client

func _trap_detail(building: Dictionary) -> String:
	match str(building.type):
		"log_trap":
			if building.has("sprung"):
				var wait := ceili(float(building.get("reload_at", 0.0)) - float(_client.frame.get("game_time", 0.0)))
				if wait > 0:
					return _client.loc("Перезарядка · ещё %d с", "Reloading · %d s left") % wait
				var pocket: Dictionary = _client.frame.get("available_materials", {})
				if int(pocket.get("wood", 0)) < 2 and float(building.hp) <= 1.0:
					return _client.loc("Не хватает двух единиц древесины", "Two wood are needed to reload")
				return _client.loc("После срабатывания · зарядите брёвна повторно", "Triggered · reload the logs")
			return _client.loc("Готово · брёвна поражают группу и отбрасывают врагов", "Ready · logs damage and knock back a group")
		"stake_trench":
			return _client.loc("Колья замедляют и ранят врагов. Прочность %d / %d", "Stakes slow and wound enemies. Durability %d / %d") % [
				roundi(float(building.hp)), roundi(float(Economy.BUILDINGS.stake_trench.hit_points))]
		"spike_pit":
			if building.has("sprung"):
				return _client.loc("Яма открыта, враги её обходят. Накройте её снова.", "The pit is open and enemies walk around it. Cover it again.")
			return _client.loc("Яма накрыта ветками. Первый враг, который наступит, упадёт на колья. Свои знают о ней и не падают.",
				"The pit is covered with branches. The first enemy to step on it falls onto the stakes. Friends know about it.")
		"jaw_trap":
			if building.has("sprung"):
				return _client.loc("Капкан захлопнулся. Взведите его снова.", "The trap has snapped shut. Set it again.")
			return _client.loc("Капкан взведён. Он держит врага на месте, пока тот не вырвется. Своих не трогает.",
				"The trap is set. It holds an enemy in place until they break free. It does not harm friends.")
	if building.has("alight"):
		return _client.loc("Смола горит. Огонь ранит и своих.", "The tar is burning. The fire hurts friends too.")
	return _client.loc("Враги вязнут в смоле. Выстрелите в неё из лука, и она загорится. Соседние лужи загорятся следом. Огонь ранит и своих.",
		"Enemies get stuck in tar. Shoot it with a bow to set it on fire. Patches next to it catch fire too. The fire hurts friends as well.")

func _refresh_building_use() -> void:
	var building: Dictionary = _client.frame.get("buildings", {}).get(_client.active_building, {})
	var near: bool = _client._building_within_reach(_client.active_building)
	var fence := Placement.is_fence(str(building.get("type", "")))
	var finished_fence := fence and float(building.get("progress", 0.0)) >= 100.0
	if building.get("owner") != _client.settlement_owner() or (not _client.strategy and not near and not finished_fence):
		_client.toggle_panel("")
		return
	var kind: String = building.type
	var definition: Resource = Economy.BUILDINGS[kind]
	var function_id: String = definition.function_id
	var actions := []
	var detail := ""
	var progress := float(building.get("progress", 100.0))
	var working: bool = str(_client.frame.get("manual_work", "")) == _client.active_building
	var upgrade_to := str(building.get("upgrade_to", ""))
	var sections_left: int = _client._fence_sections_left(building)
	var needs_repair: bool = _client._building_needs_repair(building)
	if not upgrade_to.is_empty() and not needs_repair:
		var project: Dictionary = building.get("fort_project", {})
		var upgrade_title: String = _client.loc("Установка баллисты", "Mounting a ballista") if project.get("mount", false) else (
			_client.loc("Улучшение до уровня %d", "Upgrading to level %d") % int(project.get("tier", 2)))
		detail = _client.loc("%s · %s\nГотовность %d%%", "%s · %s\nProgress %d%%") % [
			upgrade_title, _client.hud.building_name(upgrade_to), roundi(float(building.get("upgrade_progress", 0.0)))]
		var label: String = _client.loc("Остановить улучшение", "Stop upgrade") if working else _client.loc("Продолжить улучшение", "Continue upgrade")
		actions.append([label, "work_stop" if working else "work"])
	elif sections_left > 0 and not needs_repair:
		detail = _client.loc("Осталось секций: %d. Стройте с этой клетки.", "Sections left: %d. Build from here.") % sections_left
		actions.append([_client.loc("Остановить строительство", "Stop building") if working else _client.loc("Строить линию", "Build fence line"),
			"work_stop" if working else "work"])
	elif progress < 100.0:
		detail = _client.loc("Готовность %d%%. Стройте у входа.", "Progress %d%%. Work at the entrance.") % roundi(progress)
		var work_label: String = _client.loc("Строить", "Build")
		if _client._is_center_rebuild_site(_client.active_building, building):
			detail = _client.loc("Восстановление вечевого двора · %d%%. Достройте его у входа.", "Rebuilding the council yard · %d%%. Work at the entrance to finish it.") % roundi(progress)
			work_label = _client.loc("Достроить вечевой двор", "Finish the council yard")
		actions.append([_client.loc("Остановить строительство", "Stop building") if working else work_label, "work_stop" if working else "work"])
	else:
		var max_hp := float(building.get("max_hp", definition.hit_points))
		var hp := float(building.get("hp", max_hp))
		detail = _client.loc("Состояние %d / %d", "Condition %d / %d") % [roundi(hp), roundi(max_hp)]
		if needs_repair:
			var repair: String = _client._rearm_label(kind) if building.has("sprung") else _client.loc("Ремонтировать", "Repair")
			actions.append([_client.loc("Остановить ремонт", "Stop repair") if working else repair, "work_stop" if working else "work",
				not working and not _client._can_pay_repair(building)])
			var price := RepairCost.full_price(building, float(_client.frame.get("repair_share", 1.0)))
			if not price.is_empty():
				detail += "\n" + _client.loc("Ремонт · есть / нужно\n%s", "Repair · have / need\n%s") % _client.hud.cost_text(price, _client.frame.get("available_materials", {}))
		match function_id:
			"management":
				if _client._book_available() and Placement.entrance_of(building) == _client.frame.resident_book.altar:
					actions.append([_client.loc("Открыть книгу поселения", "Open the settlement ledger"), "resident_book"])
			"builder": actions.append([_client.loc("Поселение", "Settlement"), "settlement"])
			"storage":
				actions.append([_client.loc("Открыть амбар", "Open storehouse"), "open_storage"])
			"rest", "housing", "home":
				var own_house: bool = _client._opens_house(building)
				actions.append([_client.loc("Отдохнуть и закрепить кровать", "Rest and claim bed") if own_house else _client.loc("Отдохнуть", "Rest"), "rest"])
				if own_house:
					actions.push_front([_client.loc("Открыть свои вещи", "Open your belongings"), "open_storage"])
				elif function_id == "home":
					detail += "\n" + _client.message("not_your_house")
			"water": actions.append([_client.loc("Набрать воду", "Draw water"), "draw_water"])
			"hygiene": actions.append([_client.loc("Помыться", "Wash"), "wash"])
			"hearth", "light":
				actions.append([_client.loc("Согреться", "Warm up"), "warm"])
			"guard": actions.append([_client.loc("Занять пост", "Take watch"), "watch"])
			"tavern": actions.append([_client.loc("Угостить жителей блюдом", "Serve a meal to residents"), "feast"])
			"morale": actions.append([_client.loc("Поднять мораль жителей", "Raise resident morale"), "pray"])
			"sanitation": actions.append([_client.loc("Провести санитарные работы за дрова", "Improve sanitation with firewood"), "sanitize"])
			"livestock":
				detail += "\n" + _client.loc("Куры %d", "Hens %d") % int(building.get("population", 0))
				var fed_until := float(building.get("fed_until", 0.0))
				if fed_until > float(_client.frame.get("game_time", 0.0)):
					detail += " · " + _client.loc("Накормлены", "Fed")
				elif fed_until > 0.0:
					detail += " · " + _client.loc("Яйца готовы", "Eggs ready")
				actions.append([_client.loc("Накормить семенами", "Feed with seeds"), "feed"])
				actions.append([_client.loc("Собрать яйца", "Collect eggs"), "collect"])
			"trap":
				detail = _trap_detail(building)
			"ballista":
				detail += "\n" + _client.loc("Сама стреляет по Серым Плащам во время набега. Достаёт на 14 клеток, перезаряжается 5 секунд.",
					"Shoots at Greycloaks by itself during a raid. It reaches 14 tiles and reloads in 5 seconds.")
			"marker":
				actions.append([_client.loc("Убрать отметку", "Hide marker") if building.get("marked", true) else _client.loc("Показать отметку", "Show marker"), "mark"])
		if Pack.is_workstation(kind):
			actions.append([_client.loc("Открыть грядку", "Open plot") if kind == "garden" else _client.loc("Открыть рецепты", "Open recipes"), "recipes"])
	if progress >= 100.0 and kind in Places.BLESSED and _client.frame.get("boons", {}).has("walls"):
		detail += "\n" + _client.loc("Благословение святилища: выдерживает в полтора раза больше ударов", "Blessing of the shrine: takes half again as many blows")
	var title := ""
	if kind == "player_house" and not str(building.get("keeper_name", "")).is_empty():
		title = _client.loc("Дом хранителя · %s", "Keeper’s house · %s") % building.keeper_name
	var forts = Fortifications
	if forts.supports(building) and progress >= 100.0:
		var tier: int = forts.level(building)
		if tier < forts.MAX_LEVEL and upgrade_to.is_empty():
			var next_hp: int = roundi(forts.new_strength(building, tier + 1))
			detail += "\n" + _client.loc("Уровень %d → %d · прочность %d → %d", "Level %d → %d · durability %d → %d") % [
				tier, tier + 1, roundi(forts.new_strength(building, tier)), next_hp]
			detail += "\n" + _client.hud.cost_text(forts.upgrade_price(building), _client.frame.get("available_materials", {}))
			actions.append([_client.loc("Укрепить", "Fortify"), "fortify"])
		var archers := 0
		var stairs := []
		if forts.deck_height(building) > 0.0:
			var hero: Dictionary = _client.player_record()
			var aboard: bool = hero.get("fort_stand") == _client.active_building
			var climb_action := "descend_fort" if aboard else "ascend_fort"
			if not forts.is_wall_deck(building):
				actions.append([_client.loc("Спуститься", "Descend") if aboard else _client.loc("Подняться", "Climb"), climb_action])
			elif building.has("fort_ladder"):
				var at_foot: bool = _client.player_position().distance_to(_client.point(building) + Vector2(forts.WallLadder.direction(building))) <= forts.WallLadder.FOOT_REACH
				var label: String = _client.loc("Спуститься по лестнице", "Walk down the stairs") if aboard else _client.loc("Подняться по лестнице", "Walk up the stairs")
				stairs.append([label, climb_action, _client.strategy or (not aboard and (not at_foot or hero.has("fort_stand")))])
				if near and at_foot and not hero.has("fort_stand") and not _client.strategy:
					stairs.append([_client.loc("Снять лестницу", "Remove stairs"), "remove_fort_ladder"])
				elif not aboard and not _client.strategy:
					detail += "\n" + _client.loc("Подойдите к основанию лестницы.", "Stand at the foot of the stairs.")
			else:
				detail += "\n" + _client.loc("Лестница с разворотом · %s", "Switchback stairs · %s") % _client.hud.cost_text(forts.LADDER_COST, _client.frame.get("available_materials", {}))
				detail += "\n" + _client.loc("Подойдите к стене с той стороны, где нужна лестница.", "Approach the wall from the side where you want the stairs.")
				stairs.append([_client.loc("Поставить лестницу", "Build stairs"), "install_fort_ladder", _client.strategy or not near or hero.has("fort_stand")])
			if forts.takes_guards(building):
				# Residents include archers still travelling outside the player's view.
				var orders := Fortifications.guards_at(_client.frame.get("residents", _client.frame.get("npcs", {})), building.owner, _client.active_building)
				archers = orders.size()
				var capacity: int = forts.WALL_GUARD_OFFSETS.size()
				if forts.wall_armed(building):
					detail += "\n" + _client.message("fort_guard_armed")
				else:
					detail += "\n" + _client.loc("Назначено лучников · %d/%d", "Archers assigned · %d/%d") % [archers, capacity]
					var pending := 0
					for guard: Dictionary in orders:
						if not guard.has("fort_stand"):
							pending += 1
					if pending > 0:
						detail += " · " + _client.loc("В пути %d", "On the way %d") % pending
					actions.append([_client.loc("Добавить лучника", "Post archer"), "post_wall_guard", archers >= capacity])
				if archers > 0:
					actions.append([_client.loc("Отозвать лучника", "Recall archer"), "recall_wall_guard"])
			elif not forts.is_wall_deck(building):
				actions.append([_client.loc("Назначить или отозвать лучника", "Post or recall archer"), "post_wall_guard"])
		if forts.can_mount(building) and upgrade_to.is_empty():
			detail += "\n" + _client.loc("Крепление для баллисты · %s", "Ballista mount · %s") % _client.hud.cost_text(forts.MOUNT_COST, _client.frame.get("available_materials", {}))
			actions.append([_client.loc("Установить баллисту", "Mount ballista"), "mount_ballista", archers > 0])
		# The gate button goes in front of these below, so the two stay side by side.
		actions = stairs + actions
	if fence:
		var ladder: Dictionary = _client.frame.get("raid", {}).get("ladders", {}).get(_client.active_building, {})
		if not ladder.is_empty():
			detail += "\n" + _client.loc("Осадная лестница · прочность %d", "Siege ladder · durability %d") % int(ladder.hp)
			actions.push_front([_client.loc("Ударить по лестнице", "Strike ladder"), "break_ladder"])
		var level: int = Fortifications.level(building)
		detail = _client.loc("Уровень %d", "Level %d") % level + "\n" + detail
		if Placement.is_gate(building):
			title = _client.loc("Деревянные ворота", "Wooden gate") if kind == "wood_fence" else _client.loc("Каменные ворота", "Stone gate")
			var span := Placement.gate_span(building)
			if span > 1:
				detail += "\n" + _client.loc("Ширина 3 секции", "Width 3 sections")
			elif progress >= 100.0 and upgrade_to.is_empty():
				if _client.view.fence_gate_axis(_client.active_building).is_empty():
					detail += "\n" + _client.message("gate_straight_required")
				else:
					actions.push_front([_client.loc("Расширить до трёх секций", "Widen to three sections"), "convert_gate"])
			if building.get("oil_cauldron", false):
				var wait := ceili(maxf(0.0, float(building.get("oil_ready_at", 0.0)) - float(_client.frame.get("game_time", 0.0))))
				detail += "\n" + (_client.loc("Котёл готов", "Cauldron ready") if wait == 0 else _client.loc("Котёл · перезарядка %d с", "Cauldron · reload %d s") % wait)
				actions.append([_client.loc("Вылить масло", "Pour oil"), "pour_oil", wait > 0])
				actions.append([_client.loc("Перейти на ручное управление", "Set manual control") if building.get("oil_guard", false)
					else _client.loc("Разрешить стражнику выливать масло", "Let a guard pour oil"), "oil_guard"])
			elif GateDefenses.can_install(building):
				detail += "\n" + _client.hud.cost_text(GateDefenses.INSTALL, _client.frame.get("available_materials", {}))
				actions.append([_client.loc("Установить котёл", "Install cauldron"), "install_oil"])
			var open := Placement.gate_open(building)
			if _client.view.bridges.has(_client.active_building):
				detail += "\n" + (_client.loc("Мост опущен", "The bridge is down") if open else _client.loc("Мост поднят", "The bridge is up"))
			elif Drawbridge.is_out_of_reach(_client.world, building):
				detail += "\n" + _too_wide_for_bridge()
			detail = (_client.loc("Открыто", "Open") if open else _client.loc("Закрыто", "Closed")) + "\n" + detail
			var caption: String = _client.loc("Закрыть", "Close") if open else _client.loc("Открыть", "Open")
			actions.push_front([caption, "gate_toggle"])
		elif progress >= 100.0 and upgrade_to.is_empty():
			if _client.view.fence_gate_axis(_client.active_building).is_empty():
				detail += "\n" + _client.message("gate_straight_required")
			else:
				var cost: Dictionary = Placement.GATE_COSTS[kind]
				var materials: Dictionary = _client.frame.get("available_materials", _client.frame.get("inventory", {}))
				detail += "\n" + _client.loc("Ворота · есть / нужно\n%s", "Gate · have / need\n%s") % _client.hud.cost_text(cost, materials)
				var missing := false
				for item: String in cost:
					missing = missing or int(materials.get(item, 0)) < int(cost[item])
				actions.push_front([_client.loc("Превратить три секции в ворота", "Convert three sections to a gate"), "convert_gate", missing])
				var planned := building.duplicate()
				planned.merge({"gate_axis": _client.view.fence_gate_axis(_client.active_building), "gate_span": Placement.WIDE_GATE_SPAN}, true)
				if not _client.view.bridges_of(planned).is_empty():
					detail += "\n" + _client.loc("Рядом вода: у ворот будет подъёмный мост.", "There is water beside it: the gate will have a drawbridge.")
				elif Drawbridge.is_out_of_reach(_client.world, planned):
					detail += "\n" + _too_wide_for_bridge()
	if _client.frame.get("center_rebuild_required", false):
		var locked := false
		for action: Array in actions:
			if action[1] in ["upgrade_fence", "convert_gate"] \
					or (action[1] == "work" and _client._construction_waits_for_center(_client.active_building, building)):
				if action.size() < 3:
					action.append(true)
				else:
					action[2] = true
				locked = true
		if locked:
			detail += "\n" + _client.message("rebuild_center_first")
	# A gate can also be opened from the far end of its bridge.
	var across := Drawbridge.is_at_far_end(_client.view.bridges.get(_client.active_building, []), _client.player_position())
	if not near:
		if not across:
			detail += "\n" + (_client.loc("Подойдите к секции забора.", "Approach the fence segment.") if fence
				else _client.loc("Подойдите ко входу.", "Approach the entrance."))
		for action: Array in actions:
			if across and action[1] == "gate_toggle":
				continue
			if action.size() < 3:
				action.append(true)
			else:
				action[2] = true
	_client.hud.update_interaction(kind, detail, actions, title)

func _too_wide_for_bridge() -> String:
	return _client.loc("Мост не достанет до другого берега: он длиной до %d клеток.",
		"A bridge cannot reach the other bank: it is up to %d tiles long.") % Drawbridge.LONGEST

func _building_action(action: String) -> void:
	if _client.active_building.is_empty():
		return
	match action:
		"recipes":
			var station_id: String = _client.active_building
			if not _client.frame.get("craft_stations", {}).has(station_id):
				_client.hud.notify(_client.message("station_required"))
				return
			_client.toggle_panel("inventory")
			_client.inventory_view.open_station(station_id, _client.frame, _client.own_id)
		"settlement": _client.toggle_panel("settlement")
		"resident_book": _client._open_resident_book()
		"open_storage": _client._open_storage(_client.active_building)
		"work": _client.session.send_action("work", [_client.active_building])
		"work_stop": _client.session.send_action("work_stop")
		"upgrade_fence": _client.session.send_action("upgrade_fence", [_client.active_building])
		"convert_gate": _client.session.send_action("convert_gate", [_client.active_building])
		"gate_toggle":
			var building: Dictionary = _client.frame.get("buildings", {}).get(_client.active_building, {})
			if Placement.is_gate(building):
				_client.session.send_action("set_gate", [_client.active_building, not Placement.gate_open(building)])
		_: _client.session.send_action("use_building", [_client.active_building, action])
