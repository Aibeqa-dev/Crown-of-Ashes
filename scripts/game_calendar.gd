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
## The year starts in spring. Seasons turn in the morning, when the weather of a new day begins.
const SEASONS := ["spring", "summer", "autumn", "winter"]
const SEASON_DAYS := 2
const YEAR_DAYS := SEASON_DAYS * 4
const SEASON_SECONDS := DAY_SECONDS * SEASON_DAYS
const YEAR_SECONDS := DAY_SECONDS * YEAR_DAYS
## Air by day and at the end of the night.
const SEASON_AIR := {
	"spring": Vector2(DAY_AIR_TEMPERATURE, NIGHT_AIR_TEMPERATURE), "summer": Vector2(25.0, 9.0),
	"autumn": Vector2(12.0, -8.0), "winter": Vector2(-6.0, -20.0),
}
const SEASON_TURN := 90.0
## Snow between two snowfalls in winter, and what the wind leaves of it by the morning.
const SETTLED_SNOW := 0.6
const SWEPT_SNOW := 0.35
const STORM := Vector2(129.0, 178.0)
## The black winter: the whole second winter of a game is one blizzard. Seconds of the season in which it rises and in which it settles.
const BLACK_YEAR := 1
const BLACK_RISE := Vector2(15.0, 80.0)
const BLACK_FALL := Vector2(SEASON_SECONDS - 110.0, SEASON_SECONDS - 40.0)
## It is much colder then.
const BLACK_FROST := 10.0

static func minutes(elapsed: float) -> int:
	return floori(elapsed * MINUTES_PER_DAY / DAY_SECONDS) + START_MINUTE

static func daylight(elapsed: float) -> float:
	var phase := fposmod(elapsed, DAY_SECONDS) / DAY_SECONDS
	var start := float(START_MINUTE - SUNRISE_MINUTE) / MINUTES_PER_DAY
	return sin((phase + start) * TAU)

static func is_night(elapsed: float) -> bool:
	return _minutes_since_nightfall(elapsed) < NIGHT_MINUTES

static func season_index(elapsed: float) -> int:
	return floori(fposmod(elapsed, YEAR_SECONDS) / SEASON_SECONDS) % SEASONS.size()

static func season(elapsed: float) -> String:
	return SEASONS[season_index(elapsed)]

static func is_winter(elapsed: float) -> bool:
	return season(elapsed) == "winter"

## Full years since the world began.
static func year(elapsed: float) -> int:
	return maxi(0, floori(elapsed / YEAR_SECONDS))

## Seconds until the next winter, zero while it lasts.
static func until_winter(elapsed: float) -> float:
	return maxf(0.0, YEAR_SECONDS - SEASON_SECONDS - fposmod(elapsed, YEAR_SECONDS))

## Seconds until this season gives way to the next one.
static func season_left(elapsed: float) -> float:
	return SEASON_SECONDS - fposmod(elapsed, SEASON_SECONDS)

static func air_temperature(elapsed: float) -> float:
	var index := season_index(elapsed)
	var air: Vector2 = SEASON_AIR[SEASONS[index]]
	if elapsed >= SEASON_SECONDS:
		air = SEASON_AIR[SEASONS[posmod(index - 1, SEASONS.size())]].lerp(air, smoothstep(0.0, SEASON_TURN, fposmod(elapsed, SEASON_SECONDS)))
	var minutes_since_nightfall := _minutes_since_nightfall(elapsed)
	if minutes_since_nightfall < NIGHT_MINUTES:
		return lerpf(air.x, air.y, minutes_since_nightfall / NIGHT_MINUTES) - BLACK_FROST * black(elapsed)
	var warming := minf(1.0, (minutes_since_nightfall - NIGHT_MINUTES) / WARMING_MINUTES)
	return lerpf(air.y, air.x, warming) - BLACK_FROST * black(elapsed)

## Whether this is the winter with the long blizzard.
static func is_black_winter(elapsed: float) -> bool:
	return year(elapsed) == BLACK_YEAR and is_winter(elapsed)

## Strength of the long blizzard, from 0 to 1.
static func black(elapsed: float) -> float:
	if not is_black_winter(elapsed):
		return 0.0
	var second := fposmod(elapsed, SEASON_SECONDS)
	return smoothstep(BLACK_RISE.x, BLACK_RISE.y, second) * (1.0 - smoothstep(BLACK_FALL.x, BLACK_FALL.y, second))

## Whether the long blizzard rages now. The rules go by this, the picture by its strength.
static func is_black(elapsed: float) -> bool:
	return black(elapsed) >= 0.5

## Seconds of the long blizzard between two moments.
static func black_seconds(from: float, to: float) -> float:
	var winter := BLACK_YEAR * YEAR_SECONDS + YEAR_SECONDS - SEASON_SECONDS
	return maxf(0.0, minf(to, winter + (BLACK_FALL.x + BLACK_FALL.y) * 0.5) - maxf(from, winter + (BLACK_RISE.x + BLACK_RISE.y) * 0.5))

