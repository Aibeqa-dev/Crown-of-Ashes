extends Control
## The training of a new player: one task at a time, with a mark over the place in the world or a frame around the button.
## A task counts when the game itself shows that it is done, so any way of doing it is right.
## Without the training only the first task remains, because everybody has to find the shorts.

signal finished

const Royal = preload("res://art/royal/royal.gd")
const Frame = preload("res://scripts/launch_menu.gd")
const KeyCap = preload("res://scripts/key_cap.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Inventory = preload("res://scripts/inventory_ui.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Prologue = preload("res://scripts/prologue.gd")
const PROGRESS := "user://tutorial.cfg"
const SECTION := "heroes"
const DECLINED := "declined"
const COMPLETE := "complete"
const STEPS := ["shorts", "camera", "gather", "axe", "hold_axe", "chop", "logs", "saw", "stones", "pickaxe", "mine", "fight", "map", "build", "advice"]
# Tasks in the open, which an open window only hides.
const OUTDOORS := ["shorts", "camera", "gather", "chop", "logs", "stones", "mine", "fight"]
const CARD := Vector2(20, 86)
const CARD_WIDTH := 372.0
const WIDE_CARD := 640.0
const CHEER_SECONDS := 1.0
const EDGE_GAP := Vector2(230, 140)
const NEAR := 2.0
const DONE := Color("9ed06f")
const BRIGHT := Color("ffcf5e")
# Panels that leave no room for the card, or have nothing to do with the tasks.
const QUIET_PANELS := ["storage", "resident_book", "resident_inventory", "clan", "hero", "settlement", "building_use"]

var client: Node
var active := false
# Only the shorts, for a player who does not want the training.
var brief := false
var step := ""

var _language := "ru"
var _card: PanelContainer
var _heading: Label
var _counter: Label
var _bar: ProgressBar
var _lines: HFlowContainer
var _amount: Label
var _next: Button
var _skip: Button
var _stop: Button
var _buttons: HBoxContainer
var _shown := ""
var _cheer := 0.0
var _time := 0.0
var _slide := 0.0
# What the player has already tried in the current task.
var _tried := {}
var _camera_was := Vector2.ZERO
var _framed: Control

func setup(game: Node, language: String) -> void:
	name = "Tutorial"
	client = game
	_language = language
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Royal.theme()
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", Royal.card(Vector4(18, 13, 18, 15), 15.0))
	add_child(_card)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 7)
	_card.add_child(stack)
	var top := HBoxContainer.new()
	stack.add_child(top)
	_heading = Frame.label("", 19, Royal.GOLD)
	_heading.add_theme_font_override("font", Royal.FACE)
	_heading.size_flags_horizontal = SIZE_EXPAND_FILL
	_heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(_heading)
	_counter = Frame.label("", 14, Royal.DIM)
	_counter.size_flags_vertical = SIZE_SHRINK_CENTER
	top.add_child(_counter)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size.y = 5
	_bar.mouse_filter = MOUSE_FILTER_IGNORE
	Royal.bar(_bar, Royal.GOLD)
	stack.add_child(_bar)
	_lines = HFlowContainer.new()
	_lines.add_theme_constant_override("h_separation", 5)
	_lines.add_theme_constant_override("v_separation", 1)
	_lines.mouse_filter = MOUSE_FILTER_IGNORE
	stack.add_child(_lines)
	_amount = Frame.label("", 16, DONE)
	stack.add_child(_amount)
	_buttons = HBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 8)
	stack.add_child(_buttons)
	_next = Frame.primary_button(32)
	_skip = Frame.button("", 32)
	_stop = Frame.button("", 32)
	for button: Button in [_next, _skip, _stop]:
		Royal.button(button, button == _next)
		button.add_theme_font_size_override("font_size", 14)
		button.focus_mode = FOCUS_NONE
		_buttons.add_child(button)
	_next.pressed.connect(func() -> void: _tried.read = true)
	_skip.pressed.connect(func() -> void:
		if _cheer <= 0.0:
			_move_on())
	_stop.pressed.connect(stop)
	hide()

func _ready() -> void:
	set_process(active)

func set_language(language: String) -> void:
	_language = language
	_shown = ""

# ---- Which hero has gone how far

static func progress(id: String) -> String:
	var file := ConfigFile.new()
	return str(file.get_value(SECTION, id, "")) if file.load(PROGRESS) == OK else ""

