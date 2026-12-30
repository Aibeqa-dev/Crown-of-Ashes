extends RefCounted
## Total headcount and combat scaling. The raid runtime decides how many may fight at once.

const SOLO_HEADCOUNT := [
	Vector2i(1, 4), Vector2i(5, 10), Vector2i(10, 20),
	Vector2i(20, 40), Vector2i(30, 65), Vector2i(50, 120), Vector2i(100, 250),
]
const STEADY_HEALTH_GROWTH := 0.06
const STEADY_DAMAGE_GROWTH := 0.04
const EARLY_WAVES := 10
const LATE_HEALTH_GROWTH := 0.12
const LATE_DAMAGE_GROWTH := 0.08
const LATE_GROWTH_PERIOD := 10.0

static func headcount(wave: int, heroes: int) -> int:
	var count := maxi(1, wave)
	var left: Vector2i = SOLO_HEADCOUNT[0]
	for step in range(1, SOLO_HEADCOUNT.size()):
		var right: Vector2i = SOLO_HEADCOUNT[step]
		if count <= right.x or step == SOLO_HEADCOUNT.size() - 1:
			var fraction := (float(count) - left.x) / (right.x - left.x)
			# Leave headroom for adding machine crews and for writing integer counters to the save.
			var per_hero := floorf(lerpf(left.y, right.y, fraction))
			return floori(minf(1.0e12, per_hero * maxi(1, heroes)))
		left = right
	return left.y * maxi(1, heroes)

static func health_multiplier(wave: int) -> float:
	return _multiplier(wave, STEADY_HEALTH_GROWTH, LATE_HEALTH_GROWTH)

static func damage_multiplier(wave: int) -> float:
	return _multiplier(wave, STEADY_DAMAGE_GROWTH, LATE_DAMAGE_GROWTH)

static func _multiplier(wave: int, early_rate: float, late_rate: float) -> float:
	var early := clampi(wave, 1, EARLY_WAVES) - 1
	var late := maxf(0.0, float(wave) - EARLY_WAVES)
	return 1.0 + early_rate * early + late_rate * log(1.0 + late / LATE_GROWTH_PERIOD)
