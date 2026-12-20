extends RefCounted

const DAY_SECONDS := 480.0
const PREVIOUS_DAY_SECONDS := 240.0
const MINUTES_PER_DAY := 1440
const START_MINUTE := 8 * 60 + 29
const SUNRISE_MINUTE := 6 * 60

static func minutes(elapsed: float) -> int:
	return floori(elapsed * MINUTES_PER_DAY / DAY_SECONDS) + START_MINUTE

static func daylight(elapsed: float) -> float:
	var phase := fposmod(elapsed, DAY_SECONDS) / DAY_SECONDS
	var start := float(START_MINUTE - SUNRISE_MINUTE) / MINUTES_PER_DAY
	return sin((phase + start) * TAU)
