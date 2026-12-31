extends RefCounted
## What the menu tells about a saved world: the day, the season, the wave and when it was last played.
## A large world takes a while to read, so a worker thread does it and what was read is kept until the file changes.

signal ready

const Saves = preload("res://scripts/save_system.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const MONTHS := [
	["января", "Jan"], ["февраля", "Feb"], ["марта", "Mar"], ["апреля", "Apr"], ["мая", "May"], ["июня", "Jun"],
	["июля", "Jul"], ["августа", "Aug"], ["сентября", "Sep"], ["октября", "Oct"], ["ноября", "Nov"], ["декабря", "Dec"],
]

## Path of a world to what was read and the time of the file that it was read from.
var _known := {}
var _job := -1
var _waiting: Array[String] = []

## Unix time of the last save, 0 without a file.
static func saved_at(path: String) -> int:
	for candidate: String in [path, path + ".bak"]:
		if FileAccess.file_exists(candidate):
			return FileAccess.get_modified_time(candidate)
	return 0

## Empty until the world has been read. `ready` tells when to ask again.
func about(path: String) -> Dictionary:
	var known: Dictionary = _known.get(path, {})
	if known.get("saved_at", -1) == saved_at(path):
		return known.facts
	if path not in _waiting:
		_waiting.append(path)
		_read_next()
	return {}

## The worker keeps this object, so the last job has to end before the menu goes away.
func finish() -> void:
	_waiting.clear()
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1

func _read_next() -> void:
	if _job >= 0 or _waiting.is_empty():
		return
	var path := _waiting[0]
	_job = WorkerThreadPool.add_task(func() -> void:
		_keep.call_deferred(path, saved_at(path), read(path)), false, "Read a world for the menu")

func _keep(path: String, time: int, facts: Dictionary) -> void:
	if _job < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_job)
	_job = -1
	_waiting.erase(path)
	_known[path] = {"saved_at": time, "facts": facts}
	ready.emit()
	_read_next()

static func read(path: String) -> Dictionary:
	var world: Dictionary = Saves.load_world(path).get("data", {})
	return facts_of(world) if not world.is_empty() else {}

static func facts_of(world: Dictionary) -> Dictionary:
	# Worlds from before the calendar counted shorter days. The game converts them when it opens them.
	if int(world.get("version", 0)) < Saves.CALENDAR_VERSION:
		return {}
	var time := float(world.get("clock", 0.0)) + float(world.get("calendar_offset", 0.0))
	var raid: Variant = world.get("first_raid")
	var over: Variant = world.get("game_over")
	return {
		"day": floori(float(Calendar.minutes(time)) / Calendar.MINUTES_PER_DAY) + 1,
		"season": Calendar.season(time),
		"wave": int(raid.get("wave", 1)) if raid is Dictionary and not raid.is_empty() else 0,
		"over": over is Dictionary and not over.is_empty(),
		"won": world.get("victory") is Dictionary,
	}

## "Сегодня, 18:40", "Вчера, 23:15", "28 декабря". `now` and `time` are Unix seconds, `shift` is the local time in minutes from UTC.
static func when(time: int, now: int, shift: int, russian: bool) -> String:
	if time <= 0:
		return ""
	var then := Time.get_datetime_dict_from_unix_time(time + shift * 60)
	var days := floori((now + shift * 60) / 86400.0) - floori((time + shift * 60) / 86400.0)
	if days in [0, 1]:
		var day: Array = [["Сегодня", "Today"], ["Вчера", "Yesterday"]][days]
		return "%s, %02d:%02d" % [day[0 if russian else 1], then.hour, then.minute]
	var month: String = MONTHS[then.month - 1][0 if russian else 1]
	var text := "%d %s" % [then.day, month] if russian else "%s %d" % [month, then.day]
	if Time.get_datetime_dict_from_unix_time(now + shift * 60).year != then.year:
		text += " %d" % then.year
	return text
