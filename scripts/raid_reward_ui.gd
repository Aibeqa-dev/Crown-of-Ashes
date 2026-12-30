extends Control

signal selected(raid_id: String, perk: String)

const Rewards = preload("res://scripts/raid_rewards.gd")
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

func setup(language: String) -> void:
	_language = language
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
	_toggle.pressed.connect(func() -> void: _body.visible = not _body.visible)
	_box.add_child(_toggle)
	_body = PanelContainer.new()
	_body.add_theme_stylebox_override("panel", Royal.card(Vector4(18, 14, 18, 14)))
	_box.add_child(_body)
	_cards = VBoxContainer.new()
	_cards.add_theme_constant_override("separation", 6)
	_body.add_child(_cards)
	hide()

func refresh(record: Dictionary, own_id: String) -> void:
	if record.is_empty():
		_record.clear()
		hide()
		return
	if _record == record:
		return
	var new_raid: bool = _record.get("raid") != record.raid
	_record = record.duplicate(true)
	visible = true
	_toggle.text = _tr("Награда за волну %d", "Wave %d reward") % int(record.wave)
	if new_raid:
		_body.show()
	for node: Node in _cards.get_children():
		_cards.remove_child(node)
		node.queue_free()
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

func _tr(ru: String, en: String) -> String:
	return ru if _language == "ru" else en
