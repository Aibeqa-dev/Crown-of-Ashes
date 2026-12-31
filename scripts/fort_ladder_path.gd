extends RefCounted
## Local +Z faces away from the wall. Two runs share a level turning platform.
## All positions are relative to the wall centre, in tiles, in both client and server.

## Project the deck past its supporting wall without blocking neighbouring tiles.
const HALF_WIDTH := 0.62
const FOOTING := 0.46
const DURATION := 3.0
## A friend throws a hero up, or the hero jumps down. That needs no stairs.
const TOSS_SECONDS := 0.7
## Highest point of the way above the straight line, as a share of the height of the wall.
const TOSS_ARC := 0.45
const FOOT_REACH := 0.64
const MOUNT_PHASE := 0.165
const TURN_START := 0.41
const TURN_END := 1.0 - TURN_START
const DISMOUNT_PHASE := 1.0 - MOUNT_PHASE
const WIDTH := 0.385
const UPPER := HALF_WIDTH + WIDTH * 0.5 + 0.005
const LOWER := UPPER + WIDTH + 0.01
const START_X := -0.415
const END_X := 0.205
const TURN_RADIUS := 0.145
const STEPS := 5
const TREAD := (END_X - START_X) / STEPS
const EXIT_OFFSET := 1.47

static func direction(building: Dictionary) -> Vector2i:
	var axis: Array = building.get("fort_ladder", [])
	if axis.size() != 2:
		return Vector2i.ZERO
	var side := Vector2i(int(axis[0]), int(axis[1]))
	return side if abs(side.x) + abs(side.y) == 1 else Vector2i.ZERO

static func point(change: Dictionary, x: String, y: String) -> Vector2:
	return Vector2(float(change[x]), float(change[y]))

static func progress(change: Dictionary, clock: float) -> float:
	return clampf((clock - float(change.started_at)) / (TOSS_SECONDS if change.has("toss") else DURATION), 0.0, 1.0)

static func landing(center: Vector2, side: Vector2) -> Vector2:
	return center + Vector2(side.y, -side.x) * (START_X + 0.10)

## A small approach leaves the hero clear of the bottom step on the same tile.
static func exit_point(center: Vector2, foot: Vector2) -> Vector2:
	return center.lerp(foot, EXIT_OFFSET)

## From the ground at the foot to the place on the deck, or back.
static func _fly(change: Dictionary, share: float) -> Vector3:
	var down := bool(change.down)
	var from := point(change, "start_x", "start_y")
	var place := from.lerp(point(change, "foot_x", "foot_y") if down else point(change, "center_x", "center_y"), share)
	return Vector3(place.x, (1.0 - share if down else share) + 4.0 * share * (1.0 - share) * TOSS_ARC, place.y)

## Horizontal coordinates are shared with the simulation. Height is normalised so
## the renderer can fit the stairs to the actual terrain under the first tread.
static func sample(change: Dictionary, progress_value: float) -> Vector3:
	if change.has("toss"):
		return _fly(change, progress_value)
	var center := point(change, "center_x", "center_y")
	var foot := point(change, "foot_x", "foot_y")
	var out := foot - center
	var right := Vector2(out.y, -out.x)
	var down := bool(change.down)
	var travel := clampf(1.0 - progress_value if down else progress_value, 0.0, 1.0)
	var ground := exit_point(center, foot) if down else point(change, "start_x", "start_y")
	var deck := point(change, "start_x", "start_y") if down else center
	var pos: Vector2
	var h := 0.0
	if travel < MOUNT_PHASE:
		var t := travel / MOUNT_PHASE
		var entry := center + right * START_X + out * LOWER
		var corner := center + right * START_X + out * EXIT_OFFSET
		pos = ground.bezier_interpolate(ground.lerp(corner, 0.8), corner, entry, t)
	elif travel < TURN_START:
		var t := inverse_lerp(MOUNT_PHASE, TURN_START, travel)
		pos = center + right * lerpf(START_X, END_X, t) + out * LOWER
		h = t * 0.5
	elif travel < TURN_END:
		var angle := inverse_lerp(TURN_START, TURN_END, travel) * PI
		pos = center + right * (END_X + TURN_RADIUS * sin(angle))
		pos += out * lerpf(LOWER, UPPER, 0.5 - 0.5 * cos(angle))
		h = 0.5
	elif travel < DISMOUNT_PHASE:
		var t := inverse_lerp(TURN_END, DISMOUNT_PHASE, travel)
		pos = center + right * lerpf(END_X, START_X, t) + out * UPPER
		h = 0.5 + t * 0.5
	else:
		var t := inverse_lerp(DISMOUNT_PHASE, 1.0, travel)
		var exit := center + right * START_X + out * UPPER
		var corner := center + right * START_X
		pos = exit.bezier_interpolate(exit.lerp(corner, 0.54), corner.lerp(deck, 0.2), deck, t)
		h = 1.0
	return Vector3(pos.x, h, pos.y)
