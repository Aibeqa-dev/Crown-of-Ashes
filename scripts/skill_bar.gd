extends HBoxContainer
## The active skills a hero has learned, with their keys and the time until they are ready again.

const Royal = preload("res://art/royal/royal.gd")
const Heroes = preload("res://scripts/heroes.gd")
const RADIUS := 12

class Slot extends Control:
	var skill := ""
	var shortcut := ""
	var left := 0.0
	var flash := 0.0
	var tired := false

	func _draw() -> void:
		var box := Rect2(Vector2.ZERO, size)
		draw_texture_rect(Royal.icon("skill_" + skill), box, false, Color(0.62, 0.62, 0.62) if tired else Color.WHITE)
		if left > 0.0:
			var share := clampf(left / float(Heroes.SKILLS[skill].cooldown), 0.0, 1.0)
			var shade := Royal.flat(Color("0d0a09c4"), Color.TRANSPARENT, 0, Vector4.ZERO, RADIUS)
			var upper := maxi(0, roundi(RADIUS - size.y * (1.0 - share)))
			shade.corner_radius_top_left = upper
			shade.corner_radius_top_right = upper
			draw_style_box(shade, Rect2(0.0, size.y * (1.0 - share), size.x, size.y * share))
			_caption(str(ceili(left)), Vector2(0.0, size.y * 0.5 + 8.0), 22, Royal.BONE)
		elif flash > 0.0:
			draw_style_box(Royal.flat(Color(1.0, 0.93, 0.72, flash * 0.6), Color.TRANSPARENT, 0, Vector4.ZERO, RADIUS), box)
		draw_style_box(Royal.flat(Color.TRANSPARENT, Royal.GOLD if left <= 0.0 and not tired else Royal.EDGE, 2, Vector4.ZERO, RADIUS), box)
		var key := get_theme_default_font().get_string_size(shortcut, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var chip := maxf(18.0, key + 10.0)
		draw_style_box(Royal.flat(Color("1b1715f0"), Color("c39f6985"), 1, Vector4.ZERO, Royal.CHIP_RADIUS), Rect2((size.x - chip) * 0.5, size.y - 12.0, chip, 18.0))
		_caption(shortcut, Vector2(0.0, size.y + 1.5), 12, Royal.GOLD)

	func _caption(text: String, at: Vector2, font_size: int, tint: Color) -> void:
		draw_string(get_theme_default_font(), at, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, tint)

var slots: Dictionary[String, Slot] = {}

func setup() -> void:
	name = "SkillBar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 8)
	for skill: String in Heroes.ACTIVE:
		var slot := Slot.new()
		slot.skill = skill
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.custom_minimum_size = Vector2(56, 56)
		slot.hide()
		add_child(slot)
		slots[skill] = slot

func refresh(hero: Dictionary, ready: Dictionary, now: float, bindings: Dictionary) -> void:
	for skill: String in slots:
		var slot := slots[skill]
		slot.visible = Heroes.rank(hero, skill) > 0
		slot.shortcut = str(bindings.get(Heroes.ACTIVE[skill], ""))
		slot.tired = float(hero.get("stamina", 100.0)) < float(Heroes.SKILLS[skill].stamina)
		slot.left = maxf(0.0, float(ready.get(skill, 0.0)) - now)
		slot.queue_redraw()

func _process(delta: float) -> void:
	for slot: Slot in slots.values():
		if slot.left > 0.0:
			slot.left = maxf(0.0, slot.left - delta)
			slot.flash = 1.0 if slot.left == 0.0 else 0.0
			slot.queue_redraw()
		elif slot.flash > 0.0:
			slot.flash = maxf(0.0, slot.flash - delta * 2.5)
			slot.queue_redraw()
