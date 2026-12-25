extends StyleBox
## A thin separator that melts away towards both ends.

var tint := Color("a58a60")
var vertical := false

func _draw(canvas: RID, rect: Rect2) -> void:
	var middle := rect.get_center().round()
	var points := PackedVector2Array()
	var tints := PackedColorArray()
	for share: float in [0.0, 0.18, 0.82, 1.0]:
		points.append(Vector2(middle.x, rect.position.y + rect.size.y * share) if vertical else Vector2(rect.position.x + rect.size.x * share, middle.y))
		tints.append(Color(tint, tint.a if share > 0.0 and share < 1.0 else 0.0))
	RenderingServer.canvas_item_add_polyline(canvas, points, tints, 1.0)

func _get_minimum_size() -> Vector2:
	return Vector2(1.0, 1.0)