## Every day the weather starts a little earlier or later.
static func weather_shift(day: int, world_seed: int) -> float:
	return float(posmod(hash([world_seed, day]), 31))

## Second of the day by which the weather goes.
static func weather_phase(elapsed: float, world_seed: int) -> float:
	return fposmod(elapsed, DAY_SECONDS) - weather_shift(floori(elapsed / DAY_SECONDS), world_seed)

## Outside winter, only daytime rain and storms bring precipitation.
static func weather(elapsed: float, world_seed: int) -> String:
	if is_black(elapsed):
		return "blizzard"
	var phase := weather_phase(elapsed, world_seed)
	var now := season(elapsed)
	var storm := phase >= STORM.x and phase < STORM.y
	if phase >= 73.0 and phase < 210.0:
		if now == "winter":
			return "blizzard" if storm else "snow"
		return "storm" if storm else "rain"
	return "snow" if now == "winter" and phase >= 300.0 and phase < 392.0 else "clear"

## Seconds of blizzard between two moments.
static func blizzard_seconds(from: float, to: float, world_seed: int) -> float:
	var total := black_seconds(from, to)
	for day in range(floori(from / DAY_SECONDS), ceili(to / DAY_SECONDS)):
		var morning := day * DAY_SECONDS
		# The daily blizzards of the black winter are a part of the long one.
		if is_winter(morning) and not is_black_winter(morning):
			var start := morning + weather_shift(day, world_seed)
			total += maxf(0.0, minf(to, start + STORM.y) - maxf(from, start + STORM.x))
	return total

## Snow lying on the ground, from 0 to 1.
static func snow_cover(elapsed: float, world_seed: int) -> float:
	if not is_winter(elapsed):
		return 0.0
	var phase := weather_phase(elapsed, world_seed)
	var night := smoothstep(300.0, 345.0, phase) * (1.0 - smoothstep(392.0, 443.0, phase))
	# In winter the snow stays. It is lowest in the morning, when the wind moves the drifts to other places.
	var second := fposmod(elapsed, DAY_SECONDS)
	var day := floori(fposmod(elapsed, SEASON_SECONDS) / DAY_SECONDS)
	var cover := lerpf(0.0 if day == 0 else SWEPT_SNOW, SETTLED_SNOW, smoothstep(0.0, 45.0, second))
	cover = lerpf(cover, 1.0, maxf(night, blizzard(elapsed, world_seed)))
	return lerpf(cover, 0.0 if day == SEASON_DAYS - 1 else SWEPT_SNOW, smoothstep(445.0, 478.0, second))

## Thickness of the ice on rivers and lakes, from 0 to 1. It grows on the first winter morning and melts before spring.
static func ice(elapsed: float) -> float:
	if not is_winter(elapsed):
		return 0.0
	var second := fposmod(elapsed, SEASON_SECONDS)
	return smoothstep(10.0, 110.0, second) * (1.0 - smoothstep(SEASON_SECONDS - 75.0, SEASON_SECONDS - 5.0, second))

## Strength of the blizzard, from 0 to 1. It builds up and dies down slowly.
static func blizzard(elapsed: float, world_seed: int) -> float:
	if not is_winter(elapsed):
		return 0.0
	var phase := weather_phase(elapsed, world_seed)
	return maxf(black(elapsed), smoothstep(STORM.x - 14.0, STORM.x + 10.0, phase) * (1.0 - smoothstep(STORM.y, STORM.y + 40.0, phase)))

## How far the leaves have turned, from 0 to 1. The new ones come during the first spring day.
static func autumn_tint(elapsed: float) -> float:
	var second := fposmod(elapsed, SEASON_SECONDS)
	match season(elapsed):
		"spring":
			return 0.0 if elapsed < SEASON_SECONDS else 1.0 - smoothstep(0.0, DAY_SECONDS * 0.6, second)
		"summer":
			return 0.0
		"autumn":
			return smoothstep(0.0, DAY_SECONDS * 0.8, second)
	return 1.0

## Share of the leaves that have fallen, from 0 to 1.
static func bareness(elapsed: float) -> float:
	var second := fposmod(elapsed, SEASON_SECONDS)
	match season(elapsed):
		"autumn":
			return 0.6 * smoothstep(DAY_SECONDS, SEASON_SECONDS, second)
		"winter":
			return lerpf(0.6, 1.0, smoothstep(0.0, 120.0, second))
		"spring":
			return 0.0 if elapsed < SEASON_SECONDS else 1.0 - smoothstep(0.0, DAY_SECONDS * 0.6, second)
	return 0.0

static func _minutes_since_nightfall(elapsed: float) -> float:
	return fposmod(elapsed * MINUTES_PER_DAY / DAY_SECONDS + START_MINUTE - NIGHT_START_MINUTE, MINUTES_PER_DAY)
