extends RefCounted
## Turns uneven position updates into walking at a steady pace.
## Residents move on the server four times a second and stop at every cell, so replaying
## each update as it arrives shows a dash followed by a pause. The trail stays slightly
## behind the server, visits the same points and spreads that movement over time.

const WINDOW := 1.0
const MIN_WINDOW := 0.25
const CATCH_UP := 1.5
const PACE_RATE := 6.0
const MAX_PACE := 7.0
const SURGE_PACE := 13.0
const SURGE_SECONDS := 0.45
const FINISH_PACE := 1.1
const QUIET_SECONDS := 0.36
const LEAD_RATE := 22.0
const LEAD_STILL := 0.12

var pace := 0.0
var direction := Vector2.ZERO

var _points: Array[Vector2] = []
var _end := Vector2.ZERO
var _length := 0.0
var _samples: Array[Vector2] = []
var _clock := 0.0
var _started := 0.0
var _surge := 0.0
var _led := false
var _lead := Vector2.ZERO

## From now on the actor keeps to this point and does not replay the snapshots.
func lead(point: Vector2) -> void:
	_led = true
	_lead = point

func reset(at: Vector2) -> void:
	_lead = at
	_points.clear()
	_samples.clear()
	_length = 0.0
	_end = at
	pace = 0.0

## A dash has to be seen at its real speed, so the actor catches up at once for a moment.
func surge() -> void:
	_surge = SURGE_SECONDS

func push(point: Vector2) -> void:
	if _led:
		_end = point
		return
	var distance := _end.distance_to(point)
	if distance < 0.0001:
		return
	if _samples.is_empty():
		_started = _clock
	_samples.append(Vector2(_clock, distance))
	_points.append(point)
	_length += distance
	_end = point

func moving() -> bool:
	return pace > LEAD_STILL if _led else not _points.is_empty()

## Returns the next rendered position. `delay` is how far behind the server the actor may walk.
func advance(from: Vector2, delta: float, delay: float) -> Vector2:
	_clock += delta
	if _led:
		return _advance_to_lead(from, delta)
	while not _samples.is_empty() and _clock - _samples[0].x > WINDOW:
		_samples.pop_front()
	if _points.is_empty():
		pace = 0.0
		return from
	var travelled := 0.0
	for sample in _samples:
		travelled += sample.y
	var flow := travelled / clampf(_clock - _started, MIN_WINDOW, WINDOW)
	var wanted := flow + (_length - flow * delay) * CATCH_UP
	if _samples.is_empty() or _clock - _samples[-1].x > QUIET_SECONDS:
		wanted = maxf(wanted, FINISH_PACE)
	pace = lerpf(pace, clampf(wanted, 0.0, MAX_PACE), 1.0 - exp(-PACE_RATE * delta))
	if _surge > 0.0:
		_surge -= delta
		pace = SURGE_PACE if _surge > 0.0 else MAX_PACE
	var left := pace * delta
	var at := from
	while left > 0.0 and not _points.is_empty():
		var next := _points[0]
		var gap := at.distance_to(next)
		if gap > 0.001:
			direction = (next - at) / gap
		if gap > left:
			at += direction * left
			_length = maxf(0.0, _length - left)
			break
		at = next
		left -= gap
		_length = maxf(0.0, _length - gap)
		_points.pop_front()
	return at

func _advance_to_lead(from: Vector2, delta: float) -> Vector2:
	var at := from.lerp(_lead, 1.0 - exp(-LEAD_RATE * delta))
	var step := at - from
	if step.length() > LEAD_STILL * delta:
		direction = step.normalized()
	pace = lerpf(pace, minf(step.length() / delta, SURGE_PACE), 1.0 - exp(-LEAD_RATE * delta))
	return at