static func remember(id: String, value: String) -> void:
	var file := ConfigFile.new()
	file.load(PROGRESS)
	file.set_value(SECTION, id, value)
	file.save(PROGRESS)

func start(from := "") -> void:
	brief = false
	active = true
	_enter(from if from in STEPS else STEPS[0])

## Shows the way to the shorts and nothing more.
func point_to_shorts() -> void:
	brief = true
	active = true
	_enter("shorts")

func stop() -> void:
	if not active:
		return
	if not brief:
		remember(client.own_id, COMPLETE)
	dismiss()
	finished.emit()

## Puts the card away without a trace, for example when the player leaves the world.
func dismiss() -> void:
	active = false
	step = ""
	hide()
	set_process(false)

func _enter(next: String) -> void:
	step = next
	_tried = {}
	_shown = ""
	_cheer = 0.0
	_slide = 0.0
	_camera_was = Vector2.ZERO
	if not brief:
		remember(client.own_id, step)
	set_process(true)

func _move_on() -> void:
	var index := STEPS.find(step) + 1
	# What the hero already has needs no lesson.
	while not brief and index < STEPS.size() and _is_done(STEPS[index], {}):
		index += 1
	if brief or index >= STEPS.size():
		stop()
	else:
		_enter(STEPS[index])

## Answers of the host that prove a deed.
func observe(code: String) -> void:
	if not active:
		return
	match code.get_slice(":", 0):
		"tree_felled": _tried.felled = true
		"rock_hit", "rock_broken": _tried.mined = true

# ---- The tasks

func _bag() -> Array:
	return client.frame.get("bag", [])

func _count(item: String) -> int:
	return int(client.frame.get("inventory", {}).get(item, 0))

func _owns(tools: Array) -> bool:
	return _bag().any(func(slot: Dictionary) -> bool: return Items.base_item(slot.get("item", "")) in tools)

func _has_axe() -> bool:
	return _owns(["axe"])

func _has_pickaxe() -> bool:
	return _owns(["pickaxe", "iron_pickaxe"])

func _is_done(task: String, tried: Dictionary) -> bool:
	match task:
		"shorts": return not client.frame.get("drops", {}).has(Prologue.DROP_ID)
		"camera": return tried.has("zoomed") and tried.has("turned")
		"gather": return _has_axe() or Pack.can_craft(_bag(), "axe")
		"axe": return _has_axe()
		"hold_axe": return client.equipped_item() == "axe" and client.panel != "inventory"
		"chop": return tried.has("felled") or _count("log") > 0 or _count("wood") >= 3 or _has_pickaxe()
		"logs": return _count("log") > 0 or _count("wood") >= 3 or _has_pickaxe()
		"saw": return _count("wood") >= 3 or _has_pickaxe()
		"stones": return _count("stone") >= 5 or _has_pickaxe()
		"pickaxe": return _has_pickaxe()
		"mine": return tried.has("mined")
		"fight": return tried.has("swung") and tried.has("blocked")
		"map": return tried.has("map") and client.panel != "map"
		"build": return client.selected_build == "settlement_center" or not client.frame.get("own_settlement", {}).is_empty()
		"advice": return tried.has("read")
	return true

# A lost axe or spent stones lead back to the task that brings them.
func _missing() -> String:
	match step:
		"axe": return "" if Pack.can_craft(_bag(), "axe") else "gather"
		"hold_axe", "chop": return "" if _has_axe() else "gather"
		"logs": return "" if not _nearest_drop("log").is_empty() else "chop"
		"saw": return "" if _count("log") > 0 else "chop"
		"pickaxe":
			if _count("wood") < 3:
				return "saw" if _count("log") > 0 else "chop"
			return "" if _count("stone") >= 5 else "stones"
		"mine":
			return "" if _has_pickaxe() else "gather"
	return ""

func _title() -> String:
	match step:
		"shorts": return _t("Найдите походные шорты", "Find the trail shorts")
		"camera": return _t("Осмотритесь", "Look around")
		"gather": return _t("Соберите ветки и камни", "Gather branches and stones")
		"axe": return _t("Сделайте топор", "Make an axe")
		"hold_axe": return _t("Возьмите топор в руки", "Take the axe in hand")
		"chop": return _t("Срубите дерево", "Fell a tree")
		"logs": return _t("Подберите брёвна", "Pick up the logs")
		"saw": return _t("Распилите бревно", "Saw a log")
		"stones": return _t("Соберите камни", "Collect stones")
		"pickaxe": return _t("Сделайте кирку", "Make a pickaxe")
		"mine": return _t("Разбейте залежь", "Break a deposit")
		"fight": return _t("Научитесь драться", "Learn to fight")
		"map": return _t("Откройте карту", "Open the map")
		"build": return _t("Заложите деревню", "Start a village")
		"advice": return _t("Дальше вы сами", "Now it is up to you")
	return ""

