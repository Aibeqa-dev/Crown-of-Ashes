extends RefCounted

const COUNT := 4
const NAMES_RU := ["Без команды", "Красная команда", "Синяя команда", "Зелёная команда", "Золотая команда"]
const NAMES_EN := ["No team", "Red team", "Blue team", "Green team", "Gold team"]
const COLORS := [Color("9be0db"), Color("ff9d92"), Color("91c6ff"), Color("aee781"), Color("f5d07e")]

static func valid_id(id: int) -> int:
	return id if id >= 1 and id <= COUNT else 0

static func allied(first: Dictionary, second: Dictionary) -> bool:
	var team := valid_id(int(first.get("team", 0)))
	return team > 0 and team == int(second.get("team", 0))

static func settlement_owner(player_id: String, team: int) -> String:
	return "team_%d" % team if valid_id(team) > 0 else player_id

static func title(id: int, language: String) -> String:
	return (NAMES_RU if language == "ru" else NAMES_EN)[valid_id(id)]

static func tint(id: int) -> Color:
	return COLORS[valid_id(id)]
