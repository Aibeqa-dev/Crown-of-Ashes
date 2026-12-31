extends "res://tests/world_physics_smoke.gd"
## What the player sees when a building loses strength: the number, the bar, the fall, and the cases that must stay silent.

const Damage = preload("res://scripts/building_damage_3d.gd")
const Economy = preload("res://scripts/economy_catalog.gd")

var damage: Damage
var house := {}
var full := 0.0

func _run() -> void:
	await _start()
	_check(damage.count() == 0, "a whole building has no bar")
	_lose(4.0)
	_check(damage.count() == 1 and _text() == "%d / %d" % [full - 4.0, full], "a blow shows the strength that is left: " + _text())
	_check(_numbers() == ["−4"], "and how much it took: %s" % [_numbers()])
	_lose(4.0)
	_lose(4.0)
	_check(_numbers() == ["−4"], "blows that come together wait for one number")
	damage.advance(0.5, 19.2)
	_check(_numbers() == ["−4", "−8"], "which adds them up: %s" % [_numbers()])
	damage.advance(Damage.FLIGHT_SECONDS, 19.2)
	_check(_numbers().is_empty() and damage.count() == 1, "the numbers fly away, the bar stays")
	house.hp += 6.0
	_sync()
	_check(_text() == "%d / %d" % [full - 6.0, full] and _numbers().is_empty(), "a repair moves the bar without a number")
	damage.advance(Damage.SHOWN_SECONDS, 19.2)
	_check(damage.count() == 0, "the bar goes away after the fight")

	await _start()
	for index in 40:
		_lose(0.05)
	_check(_numbers().is_empty(), "fire takes a while to gather a number")
	damage.advance(Damage.TRICKLE_PAUSE, 19.2)
	_check(_numbers() == ["−2"], "fire does not pour numbers: %s" % [_numbers()])

	await _start()
	_lose(20.0)
	frame.buildings.erase("house")
	_sync()
	damage.advance(0.1, 19.2)
	_check(damage.count() == 1 and _text() == "Разрушено" and _numbers()[-1] == "−%d" % (full - 20.0), "a building that falls says so: %s %s" % [_text(), _numbers()])
	_sync()
	_check(damage.count() == 1, "for more than one snapshot")
	damage.advance(Damage.RUIN_SECONDS, 19.2)
	_check(damage.count() == 0, "and not forever")

	await _start()
	frame.buildings.erase("house")
	_sync()
	_check(damage.count() == 0, "a building that was taken down untouched is silent")

	await _start()
	_lose(20.0)
	frame.buildings.erase("house")
	damage.observe(frame, view._entities, Vector2(200.0, 0.0), 30.0)
	_check(damage.count() == 0, "a building left far behind has not fallen")
	house.hp = 10.0
	frame.buildings.house = house
	_sync()
	_check(damage.count() == 0, "and its old wounds are no news on the way back")

	await _start()
	frame.calendar_time = 481.0
	_lose(2.0)
	_check(damage.count() == 0, "the wear of a day is silent")
	frame.buildings.trap = {"type": "jaw_trap", "x": -3.0, "y": 0.0, "hp": 40.0, "progress": 100.0, "owner": "us"}
	_sync()
	frame.buildings.trap.merge({"hp": 1.0, "sprung": 1.0}, true)
	_sync()
	_check(damage.count() == 0, "a trap that has worked is silent")

	view.set_language("en")
	_lose(1.0)
	frame.buildings.erase("house")
	_sync()
	_check(_text() == "Destroyed", "English has its own words")
	view.quiet = true
	view._process(STEP)
	_check(not damage.visible, "nothing is drawn over the prologue")
	if _passed:
		print("BUILDING_DAMAGE_OK numbers, bar, repair, fire, fall, distance, wear, traps and language")
	quit(0 if _passed else 1)

func _start() -> void:
	await _open()
	damage = view._building_damage
	full = float(Economy.BUILDINGS.house.hit_points)
	house = {"type": "house", "x": 4.0, "y": 4.0, "hp": full, "progress": 100.0, "owner": "us"}
	frame.buildings = {"house": house}
	frame.calendar_time = 100.0
	_sync()
	_check(view._entities.has("buildings:house"), "the house stands")

func _lose(amount: float) -> void:
	house.hp -= amount
	_sync()
	damage.advance(0.01, 19.2)

func _text() -> String:
	return damage._marks.values()[0].value.text if damage.count() > 0 else ""

func _numbers() -> Array:
	return damage._numbers.map(func(number: Dictionary) -> String: return number.label.text)