# Words in square brackets are keys of the player, words in angle brackets are parts of the mouse.
func _text() -> String:
	var inventory: bool = client.panel == "inventory"
	if step in OUTDOORS and client.panel in ["inventory", "build", "map"]:
		return _t("[%s] — закрыть окно и вернуться к делу", "[%s] — close the window and go on") % client.panel
	match step:
		"shorts":
			return _t("[interact] — надеть походные шорты", "[interact] — put the trail shorts on") if _distance() <= NEAR \
				else _t("Идите к отметке: [move_up] [move_left] [move_down] [move_right] Удерживайте [sprint], чтобы бежать", "Walk to the mark: [move_up] [move_left] [move_down] [move_right] Hold [sprint] to run")
		"camera":
			return _t("<wheel> покрутите колесо, чтобы приблизить или отдалить. <wheel_drag> Зажмите колесо и ведите мышь, чтобы повернуть камеру",
				"<wheel> roll the wheel to zoom. <wheel_drag> Hold the wheel and move the mouse to turn the camera")
		"gather", "stones":
			return _t("Подойдите к отметке. [interact] — подобрать", "Come to the mark. [interact] — pick up")
		"axe", "pickaxe":
			var name := Inventory.item_name(step, _language)
			return _t("Откройте «Создать вручную» и выберите «%s». Где взять материалы, подскажет «Книга ремёсел».", "Find “%s” under Craft by hand. The Crafting handbook lists the sources of each material.") % name if inventory \
				else _t("[inventory] — открыть инвентарь", "[inventory] — open the inventory")
		"saw":
			return _t("Откройте «Создать вручную» и создайте древесину: из бревна выйдет 4", "Open “Craft by hand” and make timber: a log gives 4") if inventory \
				else _t("[inventory] — открыть инвентарь", "[inventory] — open the inventory")
		"hold_axe":
			var slot := _slot_of(["axe"])
			if slot >= Pack.HOTBAR_COUNT:
				return _t("Перетащите топор на нижнюю панель", "Drag the axe to the hotbar") if inventory \
					else _t("[inventory] — открыть инвентарь", "[inventory] — open the inventory")
			if inventory and client.equipped_item() == "axe":
				return _t("[inventory] — закрыть инвентарь", "[inventory] — close the inventory")
			return _t("[hotbar_%d] — взять топор", "[hotbar_%d] — take the axe") % (slot + 1)
		"chop":
			if client.equipped_item() != "axe":
				return _t("[hotbar_%d] — взять топор", "[hotbar_%d] — take the axe") % (_slot_of(["axe"]) + 1)
			return _t("Подойдите к дереву. <left> или [interact] — рубить. Повторяйте, пока оно не упадёт", "Come to the tree. <left> or [interact] — chop. Repeat until it falls")
		"logs":
			return _t("Брёвна лежат у пня. [interact] — подобрать", "The logs lie by the stump. [interact] — pick up")
		"mine":
			if client.equipped_item() not in ["pickaxe", "iron_pickaxe"]:
				return _t("[hotbar_%d] — взять кирку", "[hotbar_%d] — take the pickaxe") % (_slot_of(["pickaxe", "iron_pickaxe"]) + 1)
			return _t("Подойдите к залежи. <left> или [interact] — бить киркой", "Come to the deposit. <left> or [interact] — strike it with the pickaxe")
		"fight":
			return _t("<left> — ударить туда, куда смотрит мышь. <right> удерживайте, чтобы закрыться от удара", "<left> — strike where the mouse points. Hold <right> to block a blow")
		"map":
			return _t("[map] — закрыть карту. На ней видны лагеря Серых Плащей: в одном держат пленного, в других стоят сундуки", "[map] — close the map. It shows Greycloak camps: one holds a prisoner, others have chests") if client.panel == "map" \
				else _t("[map] — посмотреть, что вокруг", "[map] — see what is around")
		"build":
			if client.panel == "build":
				return _t("Выберите «%s» и нажмите <left> на ровном месте. Чего не хватает, показано под кнопкой" % client.hud.building_name("settlement_center"),
					"Choose “%s” and press <left> on level ground. What is missing is shown under the button" % client.hud.building_name("settlement_center"))
			return _t("[build] — открыть строительство", "[build] — open construction")
		"advice":
			return _t("Постройте вечевой двор и избу поселенца. Освободите пленного, чтобы он поселился у вас. Серые Плащи придут на второй день и дальше каждые два дня.",
				"Build the council yard and a settler’s cottage. Free a captive to gain a resident. The Greycloaks raid on day two and every two days thereafter.")
	return ""

