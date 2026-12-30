extends Control

signal selected(raid_id: String, perk: String)

const Rewards = preload("res://scripts/raid_rewards.gd")
const Items = preload("res://scripts/inventory_ui.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Records = preload("res://scripts/raid_record_book.gd")
const Royal = preload("res://art/royal/royal.gd")
const RARITIES_RU := ["Обычное", "Редкое", "Эпическое", "Легендарное"]
const RARITIES_EN := ["Common", "Rare", "Epic", "Legendary"]
const RARITY_TINT := [Color("c7bda5"), Color("81b8cf"), Color("be9ce0"), Color("edba63")]
const SCHOOL_BADGE := ["◈", "⚔", "◇"]

var _language := "ru"
var _box: VBoxContainer
var _toggle: Button
var _body: PanelContainer
var _cards: VBoxContainer
var _record := {}
var _report := {}
var _archive := Records.new()
var _showing_report := false
var _local_hero := ""

func setup(language: String) -> void:
	_language = language
	_archive.load_records()
	theme = Royal.theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	offset_left = -195.0
	offset_right = 195.0
	offset_top = 66.0
	z_index = 4
	_box = VBoxContainer.new()
	add_child(_box)
	_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_toggle = Button.new()
	_toggle.pressed.connect(_open_details)
	_box.add_child(_toggle)
	_body = PanelContainer.new()
	_body.add_theme_stylebox_override("panel", Royal.card(Vector4(18, 14, 18, 14)))
	_box.add_child(_body)
	_cards = VBoxContainer.new()
	_cards.add_theme_constant_override("separation", 6)
	_body.add_child(_cards)
	hide()

func refresh(record: Dictionary, own_id: String, report := {}) -> void:
	if _record == record and _report == report and _local_hero == own_id:
		return
	var new_report: bool = not report.is_empty() and (_report.get("id") != report.id or _report.get("world") != report.world)
	var new_reward: bool = not record.is_empty() and _record.get("raid") != record.raid
	_local_hero = own_id
	_record = record.duplicate(true)
	_report = report.duplicate(true)
	if new_report:
		_archive.observe(report)
		_showing_report = true
		_body.show()
	elif new_reward and not _showing_report:
		_body.show()
	elif record.is_empty() and not _showing_report:
		_body.hide()
	visible = not record.is_empty() or not report.is_empty() or _archive.has_records()
	_rebuild()

func _open_details() -> void:
	_body.visible = not _body.visible
	if _body.visible:
		_showing_report = not _report.is_empty() or _record.is_empty()
		_rebuild()

func _rebuild() -> void:
	_toggle.text = _tr("Оборона · итоги и награды", "Defense · results and rewards") if not _report.is_empty() \
		else _tr("Награда за волну %d", "Wave %d reward") % int(_record.get("wave", 0)) if not _record.is_empty() \
		else _tr("Рекорды обороны", "Defense records")
	for node: Node in _cards.get_children():
		_cards.remove_child(node)
		node.queue_free()
	if _showing_report or _record.is_empty():
		_build_report()
	else:
		_build_rewards()

func _build_rewards() -> void:
	var record := _record
	var own_id := _local_hero
	var summary := Label.new()
	summary.text = _tr("Выбери улучшение", "Choose an upgrade")
	if int(record.needed) > 1:
		summary.text += _tr(" · нужно голосов %d", " · %d votes needed") % int(record.needed)
	_cards.add_child(summary)
	var vote: String = record.get("votes", {}).get(own_id, "")
	for card: Dictionary in record.choices:
		var perk := str(card.id)
		var rarity := int(card.rarity)
		var values := RARITIES_RU if _language == "ru" else RARITIES_EN
		var index := Rewards.SCHOOLS.find(Rewards.CARDS[perk][0])
		var count := "%d%s" % [int(card.amount), "" if perk in Rewards.SIMPLE else "%"]
		var tallies: int = record.get("votes", {}).values().count(perk)
		var button := Button.new()
		button.text = "%s  %s  +%s\n%s%s" % [SCHOOL_BADGE[index], Rewards.label(perk, _language), count,
			values[rarity], "  ·  %d/%d" % [tallies, int(record.needed)] if int(record.needed) > 1 else ""]
		button.tooltip_text = _tr("Ваш голос", "Your vote") if vote == perk else ""
		button.add_theme_color_override("font_color", RARITY_TINT[rarity])
		button.custom_minimum_size.y = 52.0
		var raid_id := str(record.raid)
		button.pressed.connect(func() -> void: selected.emit(raid_id, perk))
		_cards.add_child(button)

func _build_report() -> void:
	var report := _report
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 305.0 if not report.is_empty() else 112.0
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_cards.add_child(scroll)
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(lines)
	if not report.is_empty():
		var heading := _tr("Волна %d · оборона удалась", "Wave %d · Defended") if report.victory \
			else _tr("Волна %d · поселение не удержано", "Wave %d · Defense failed")
		_line(lines, heading % int(report.wave))
		_line(lines, _tr("Время %d с · варвары %d из %d", "%d s · Raiders %d of %d") % [
			roundi(float(report.duration)), int(report.kills), int(report.force)])
		_line(lines, _tr("Вожаки %d · осадные машины %d", "Bosses %d · Siege engines %d") % [int(report.bosses), int(report.engines)])
		_line(lines, _tr("Защитники · выбыли %d · погибли %d", "Defenders · downed %d · lost %d") % [int(report.downed), int(report.lost)])
		_line(lines, _tr("Здания · повреждено %d · разрушено %d", "Buildings damaged %d · destroyed %d") % [
			int(report.damaged), int(report.destroyed)])
		var damage: Dictionary = report.damage
		_line(lines, _tr("Урон · герой %d · защитники %d", "Damage · Hero %d · Defenders %d") % [
			roundi(float(damage.get("hero", 0.0))), roundi(float(damage.get("guard", 0.0)))])
		_line(lines, _tr("Урон · баллисты %d · ловушки %d", "Damage · Ballistas %d · Traps %d") % [
			roundi(float(damage.get("ballista", 0.0))), roundi(float(damage.get("trap", 0.0)))])
		_line(lines, _tr("Опыт поселения +%d", "Settlement experience +%d") % int(report.experience))
		_line(lines, _tr("Добыча · %s", "Loot dropped · %s") % _materials(report.loot))
		_line(lines, _tr("Восстановление · %s", "Estimated repairs · %s") % _materials(report.repair))
		if report.get("partial", false):
			_line(lines, _tr("Для этого сохранения учтена часть боя.", "This save contains a partial battle report."))
		for device: Dictionary in report.devices:
			var design: Resource = Economy.BUILDINGS.get(device.kind)
			var title := _tr("Котёл", "Cauldron") if device.kind == "oil_cauldron" else str(device.kind)
			if design != null:
				title = design.name_ru if _language == "ru" else design.name_en
			if device.has("x"):
				title += " (%d, %d)" % [int(device.x), int(device.y)]
			_line(lines, _tr("%s · срабатывания %d · урон %d · цели %d", "%s · Uses %d · Damage %d · Kills %d") % [
				title, int(device.uses), roundi(float(device.damage)), int(device.kills)])
		var extra: int = int(report.get("device_count", 0)) - report.devices.size()
		if extra > 0:
			_line(lines, _tr("Ещё %d сооружений учтено в общей статистике.", "%d more devices are included in the totals.") % extra)
	var records := _archive.totals()
	_line(lines, _tr("Рекорды прохождений", "Campaign records"))
	_line(lines, _tr("Волна %d · дней %d · убито %d", "Wave %d · Days %d · Kills %d") % [records.wave, records.days, records.kills])
	_line(lines, _tr("Лучший бой · врагов %d · вожаков %d", "Battle records · Enemies %d · Bosses %d") % [records.best_kills, records.best_bosses])
	var next := Button.new()
	next.text = _tr("К выбору награды", "Choose a reward") if not _record.is_empty() else _tr("Продолжить", "Continue")
	next.pressed.connect(func() -> void:
		_showing_report = false
		if _record.is_empty():
			_body.hide()
		else:
			_rebuild())
	_cards.add_child(next)

func _line(parent: VBoxContainer, message: String) -> void:
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)

func _materials(items: Dictionary) -> String:
	var values := PackedStringArray()
	for item: String in items:
		values.append("%s × %d" % [Items.item_name(item, _language), int(items[item])])
	return _tr("нет", "none") if values.is_empty() else ", ".join(values)

func _tr(ru: String, en: String) -> String:
	return ru if _language == "ru" else en
