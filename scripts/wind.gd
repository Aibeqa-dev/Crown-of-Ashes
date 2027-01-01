extends RefCounted
## The wind over the whole world: a direction, a strength from 0 to 1, gusts and lulls.
## The server and every client work it out from the world seed and the clock, so it is neither sent nor saved.

const Calendar = preload("res://scripts/game_calendar.gd")

## Weaker wind than this only moves leaves and smoke. Nobody walks slower in it.
const FELT := 0.45
## From this strength people shield their faces.
const HARSH := 0.6
## A felled tree falls with wind of this steady strength. In a calmer air it falls away from the axe.
const LEANS := 0.15
## What a full storm leaves of the pace of someone who walks straight into it, and what it adds with the wind behind.
const AGAINST := 0.45
const ALONG := 0.10
## The long blizzard blows less hard than a short one, or it would fell a whole forest.
const BLACK_GALE := 0.5
const GUST_SECONDS := 5.0
const SPELL_SECONDS := 70.0

## Where the air moves to, as long as the wind is strong. Map axes.
static func at(elapsed: float, world_seed: int) -> Vector2:
	return Vector2.from_angle(heading(elapsed, world_seed)) * strength(elapsed, world_seed)

## The wind comes from another side every day and veers a little between its spells.
static func heading(elapsed: float, world_seed: int) -> float:
	var day := elapsed / Calendar.DAY_SECONDS
	var today := floori(day)
	var from := _roll([world_seed, today - 1, "heading"]) * TAU
	var to := _roll([world_seed, today, "heading"]) * TAU
	var turned := lerp_angle(from, to, smoothstep(0.0, 0.12, day - today))
	return turned + 0.7 * (_noise(elapsed / SPELL_SECONDS, world_seed, "veer") - 0.5)

static func strength(elapsed: float, world_seed: int) -> float:
	var gust := _noise(elapsed / GUST_SECONDS, world_seed, "gust")
	return clampf(_base(elapsed, world_seed) * (0.72 + 0.56 * gust), 0.0, 1.0)

## The wind without its gusts. It decides where a felled tree falls and is what the screen shows,
## so the arrow does not come and go while somebody chops.
static func steady(elapsed: float, world_seed: int) -> Vector2:
	return Vector2.from_angle(heading(elapsed, world_seed)) * _base(elapsed, world_seed)

static func leans(steady_wind: Vector2) -> bool:
	return steady_wind.length() >= LEANS

static func _base(elapsed: float, world_seed: int) -> float:
	# Most of the time there is hardly any wind. Fresh spells come now and then.
	var spell := _noise(elapsed / SPELL_SECONDS, world_seed, "spell")
	return lerpf(0.05 + 0.42 * spell * spell, 0.86, storm(elapsed, world_seed))

## Strength of a thunderstorm or a blizzard, from 0 to 1. It builds up and dies down slowly.
static func storm(elapsed: float, world_seed: int) -> float:
	var phase := Calendar.weather_phase(elapsed, world_seed)
	var daily := smoothstep(Calendar.STORM.x - 14.0, Calendar.STORM.x + 6.0, phase) \
		* (1.0 - smoothstep(Calendar.STORM.y - 4.0, Calendar.STORM.y + 22.0, phase))
	return maxf(daily, BLACK_GALE * Calendar.black(elapsed))

## Share of the usual pace for a step in this direction.
static func pace(direction: Vector2, wind: Vector2) -> float:
	var push := wind.length()
	if push <= FELT or direction == Vector2.ZERO:
		return 1.0
	var along := direction.normalized().dot(wind / push)
	return 1.0 + smoothstep(FELT, 1.0, push) * along * (ALONG if along > 0.0 else AGAINST)

## Moments of the lightning flashes in a thunderstorm: the number of the flash and the seconds since it began.
static func flash(elapsed: float, world_seed: int) -> Vector2:
	var day := floori(elapsed / Calendar.DAY_SECONDS)
	var phase := Calendar.weather_phase(elapsed, world_seed)
	var index := floori((phase - Calendar.STORM.x) / 11.0)
	return Vector2(day * 10 + index, phase - Calendar.STORM.x - 1.0 - index * 11.0 - posmod(hash([day, world_seed, index]), 4))

static func _noise(place: float, world_seed: int, kind: String) -> float:
	var step := floori(place)
	return lerpf(_roll([world_seed, step, kind]), _roll([world_seed, step + 1, kind]), smoothstep(0.0, 1.0, place - step))

static func _roll(key: Array) -> float:
	return float(posmod(hash(key), 4096)) / 4095.0