func _amounts() -> String:
	if step in OUTDOORS and client.panel == "inventory":
		return ""
	match step:
		"gather":
			return _t("Ветки %d / 3   Камни %d / 2", "Branches %d / 3   Stones %d / 2") % [mini(_count("branch"), 3), mini(_count("stone"), 2)]
		"stones":
			return _t("Камни %d / 5", "Stones %d / 5") % mini(_count("stone"), 5)
		"camera":
			return "%s %s   %s %s" % ["✓" if _tried.has("zoomed") else "○", _t("Приблизить", "Zoom"), "✓" if _tried.has("turned") else "○", _t("Повернуть", "Turn")]
		"fight":
			return "%s %s   %s %s" % ["✓" if _tried.has("swung") else "○", _t("Удар", "Strike"), "✓" if _tried.has("blocked") else "○", _t("Блок", "Block")]
	return ""

func _slot_of(tools: Array) -> int:
	var bag := _bag()
	for index in bag.size():
		if Items.base_item(bag[index].get("item", "")) in tools:
			return index
	return 0

# ---- Places and buttons

## The place to go to, or an empty dictionary.
func _target() -> Dictionary:
	match step:
		"shorts":
			var drops: Dictionary = client.frame.get("drops", {})
			return {"place": client.point(drops[Prologue.DROP_ID])} if drops.has(Prologue.DROP_ID) else {}
		"gather":
			return _nearest("stone", "loose_stone") if _count("branch") >= 3 else _nearest("branch", "branch")
		"stones": return _nearest("stone", "loose_stone")
		"chop": return client.view.nearest_source(["wood"], client.player_position()) if client.equipped_item() == "axe" else {}
		"logs": return _nearest_drop("log")
		"mine": return client.view.nearest_source(["stone", "iron_ore"], client.player_position()) if client.equipped_item() in ["pickaxe", "iron_pickaxe"] else {}
	return {}

func _nearest(item: String, source: String) -> Dictionary:
	var lying := _nearest_drop(item)
	var growing: Dictionary = client.view.nearest_source([source], client.player_position())
	if lying.is_empty() or growing.is_empty():
		return growing if lying.is_empty() else lying
	var from: Vector2 = client.player_position()
	return lying if from.distance_to(lying.place) <= from.distance_to(growing.place) else growing

func _nearest_drop(item: String) -> Dictionary:
	var from: Vector2 = client.player_position()
	var best := {}
	for drop: Dictionary in client.frame.get("drops", {}).values():
		if drop.get("item") == item:
			var place: Vector2 = client.point(drop)
			if best.is_empty() or from.distance_to(place) < from.distance_to(best.place):
				best = {"place": place}
	return best

func _distance() -> float:
	var target := _target()
	return INF if target.is_empty() else client.player_position().distance_to(target.place)

## The button that the task needs now.
func _control() -> Control:
	var inventory: Control = client.inventory_view
	if client.panel == "inventory":
		var recipe: String = {"axe": "axe", "saw": "wood", "pickaxe": "pickaxe"}.get(step, "")
		if not recipe.is_empty():
			return inventory.recipe_buttons.get(recipe) if inventory.recipe_page.visible else inventory.crafting_tab
		if step == "hold_axe" and client.equipped_item() != "axe":
			return inventory._inventory_slot(_slot_of(["axe"]))
		return null
	if client.panel == "build":
		return client.hud.build_control("settlement_center") if step == "build" and client.selected_build.is_empty() else null
	if not client.panel.is_empty():
		return null
	var held := ["axe"] if step in ["hold_axe", "chop"] else (["pickaxe", "iron_pickaxe"] if step == "mine" else [])
	if not held.is_empty() and client.equipped_item() not in held:
		var slot := _slot_of(held)
		return inventory.quick_slots[slot] if slot < Pack.HOTBAR_COUNT else null
	return null

