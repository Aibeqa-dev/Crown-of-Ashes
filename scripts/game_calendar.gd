extends RefCounted

const DAY_SECONDS := 480.0
const PREVIOUS_DAY_SECONDS := 240.0
const MINUTES_PER_DAY := 1440
const START_MINUTE := 8 * 60 + 29
const SUNRISE_MINUTE := 6 * 60
const NIGHT_START_MINUTE := 20 * 60
const DAY_AIR_TEMPERATURE := 18.0
const NIGHT_AIR_TEMPERATURE := -8.0
const NIGHT_MINUTES := MINUTES_PER_DAY - NIGHT_START_MINUTE + SUNRISE_MINUTE
const WARMING_MINUTES := 8 * 60

static func minutes(elapsed: float) -> int:
	return floori(elapsed * MINUTES_PER_DAY / DAY_SECONDS) + START_MINUTE

static func daylight(elapsed: float) -> float:
	var phase := fposmod(elapsed, DAY_SECONDS) / DAY_SECONDS
	var start := float(START_MINUTE - SUNRISE_MINUTE) / MINUTES_PER_DAY
	return sin((phase + start) * TAU)

static func is_night(elapsed: float) -> bool:
	return _minutes_since_nightfall(elapsed) < NIGHT_MINUTES

static func air_temperature(elapsed: float) -> float:
	var minutes_since_nightfall := _minutes_since_nightfall(elapsed)
	if minutes_since_nightfall < NIGHT_MINUTES:
		return lerpf(DAY_AIR_TEMPERATURE, NIGHT_AIR_TEMPERATURE, minutes_since_nightfall / NIGHT_MINUTES)
	var warming := minf(1.0, (minutes_since_nightfall - NIGHT_MINUTES) / WARMING_MINUTES)
	return lerpf(NIGHT_AIR_TEMPERATURE, DAY_AIR_TEMPERATURE, warming)

static func _minutes_since_nightfall(elapsed: float) -> float:
	return fposmod(elapsed * MINUTES_PER_DAY / DAY_SECONDS + START_MINUTE - NIGHT_START_MINUTE, MINUTES_PER_DAY)
