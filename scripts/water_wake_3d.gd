extends RefCounted
## Rings and foam that swimmers leave on the water. The water shader draws them from this short list.

# Keep in step with the array in art/nature/water.gdshader.
const CAPACITY := 24
const SECONDS := 2.4

var rings := PackedVector4Array()
var _next := 0
var _live := false

func _init() -> void:
	rings.resize(CAPACITY)
	clear()

func ring(at: Vector2, strength: float) -> void:
	rings[_next] = Vector4(at.x, at.y, 0.0, strength)
	_next = (_next + 1) % CAPACITY
	_live = true

func clear() -> void:
	rings.fill(Vector4(0.0, 0.0, SECONDS, 0.0))
	_live = true

## Returns true while the water still has to be redrawn with new values.
func advance(delta: float) -> bool:
	if not _live:
		return false
	_live = false
	for index in CAPACITY:
		var entry := rings[index]
		if entry.w <= 0.0:
			continue
		entry.z += delta
		if entry.z >= SECONDS:
			entry.w = 0.0
		else:
			_live = true
		rings[index] = entry
	return true