# ---- Every frame

func _process(delta: float) -> void:
	if client.frame.is_empty() or not is_instance_valid(client.hud):
		return
	_time += delta
	_slide = minf(1.0, _slide + delta / 0.35)
	visible = not client.prologue_view.active and not client._modal_open() and not client._is_down() \
		and client.panel not in QUIET_PANELS and not client.strategy
	if client.prologue_view.active:
		return
	_watch_deeds()
	if _cheer > 0.0:
		_cheer -= delta
		if _cheer <= 0.0:
			_move_on()
			if not active:
				return
	elif _is_done(step, _tried):
		_cheer = CHEER_SECONDS
		_framed = null
		client.audio.play_cue("page")
	else:
		var back := _missing()
		if not back.is_empty():
			_enter(back)
	_refresh_card()
	_place_card()
	queue_redraw()

func _watch_deeds() -> void:
	var record: Dictionary = client.player_record()
	if record.get("swing", false):
		_tried.swung = true
	if record.get("block", false):
		_tried.blocked = true
	if client.panel == "map":
		_tried.map = true
	var camera: Vector2 = client.view.camera_pose()
	if _camera_was != Vector2.ZERO:
		if absf(camera.x - _camera_was.x) > 0.5:
			_tried.zoomed = true
		if absf(camera.y - _camera_was.y) > 0.25:
			_tried.turned = true
	else:
		_camera_was = camera

func _refresh_card() -> void:
	var done := _cheer > 0.0
	var text := _t("Готово!", "Done!") if done else _text()
	var stamp := "%s|%s|%s" % [step, text, done]
	if stamp != _shown:
		_shown = stamp
		_heading.text = ("✓ " if done else "") + _title()
		_heading.add_theme_color_override("font_color", DONE if done else Royal.GOLD)
		var place := STEPS.find(step)
		_counter.visible = not brief
		_bar.visible = not brief
		_counter.text = "%d / %d" % [place + 1, STEPS.size()]
		_bar.max_value = STEPS.size()
		_bar.value = place + int(done)
		_write(text)
		_buttons.visible = not brief and not done
		_next.visible = step == "advice"
		_skip.visible = step != "advice"
		_stop.visible = step != "advice"
		_next.text = _t("Понятно", "Got it")
		_skip.text = _t("Пропустить шаг", "Skip this step")
		_stop.text = _t("Завершить обучение", "End the training")
	_amount.text = _amounts()
	_amount.visible = not done and not _amount.text.is_empty()

# Labels of single words flow together with pictures of the keys.
func _write(text: String) -> void:
	for part in _lines.get_children():
		_lines.remove_child(part)
		part.queue_free()
	var phase := 0.0
	for word: String in text.split(" ", false):
		var tail := ""
		var cap: Control
		for pair: String in ["[]", "<>"]:
			if word.begins_with(pair[0]) and pair[1] in word:
				var name := word.get_slice(pair[1], 0).substr(1)
				tail = word.get_slice(pair[1], 1)
				phase -= 0.22
				cap = KeyCap.new(name if pair == "<>" else _key_name(name), fposmod(phase, 1.0))
		if cap != null:
			_lines.add_child(cap)
			word = tail
		if not word.is_empty():
			var label := Frame.label(word, 16, Royal.BONE)
			label.size_flags_vertical = SIZE_SHRINK_CENTER
			_lines.add_child(label)

func _key_name(action: String) -> String:
	return OS.get_keycode_string(client.settings.key(action))

func _place_card() -> void:
	var wide: bool = client.panel == "inventory"
	_card.custom_minimum_size.x = WIDE_CARD if wide else CARD_WIDTH
	_card.reset_size()
	var place := CARD
	if wide:
		place = Vector2((size.x - WIDE_CARD) * 0.5, size.y - _card.size.y - 12.0)
	elif client.panel == "build":
		place.x = client.hud.panel_views.build.offset_right + 62.0
	var share := 1.0 - pow(1.0 - _slide, 3.0)
	if client.settings.values.reduce_motion:
		share = 1.0
	_card.position = place + (Vector2(0, 40) if wide else Vector2(-60, 0)) * (1.0 - share)
	_card.modulate.a = share
	client.hud.set_tip_top(CARD.y if not visible or wide else CARD.y + _card.size.y + 10.0)

