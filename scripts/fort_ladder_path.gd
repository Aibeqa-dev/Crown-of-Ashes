extends RefCounted
## Measurements shared by the authoritative movement and the visible ladder.

const FACE_OFFSET := 0.40
const BODY_OFFSET := 0.62
const RUNG_SPACING := 0.18
const FIRST_RUNG := 0.14
const RAIL_EXTENSION := 0.27
const DURATION := 3.0
const MOUNT_PHASE := 0.14
const DISMOUNT_PHASE := 0.83
const FOOT_REACH := 0.64

static func direction(building: Dictionary) -> Vector2i:
	var axis: Array = building.get("fort_ladder", [])
	if axis.size() != 2:
		return Vector2i.ZERO
	var side := Vector2i(int(axis[0]), int(axis[1]))
	return side if abs(side.x) + abs(side.y) == 1 else Vector2i.ZERO

static func point(change: Dictionary, x: String, y: String) -> Vector2:
	return Vector2(float(change[x]), float(change[y]))

static func progress(change: Dictionary, clock: float) -> float:
	return clampf((clock - float(change.started_at)) / DURATION, 0.0, 1.0)

## X and Z are map coordinates. Y is a fraction of the height between the foot and the deck.
static func sample(change: Dictionary, progress_value: float) -> Vector3:
	var center := point(change, "center_x", "center_y")
	var foot := point(change, "foot_x", "foot_y")
	var began := point(change, "start_x", "start_y")
	var down := bool(change.down)
	var base := foot if down else began
	var top := began if down else center
	var body := center.lerp(foot, BODY_OFFSET)
	var travel := 1.0 - progress_value if down else progress_value
	var height := smoothstep(MOUNT_PHASE, DISMOUNT_PHASE, travel)
	# Keep the middle of the climb close to a constant speed.
	var linear := clampf((travel - MOUNT_PHASE) / (DISMOUNT_PHASE - MOUNT_PHASE), 0.0, 1.0)
	height = lerpf(linear, height, 0.28)
	var horizontal := body
	if travel < MOUNT_PHASE:
		horizontal = base.lerp(body, smoothstep(0.0, MOUNT_PHASE, travel))
	elif travel > DISMOUNT_PHASE:
		horizontal = body.lerp(top, smoothstep(DISMOUNT_PHASE, 1.0, travel))
	return Vector3(horizontal.x, height, horizontal.y)

static func pose_weight(change: Dictionary, progress_value: float) -> float:
	var travel := 1.0 - progress_value if bool(change.down) else progress_value
	return smoothstep(0.0, MOUNT_PHASE, travel) * (1.0 - smoothstep(DISMOUNT_PHASE, 1.0, travel))
