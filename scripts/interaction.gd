extends RefCounted
## What the hero can reach and what the pointer means: whom a blow is for, what E does, and the hint that says so.

const InventoryUI = preload("res://scripts/inventory_ui.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Resources = preload("res://scripts/resource_rules.gd")
const RiverSites = preload("res://scripts/river_sites.gd")
const RiverWorks = preload("res://scripts/river_works.gd")
const Places = preload("res://scripts/rare_places.gd")
const Teamwork = preload("res://scripts/teamwork.gd")
const Bosses = preload("res://scripts/raid_bosses.gd")
const Engines = preload("res://scripts/siege_engines.gd")
const Elshibek = preload("res://scripts/elshibek.gd")
const Fortifications = preload("res://scripts/fortifications.gd")
const MELEE_REACH := preload("res://scripts/simulation.gd").MELEE_REACH

const RIVER_NEWS_DISTANCE := 16.0
const FOE_NEAR := 6.0
const FAR_HINT := 10.0

var interaction_mark: Array[String] = ["", ""]
var _client: Node

func _init(client: Node) -> void:
	_client = client

func _combat_target() -> Dictionary:
	var pointer: Vector2 = _client.pointer_on_map()
	var aim: Dictionary = _client.view.picks.building_attack_target(_client.pointer_on_screen())
	var before_distance := float(aim.get("distance", INF))
	var bandit_id: String = _client.view.picks.bandit_at_point(pointer, before_distance)
	var bandit: Dictionary = _client.frame.get("bandits", {}).get(bandit_id, {})
	if not bandit.is_empty() and float(bandit.get("health", 100.0)) > 0.0:
		return {"id": bandit_id, "point": _client.point(bandit)}
	var animal_id: String = _client.view.picks.animal_at_point(pointer, before_distance)
	var animal: Dictionary = _client.frame.get("animals", {}).get(animal_id, {})
	if not animal.is_empty() and animal.get("state") != "dead" and float(animal.get("health", 100.0)) > 0.0:
		return {"id": animal_id, "point": _client.point(animal)}
	var tar_id: String = _client.view.picks.building_at_point(pointer) if _client.equipped_item() == "bow" else ""
	var tar: Dictionary = _client.frame.get("buildings", {}).get(tar_id, {})
	if tar.get("type") == "tar_patch" and float(tar.progress) >= 100.0 and not tar.has("alight"):
		return {"id": tar_id, "point": _client.point(tar)}
	return {}

func _attack_target(id: String, target: Vector2, bow_release := false) -> void:
	var direction: Vector2 = target - _client.player_position()
	if direction.is_zero_approx():
		direction = Vector2.DOWN
	_client.view.face_target(target)
	if bow_release:
		_client.session.send_action("bow_release", [direction.normalized(), id, _client.bow_gesture])
	else:
		_client.session.send_action("attack", [direction.normalized(), id])

func gather() -> void:
	_act_on(_interaction_target())

func _act_on(target: Dictionary) -> void:
	var id := str(target.get("id", ""))
	match target.action:
		"rescue", "open_chest", "tend", "welcome", "pickup", "lift", "talk": _client.session.send_action(target.action, [id])
		"light_brazier":
			_client.view.face_target(target.at)
			_client.session.send_action("light_brazier", target.brazier)
		"book": _client._open_resident_book()
		"work": _client._manual_build(id)
		"storage": _client._open_storage(id)
		"building": _client._open_building_use(id)
		"resource":
			var cell: Vector2i = target.cell
			_client.view.face_target(Vector2(cell))
			_client.session.send_action("mine" if target.source in _client.MINE_SOURCES else "gather", [cell])
		"river":
			_client.view.face_target(RiverWorks.work_point(_client.view.river.sites[id], _client.player_position()))
			_client.session.send_action("river", [id])
		"feedback": _client.hud.notify(_client.message(target.code))

## One key for everything that friends do with their hands. What it means depends on who is near.
func help_friends() -> void:
	var deed := _team_deed()
	match deed.get("action", ""):
		"push":
			var place: Vector2 = _client.point(_client.frame.bandits[deed.id])
			var direction: Vector2 = place - _client.player_position()
			_client._end_bow_draw()
			_client.view.face_target(place)
			_client.session.send_action("push", [direction.normalized() if not direction.is_zero_approx() else Vector2.DOWN, deed.id])
		"jump_down":
			_client.session.send_action("jump_down", [(_client.pointer_on_map() - _client.player_position()).normalized()])
		"boost":
			_client.view.face_target(_client.point(_client.frame.players[deed.id]))
			_client.session.send_action("boost", [deed.id])
		"carry":
			_client._end_bow_draw()
			_client.session.send_action("carry", [deed.id])
		_:
			_client.hud.notify(_client.loc("Здесь пригодится друг у стены, раненый или враг вплотную.",
				"This needs a friend at a wall, somebody wounded or an enemy right next to you."))

func _team_deed() -> Dictionary:
	var own: Dictionary = _client.player_record()
	if own.is_empty() or own.has("fort_climb") or own.get("swimming", false) or _client.strategy or _client.news._is_down():
		return {}
	if own.has("carrying"):
		return {"action": "carry", "id": own.carrying}
	if own.has("fort_stand"):
		var below: Dictionary = _client.frame.get("buildings", {}).get(own.fort_stand, {})
		return {"action": "jump_down"} if Fortifications.is_wall_deck(below) else {}
	# An enemy under the pointer comes first, and one who only stands near comes last.
	var aimed: String = _client.view.picks.bandit_at_point(_client.pointer_on_map())
	if _can_push(aimed):
		return {"action": "push", "id": aimed}
	var wounded: String = _client.news._fallen_friend()
	if not wounded.is_empty() and not own.has("lifting"):
		return {"action": "carry", "id": wounded}
	var friend := _friend_at_wall()
	if not friend.is_empty():
		return {"action": "boost", "id": friend}
	var nearest := MELEE_REACH
	var foe := ""
	for id: String in _client.frame.get("bandits", {}):
		var distance: float = _client.player_position().distance_to(_client.point(_client.frame.bandits[id]))
		if distance <= nearest and _can_push(id):
			nearest = distance
			foe = id
	return {} if foe.is_empty() else {"action": "push", "id": foe}

func _can_push(id: String) -> bool:
	var foe: Dictionary = _client.frame.get("bandits", {}).get(id, {})
	if foe.is_empty() or float(foe.get("health", 0.0)) <= 0.0 or foe.has("climb_wall") or foe.has("held") or foe.get("state") == "sunk":
		return false
	var variant := str(foe.get("variant", ""))
	return not Bosses.is_boss(variant) and not Engines.is_engine(variant) and variant != Elshibek.VARIANT \
		and _client.player_position().distance_to(_client.point(foe)) <= MELEE_REACH

func _friend_at_wall() -> String:
	var nearest := Teamwork.FRIEND_REACH
	var found := ""
	for id: String in _client.frame.get("players", {}):
		var friend: Dictionary = _client.frame.players[id]
		var distance: float = _client.player_position().distance_to(_client.point(friend))
		if id == _client.own_id or distance > nearest or friend.has("fort_stand") or friend.has("fort_climb") \
				or friend.has("fallen") or friend.get("swimming", false) or not _wall_near(_client.point(friend)):
			continue
		nearest = distance
		found = id
	return found

func _wall_near(place: Vector2) -> bool:
	for wall: Dictionary in _client.frame.get("buildings", {}).values():
		if _client.point(wall).distance_to(place) < Teamwork.WALL_REACH and Fortifications.is_wall_deck(wall) \
				and wall.get("owner") == _client.settlement_owner():
			return true
	return false

func _team_hint() -> String:
	if _client.frame.is_empty() or not _client.panel.is_empty() or _client._pointer_builds() or _client._modal_open():
		return ""
	var deed := _team_deed()
	var words := ""
	match deed.get("action", ""):
		"push":
			var arms: Dictionary = _client.player_record().get("arms", {})
			if arms.get("act") != Teamwork.PUSH:
				words = _client.loc("Толкнуть врага", "Push the enemy")
		"jump_down": words = _client.loc("Спрыгнуть со стены", "Jump off the wall")
		"boost": words = _client.loc("Подкинуть на стену", "Throw up onto the wall") + " · " + str(_client.frame.players[deed.id].get("name", ""))
		"carry":
			words = _client.loc("Положить раненого", "Lay the wounded down") if _client.player_record().has("carrying") \
				else _client.loc("Взять на руки", "Carry") + " · " + str(_client.frame.fallen.get(deed.id, {}).get("name", ""))
	return "" if words.is_empty() else "%s · %s" % [OS.get_keycode_string(_client.settings.key("team")), words]

func _interaction_target() -> Dictionary:
	var friend: String = _client.news._fallen_friend()
	if not friend.is_empty():
		return {"action": "lift", "id": friend}
	if _client.player_record().has("river_work"):
		return {"action": "river", "id": _client.player_record().river_work.site}
	var working: String = _client.frame.get("manual_work", "")
	if not working.is_empty() and _client._building_within_reach(working) and not str(_client.frame.buildings[working].get("fence_line", "")).is_empty():
		return {"action": "work", "id": working}
	var captive_id: String = _client.view.picks.get_nearby_captive_id()
	var captive: Dictionary = _client.frame.get("captives", {}).get(captive_id, {})
	if not captive.is_empty() and int(captive.get("remaining", 0)) == 0:
		return {"action": "rescue", "id": captive_id}
	var brazier: Array = _client.view.picks.get_nearby_brazier()
	if not brazier.is_empty():
		return {"action": "light_brazier", "brazier": brazier, "at": Places.braziers(_client.frame.camps[brazier[0]])[brazier[1]]}
	var chest_id: String = _client.view.picks.get_nearby_chest_id()
	var chest_camp: Dictionary = _client.frame.get("camps", {}).get(chest_id, {})
	if not chest_camp.is_empty() and int(chest_camp.remaining) == 0:
		return {"action": "open_chest", "id": chest_id}
	var refugee: String = _client.view.picks.get_nearby_refugee_id()
	if not refugee.is_empty():
		return {"action": "welcome", "id": refugee}
	var stranger: String = _client.view.picks.get_nearby_stranger_id()
	if not stranger.is_empty():
		if not _client.frame.events[stranger].has("invite"):
			return {"action": "tend", "id": stranger}
		if _client.view.picks.get_nearby_drop_id().is_empty():
			return {"action": "welcome", "id": stranger}
	var sitter := _sitter_at_pointer()
	if not sitter.is_empty():
		return {"action": "talk", "id": sitter}
	var target := _aimed_target()
	if target.is_empty():
		target = _target_by_pointer()
	# Whoever stands at a bridge or a dam came for it, not for the grass on the bank.
	if target.get("action", "resource") == "resource":
		var crossing := RiverWorks.nearby(_client.view.river.sites, _client.player_position())
		if not crossing.is_empty() and not _client.world.is_bridged(Vector2i(_client.player_position().round())):
			return {"action": "river", "id": crossing}
	if not target.is_empty():
		return target
	# A fence or a trap in good order answers only when nothing else is at hand.
	var building: String = _client._near_building()
	if not building.is_empty():
		return {"action": "building", "id": building}
	if not captive.is_empty() or not chest_camp.is_empty():
		return {"action": "feedback", "code": "captive_guarded"}
	var held: String = _client.equipped_item()
	if held in ["pickaxe", "iron_pickaxe"]:
		return {"action": "feedback", "code": "mine_control"}
	if held == "axe":
		return {"action": "feedback", "code": "no_tree_nearby"}
	return {"action": "feedback", "code": "nothing_to_pick_up"}

## Elshibek under the pointer, while he sits and does not fight.
func _sitter_at_pointer() -> String:
	var id: String = _client.view.picks.bandit_at_point(_client.pointer_on_map())
	return id if _client.frame.get("bandits", {}).get(id, {}).get("state", "") == "sit" else ""

## What the pointer rests on, if the hero can reach it.
func _aimed_target() -> Dictionary:
	var screen: Vector2 = _client.pointer_on_screen()
	if _client._book_available() and _client.view.book_at_screen_point(screen):
		return {"action": "book"}
	var drop: String = _client.view.picks.drop_under_cursor(screen)
	if not drop.is_empty():
		return {"action": "pickup", "id": drop}
	var drawn := str(_client.view.picks.building_attack_target(screen).get("id", ""))
	if _client._building_within_reach(drawn):
		return _building_target(drawn, true)
	var pointer: Vector2 = _client.pointer_on_map()
	var covered: String = _client.view.picks.building_at_point(pointer)
	var resource := _pointed_resource(pointer)
	# Grass and stones in front of a building do not hide it. A tree does.
	if resource.get("source", "") != "wood" and _client._building_within_reach(covered):
		return _building_target(covered, true)
	return resource

## With the pointer on nothing, everything within reach competes, and the closest to the pointer wins.
func _target_by_pointer() -> Dictionary:
	var pointer: Vector2 = _client.pointer_on_map()
	var best := {}
	var closest := INF
	for id: String in _client.view.picks.drops_in_reach():
		var distance: float = pointer.distance_to(_client.point(_client.frame.drops[id]))
		if distance < closest:
			closest = distance
			best = {"action": "pickup", "id": id}
	var buildings: Dictionary = _client.frame.get("buildings", {})
	for id: String in buildings:
		var building: Dictionary = buildings[id]
		if not _client._building_within_reach(id) or (Placement.is_open_sided(str(building.type)) and not Placement.is_gate(building)
				and not building.has("sprung") and not _client._building_needs_work(building)):
			continue
		for cell in Placement.building_cells(building):
			var distance: float = pointer.distance_to(Vector2(cell))
			if distance < closest:
				closest = distance
				best = _building_target(id, false)
	if _client._book_available() and pointer.distance_to(_client.view.picks.book_position()) < closest:
		best = {"action": "book"}
	# Plants grow everywhere, so they do not compete with a door or a thing on the ground.
	return best if not best.is_empty() else _near_resource()

func _building_target(id: String, aimed: bool) -> Dictionary:
	var building: Dictionary = _client.frame.buildings[id]
	if building.has("sprung"):
		return {"action": "work", "id": id}
	# Pointing at a damaged warehouse or house offers the repair. Otherwise its door opens.
	if aimed and _client._building_needs_repair(building):
		return {"action": "building", "id": id}
	if _client._building_needs_work(building):
		return {"action": "work", "id": id}
	if _client._direct_storage(building) and (aimed or _client._storage_in_reach(id)):
		return {"action": "storage", "id": id}
	return {"action": "building", "id": id}

## In a fight a click has to strike, whatever lies under the pointer.
func _foe_near() -> bool:
	var origin: Vector2 = _client.player_position()
	for foe: Dictionary in _client.frame.get("bandits", {}).values():
		if float(foe.get("health", 100.0)) > 0.0 and origin.distance_to(_client.point(foe)) <= FOE_NEAR:
			return true
	return false

func _pointed_resource(pointer: Vector2) -> Dictionary:
	var pointed: Dictionary = _client.view.picks.resource_at_point(pointer)
	if not pointed.is_empty() and _client.player_position().distance_squared_to(Vector2(pointed.cell)) <= _client.RANGE_SQUARED \
			and _resource_tool_ready(pointed.source, _client.equipped_item()):
		return {"action": "resource", "cell": pointed.cell, "source": pointed.source}
	return {}

func _near_resource() -> Dictionary:
	var origin: Vector2 = _client.player_position()
	var held: String = _client.equipped_item()
	var cell := Vector2i(origin.round())
	var best: float = _client.RANGE_SQUARED + 0.0001
	var target := {}
	for y in range(-2, 3):
		for x in range(-2, 3):
			var candidate := cell + Vector2i(x, y)
			var distance := Vector2(candidate).distance_squared_to(origin)
			if distance > _client.RANGE_SQUARED or distance >= best:
				continue
			var source: String = _client.world.resource_at(candidate)
			if not _resource_tool_ready(source, held):
				continue
			var key := "%d,%d" % [candidate.x, candidate.y]
			if int(_client.frame.deposits.get(key, {}).get("left", 1)) <= 0:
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
	if _client.strategy or not _client.panel.is_empty() or _client._pointer_builds() or _client._modal_open() or _client.news._is_down() \
			or not Resources.tool_matches("axe", _client.equipped_item()):
		return Vector2i.MAX
	var target := _pointed_resource(_client.pointer_on_map())
	if target.is_empty():
		target = _near_resource()
	return target.cell if target.get("source") == "wood" else Vector2i.MAX

func _update_interaction_hint() -> void:
	interaction_mark = ["", ""]
	var hint := _interaction_hint()
	var lines: Array[String] = [hint, _team_hint()]
	_client.hud.set_interaction_hint("\n".join(lines.filter(func(line: String) -> bool: return not line.is_empty())))
	_client.view.picks.set_interaction_target(interaction_mark[0], interaction_mark[1], hint.replace(" · ", "  ") if interaction_mark[0] == "buildings" else "")

func _interaction_hint() -> String:
	var hint := ""
	if not _client.frame.is_empty() and _client.panel.is_empty() and not _client._pointer_builds() and not _client._modal_open():
		if _client.news._is_down():
			return ""
		if _client.strategy:
			if not _client._selected_resident_for_inspection().is_empty():
				var key := OS.get_keycode_string(_client.settings.key("interact"))
				hint = "%s · %s" % [key, _client.loc("Инвентарь жителя", "Resident inventory")]
			return hint
		if not _client._resident_at_pointer().is_empty() and _client.news._fallen_friend().is_empty():
			return _client.loc("ЛКМ · Инвентарь жителя", "LMB · Resident inventory")
		if _client.player_record().has("digging") or _client.trench_drag_start != Vector2i.MAX:
			return _client._trench_hint()
		var target := _interaction_target()
		var key := OS.get_keycode_string(_client.settings.key("interact"))
		if target.action in ["work", "storage", "building"]:
			interaction_mark = ["buildings", target.id]
		elif target.action == "pickup":
			interaction_mark = ["drops", target.id]
		match target.action:
			"lift":
				var verb: String = _client.loc("Отпустить", "Let go") if _client.player_record().has("lifting") else _client.loc("Поднять друга", "Help up")
				if _client.frame.get("residents", {}).has(target.id):
					verb = _client.loc("Поднять раненого", "Help the wounded up")
				hint = "%s · %s · %s" % [key, verb, _client.frame.fallen.get(target.id, {}).get("name", "")]
			"work":
				var site: Dictionary = _client.frame.buildings[target.id]
				var upgrading := not str(site.get("upgrade_to", "")).is_empty()
				var progress := float(site.get("upgrade_progress", 0.0)) if upgrading else float(site.progress)
				var verb: String = _client.loc("Строить", "Build") if not upgrading else _client.loc("Улучшить", "Upgrade")
				if site.has("sprung"):
					verb = _client._rearm_label(site.type)
					progress = 100.0 * float(site.hp) / float(Economy.BUILDINGS[site.type].hit_points)
				if _client._is_center_rebuild_site(target.id, site):
					verb = _client.loc("Достроить", "Finish")
				if _client._construction_waits_for_center(target.id, site):
					verb = _client.loc("Осмотреть стройплощадку", "Inspect construction site")
				elif _client.frame.get("manual_work", "") == target.id:
					verb = _client.loc("Остановить работу", "Stop work")
				hint = "%s · %s · %s %d%%" % [key, verb, _client.hud.building_name(site.type), floori(progress)]
			"resource": hint = _resource_hint(target, key)
			"talk": hint = _client.loc("ЛКМ · Поговорить с Елшибеком", "LMB · Talk to Elshibek")
			"river": hint = _river_hint(target.id, key)
			"feedback": hint = _hover_hint()
			# Pickups, captives and chests already display a prompt next to their sprites.
			"storage": hint = "%s · %s" % [key, _client.loc("Открыть амбар", "Open storehouse")
				if _client.frame.buildings.get(target.id, {}).get("type") == "warehouse" else _client.loc("Открыть свой дом", "Open your house")]
			"book": hint = "%s · %s" % [key, _client.loc("Открыть книгу поселения", "Open the settlement ledger")]
			"building":
				var building: Dictionary = _client.frame.buildings[target.id]
				var caption: String = _client.hud.building_name(building.type)
				if _client._building_needs_repair(building):
					caption = _client.loc("Осмотреть и ремонтировать · %s", "Inspect and repair · %s") % caption
				hint = "%s · %s" % [key, caption]
	return hint

func _river_hint(id: String, key: String) -> String:
	var state: Dictionary = _client.view.river.states.get(id, {})
	var kind: String = _client.view.river.sites[id].kind
	var work: Dictionary = _client.player_record().get("river_work", {})
	if work.get("site") == id:
		var verb: String = _client.loc("Чиним плотину", "Mending the dam")
		if kind == RiverSites.BRIDGE:
			verb = _client.loc("Чиним мост", "Mending the bridge") if state.broken else _client.loc("Ломаем мост", "Breaking the bridge")
		return "%s · %d%% · %s · %s" % [verb, floori(100.0 * float(work.share)), key, _client.loc("Остановиться", "Stop")]
	var price: String = _client.hud.cost_text(RiverWorks.price(kind))
	if kind == RiverSites.BRIDGE:
		return "%s · %s" % [key, _client.loc("Починить мост · ", "Mend the bridge · ") + price if state.broken else _client.loc("Сломать мост", "Break the bridge")]
	match str(state.state):
		RiverWorks.FILLING: return _client.loc("Плотина набирает воду · %d%%", "The dam is filling up · %d%%") % floori(100.0 * float(state.share))
		RiverWorks.READY: return "%s · %s" % [key, _client.loc("Открыть плотину", "Open the dam")]
		RiverWorks.FLOOD: return _client.loc("Вода идёт вниз по реке", "The water runs down the river")
	return "%s · %s" % [key, _client.loc("Починить старую плотину · ", "Mend the old dam · ") + price]

## Whoever is near hears what has become of a bridge or a dam.
func _observe_river(before: Dictionary, now: Dictionary) -> void:
	for id: String in now:
		if not before.has(id) or not _client.view.river.sites.has(id):
			continue
		var near: bool = _client.player_position().distance_to(Vector2(_client.view.river.sites[id].near)) <= RIVER_NEWS_DISTANCE
		if now[id].has("broken"):
			if near and now[id].broken != before[id].broken:
				_client.hud.notify(_client.loc("Мост сломан. Серым Плащам придётся идти в обход.", "The bridge is down. The Greycloaks have to go around.") if now[id].broken
					else _client.loc("Мост снова цел.", "The bridge is whole again."))
		elif now[id].state != before[id].state:
			if near and now[id].state == RiverWorks.FILLING:
				_client.hud.notify(_client.loc("Плотина закрыта. Вода наберётся примерно за две минуты.", "The dam is shut. It fills up in about two minutes."))
			elif now[id].state == RiverWorks.READY:
				_client.hud.notify(_client.loc("Плотина полна. Откройте её, когда Серые Плащи пойдут вброд.", "The dam is full. Open it when the Greycloaks wade through the ford."))

func _resource_hint(target: Dictionary, key: String) -> String:
	var source: String = target.source
	var item: String = Resources.RULES[source].item
	var verb: String = _client.loc("Собрать", "Gather")
	if source == "wood":
		verb = _client.loc("Рубить дерево", "Chop tree")
	elif source in _client.MINE_SOURCES:
		verb = _client.loc("Добывать %s", "Mine %s") % InventoryUI.item_name(item, _client.language).to_lower()
	else:
		verb = "%s · %s" % [verb, InventoryUI.item_name(item, _client.language)]
	var cell: Vector2i = target.cell
	var deposit: Dictionary = _client.frame.deposits.get("%d,%d" % [cell.x, cell.y], {})
	var hits := int(deposit.get("chop_hits_left", deposit.get("mine_hits_left", 0)))
	if hits > 0:
		verb += " · " + _client.loc("Ударов осталось %d", "%d hits left") % hits
	return "%s · %s" % [key, verb]

func _hover_hint() -> String:
	var pointer: Vector2 = _client.pointer_on_map()
	var site: Dictionary = _client.frame.buildings.get(_client.view.picks.building_at_point(pointer), {})
	if site.get("owner") == _client.settlement_owner() and _client._building_needs_work(site):
		return _client.loc("Подойдите ко входу на стройплощадку", "Approach the construction site entrance")
	if site.get("owner") == _client.settlement_owner() and not Placement.is_open_sided(str(site.type)) \
			and _client.player_position().distance_to(_client.point(site)) <= FAR_HINT:
		return _client.loc("Подойдите ко входу · %s", "Approach the entrance · %s") % _client.hud.building_name(site.type)
	var resource: Dictionary = _client.view.picks.resource_at_point(pointer)
	if resource.is_empty():
		var trench: String = _client._trench_hint()
		return trench if not trench.is_empty() else _client._nearby_resident_hint()
	if _client.player_position().distance_squared_to(Vector2(resource.cell)) > _client.RANGE_SQUARED:
		return _client.loc("Подойдите ближе к ресурсу", "Move closer to the resource")
	var tool: String = Resources.RULES[resource.source].tool
	if not tool.is_empty() and not _resource_tool_ready(resource.source, _client.equipped_item()):
		return _client.loc("Возьмите инструмент · %s", "Equip a tool · %s") % InventoryUI.item_name(tool, _client.language)
	return ""