func _draw() -> void:
	if _cheer > 0.0:
		var glow := 1.0 - _cheer / CHEER_SECONDS
		draw_style_box(Royal.flat(Color.TRANSPARENT, Color(DONE, 1.0 - glow), 2, Vector4.ZERO, 16), Rect2(_card.position, _card.size).grow(3.0 + 9.0 * glow))
		return
	var control := _control()
	if control != null:
		_frame_control(control)
	elif client.panel.is_empty():
		var target := _target()
		if not target.is_empty():
			_mark_place(target.place)

func _frame_control(control: Control) -> void:
	if control != _framed:
		_framed = control
		# The recipe may be further down the list.
		var above := control.get_parent()
		while above != null and not above is ScrollContainer:
			above = above.get_parent()
		if above != null:
			above.ensure_control_visible.call_deferred(control)
	if not control.is_visible_in_tree():
		return
	var box := control.get_global_rect()
	var beat := 0.5 + 0.5 * sin(_time * 5.0)
	draw_style_box(Royal.flat(Color(BRIGHT, 0.06 + 0.10 * beat), Color(BRIGHT, 0.65 + 0.35 * beat), 3, Vector4.ZERO, 14), box.grow(3.0 + 3.0 * beat))
	var tip := Vector2(box.position.x - 12.0 - 7.0 * beat, box.get_center().y)
	var way := Vector2.RIGHT
	if box.position.x < 70.0:
		tip.x = box.end.x + 12.0 + 7.0 * beat
		way = Vector2.LEFT
	elif box.size.x < 90.0 or control == client.inventory_view.crafting_tab:
		tip = Vector2(box.get_center().x, box.position.y - 12.0 - 7.0 * beat)
		way = Vector2.DOWN
	_draw_arrow(tip, way)

func _mark_place(place: Vector2) -> void:
	var camera: Camera3D = client.view.camera
	var ground: Vector3 = client.view.ground_at(place)
	var bounce := absf(sin(_time * 3.4))
	# Rings that grow over the ground.
	for wave in 2:
		var grown := fposmod(_time * 0.6 + wave * 0.5, 1.0)
		var ring := PackedVector2Array()
		for corner in 33:
			var out := Vector2.from_angle(TAU * corner / 32) * lerpf(0.25, 0.95, grown)
			ring.append(camera.unproject_position(ground + Vector3(out.x, 0.04, out.y)))
		draw_polyline(ring, Color(Royal.INK, (1.0 - grown) * 0.7), 7.0, true)
		draw_polyline(ring, Color(BRIGHT, 1.0 - grown * grown), 4.0, true)
	var at := camera.unproject_position(ground + Vector3.UP * 0.55) + Vector2.UP * (26.0 + 12.0 * bounce)
	var middle := size * 0.5
	var share := ((at - middle) / (middle - EDGE_GAP)).length()
	var far: float = client.player_position().distance_to(place)
	if share > 1.0:
		var way := (at - middle).normalized()
		at = middle + (at - middle) / share
		_draw_arrow(at + way * (16.0 + 6.0 * bounce), way)
	else:
		_draw_arrow(at, Vector2.DOWN)
	if far > 4.0:
		var line := at + Vector2(-60, -50)
		var caption := _t("%d м", "%d m") % roundi(far)
		draw_string_outline(Royal.FACE, line, caption, HORIZONTAL_ALIGNMENT_CENTER, 120, 16, 6, Royal.INK)
		draw_string(Royal.FACE, line, caption, HORIZONTAL_ALIGNMENT_CENTER, 120, 16, Royal.BONE)

## An arrow whose point is at the given place.
func _draw_arrow(tip: Vector2, way: Vector2) -> void:
	var side := way.orthogonal()
	var shape := PackedVector2Array([tip, tip - way * 23.0 + side * 21.0, tip - way * 18.0 + side * 8.0, tip - way * 41.0 + side * 8.0,
		tip - way * 41.0 - side * 8.0, tip - way * 18.0 - side * 8.0, tip - way * 23.0 - side * 21.0])
	draw_colored_polygon(shape, BRIGHT)
	shape.append(tip)
	draw_polyline(shape, Royal.INK, 3.0, true)

func _t(russian: String, english: String) -> String:
	return russian if _language == "ru" else english
