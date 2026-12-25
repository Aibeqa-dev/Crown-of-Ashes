extends Control
## The window where a hero spends skill points.

signal learned(skill: String)
signal forgotten
signal close_requested

const Royal = preload("res://art/royal/royal.gd")
const Heroes = preload("res://scripts/heroes.gd")
const Clans = preload("res://scripts/clans.gd")

var language := "ru"
var bindings := {}
var hero := {}
var heading: Label
var points_line: Label
var progress_bar: ProgressBar
var progress_line: Label
var forget_button: Button
var cards := {}

func setup(selected_language: String) -> void:
	name = "HeroPanel"
	language = selected_language
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 5
	theme = Royal.theme()
	var shade := ColorRect.new()
	shade.color = Color("12130fc8")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame_box := PanelContainer.new()
	frame_box.add_theme_stylebox_override("panel", Royal.card(Vector4(24, 16, 24, 16)))
	center.add_child(frame_box)
	var contents := _column(9)
	frame_box.add_child(contents)
	var header := _row(14)
	contents.add_child(header)
	heading = _label("", 26, Royal.BONE)
	heading.add_theme_font_override("font", Royal.FACE)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	points_line = _label("", 17, Royal.GOLD)
	header.add_child(points_line)
	var close := _button("×")
	close.name = "Close"
	close.custom_minimum_size = Vector2(40, 34)
	close.pressed.connect(close_requested.emit)
	header.add_child(close)
	progress_bar = ProgressBar.new()
	progress_bar.show_percentage = false
	progress_bar.custom_minimum_size = Vector2(0, 9)
	progress_bar.add_theme_stylebox_override("background", Royal.flat(Color("0e100e"), Royal.EDGE, 1))
	progress_bar.add_theme_stylebox_override("fill", Royal.flat(Color("cf9d43"), Color.TRANSPARENT, 0))
	contents.add_child(progress_bar)
	progress_line = _label("", 14, Royal.DIM)
	contents.add_child(progress_line)
	var branches := _row(14)
	contents.add_child(branches)
	for branch: String in Heroes.BRANCHES:
		branches.add_child(_branch(branch))
	var footer := _row(14)
	contents.add_child(footer)
	var note := _label(_t("Забыть умения можно бесплатно вне боя: очки вернутся.", "Skills can be forgotten for free outside combat, and the points return."), 14, Royal.DIM)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(note)
	forget_button = _button(_t("Забыть умения", "Forget skills"))
	forget_button.custom_minimum_size = Vector2(160, 34)
	forget_button.pressed.connect(forgotten.emit)
	footer.add_child(forget_button)
	hide()

func set_bindings(labels: Dictionary) -> void:
	bindings = labels
	refresh(hero)

func refresh(record: Dictionary) -> void:
	hero = record
	var level := Heroes.level(hero)
	var points := Heroes.points(hero)
	var progress := Heroes.progress(hero)
	heading.text = _t("%s · уровень %d", "%s · level %d") % [str(hero.get("name", _t("Герой", "Hero"))), level]
	points_line.text = _t("Очки умений: %d", "Skill points: %d") % points
	progress_bar.max_value = maxi(1, progress.y)
	progress_bar.value = progress.x if progress.y > 0 else 1
	var sources := _t("Опыт дают победы над варварами и дичью, рубка деревьев, добыча камня, урожай, стройка, находки и спасение пленных.",
		"Experience comes from beating barbarians and game, felling trees, breaking rocks, harvests, building, discoveries and rescues.")
	progress_line.text = (_t("Опыт %d из %d. ", "Experience %d of %d. ") % [progress.x, progress.y] if progress.y > 0
		else _t("Высший уровень. ", "Highest level. ")) + sources
	forget_button.disabled = hero.get("skills", {}).is_empty()
	for skill: String in cards:
		_refresh_card(skill, cards[skill])

func _refresh_card(skill: String, card: Dictionary) -> void:
	var record: Dictionary = Heroes.SKILLS[skill]
	var rank := Heroes.rank(hero, skill)
	var problem := Heroes.learn_problem(hero, skill)
	var active := Heroes.ACTIVE.has(skill)
	card.icon.modulate = Color.WHITE if rank > 0 or problem.is_empty() else Color(0.55, 0.55, 0.55)
	card.rank.text = "◆".repeat(rank) + "◇".repeat(int(record.ranks) - rank)
	var about := Heroes.about(skill, rank, language)
	if active:
		about += _t(". Клавиша %s, отдых %d с", ". Key %s, rest %d s") % [bindings.get(Heroes.ACTIVE[skill], "?"), int(record.cooldown)]
	elif rank > 0 and rank < int(record.ranks):
		about += _t(". Дальше: %s", ". Next: %s") % _amount(record, rank + 1)
	card.about.text = about
	var button: Button = card.button
	button.disabled = not problem.is_empty()
	if problem == "skill_learned":
		button.text = _t("Изучено", "Learned")
	elif problem == "skill_locked":
		button.text = _t("Нужно 2 очка в ветви", "Needs 2 points in the branch")
	else:
		button.text = _t("Изучить", "Learn") if rank == 0 else _t("Усилить", "Improve")

static func _amount(record: Dictionary, rank: int) -> String:
	var amount := float(record.gain) * rank
	return "%d" % roundi(amount) if amount >= 1.0 else "%d%%" % roundi(amount * 100.0)

func _branch(branch: String) -> Control:
	var look: Dictionary = Heroes.BRANCHES[branch]
	var stack := _column(8)
	stack.custom_minimum_size.x = 332
	var title := _label(str(Clans.text(look, "", language)), 19, look.color.lightened(0.4))
	title.add_theme_font_override("font", Royal.FACE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(title)
	for skill: String in Heroes.SKILLS:
		if Heroes.SKILLS[skill].branch == branch:
			stack.add_child(_card(skill, look.color))
	return stack

func _card(skill: String, tint: Color) -> Control:
	var plate := PanelContainer.new()
	plate.custom_minimum_size.y = 152
	plate.add_theme_stylebox_override("panel", Royal.flat(Royal.SURFACE, tint if Heroes.ACTIVE.has(skill) else Royal.EDGE, 1, Vector4(12, 10, 12, 10)))
	var stack := _column(6)
	plate.add_child(stack)
	var top := _row(12)
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(top)
	var icon := Royal.image("skill_" + skill, Vector2(60, 60))
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(icon)
	var words := _column(2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(words)
	var line := _row(6)
	words.add_child(line)
	var title := _label(Heroes.title(skill, language), 16, Royal.BONE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(title)
	var rank := _label("", 15, Royal.GOLD)
	line.add_child(rank)
	var about := _label("", 14, Royal.DIM)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(about)
	var button := _button("")
	button.custom_minimum_size.y = 32
	button.pressed.connect(func() -> void: learned.emit(skill))
	stack.add_child(button)
	cards[skill] = {"icon": icon, "rank": rank, "about": about, "button": button}
	return plate

func _button(caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	Royal.button(button, true)
	return button

func _label(value: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	return label

func _column(gap: int) -> VBoxContainer:
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", gap)
	return stack

func _row(gap: int) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", gap)
	return line

func _t(ru: String, en: String) -> String:
	return ru if language == "ru" else en
