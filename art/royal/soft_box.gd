extends StyleBox
## A rounded plate with a soft gradient, a thin rim, light on the upper edge and a shadow.
## It is drawn as shapes and not as a picture, so it stays sharp at every resolution.

var radius := 12.0
var top := Color("38302a")
var bottom := Color("241f1c")
var rim := Color.TRANSPARENT
var rim_width := 1
var shine := 0.0
var shadow := 0
var shadow_drop := 3.0

func _draw(canvas: RID, rect: Rect2) -> void:
	if rect.size.x < 2.0 or rect.size.y < 2.0:
		return
	var curve := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	if shadow > 0:
		var shade := StyleBoxFlat.new()
		shade.draw_center = false
		shade.set_corner_radius_all(roundi(curve))
		shade.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
		shade.shadow_size = shadow
		shade.shadow_offset = Vector2(0.0, shadow_drop)
		shade.draw(canvas, rect)
	if top.a > 0.0 or bottom.a > 0.0:
		# The half pixel under the rim hides the hard edge of the gradient.
		var shape := outline(rect.grow(-0.5), curve - 0.5)
		var tints := PackedColorArray()
		for point in shape:
			tints.append(top.lerp(bottom, clampf((point.y - rect.position.y) / rect.size.y, 0.0, 1.0)))
		RenderingServer.canvas_item_add_polygon(canvas, shape, tints)
	var edge := StyleBoxFlat.new()
	edge.draw_center = false
	edge.set_corner_radius_all(roundi(curve))
	edge.set_border_width_all(rim_width)
	edge.border_color = rim if rim.a > 0.0 else top.lerp(bottom, 0.5)
	edge.draw(canvas, rect)
	if shine > 0.0:
		_draw_shine(canvas, rect.grow(-float(rim_width) - 0.5), maxf(1.0, curve - rim_width - 0.5))

func _draw_shine(canvas: RID, rect: Rect2, curve: float) -> void:
	var light := PackedVector2Array()
	for step in range(5, 9):
		var angle := PI + PI * 0.5 * step / 8.0
		light.append(rect.position + Vector2(curve, curve) + Vector2.from_angle(angle) * curve)
	for step in range(0, 4):
		var angle := PI * 1.5 + PI * 0.5 * step / 8.0
		light.append(Vector2(rect.end.x - curve, rect.position.y + curve) + Vector2.from_angle(angle) * curve)
	var tints := PackedColorArray()
	for index in light.size():
		var from_end := mini(index, light.size() - 1 - index)
		tints.append(Color(1.0, 0.92, 0.78, shine * minf(1.0, from_end / 3.0)))
	RenderingServer.canvas_item_add_polyline(canvas, light, tints, 1.0, true)

static func outline(rect: Rect2, curve: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	curve = clampf(curve, 0.0, minf(rect.size.x, rect.size.y) * 0.5)
	var steps := clampi(ceili(curve * 0.6), 2, 14)
	var inner := rect.grow(-curve)
	var corners := [inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)]
	for corner in 4:
		for step in steps + 1:
			var angle := PI + PI * 0.5 * (corner + float(step) / steps)
			var point: Vector2 = corners[corner] + Vector2.from_angle(angle) * curve
			# Two equal points would break the triangles of a fully round plate.
			if points.is_empty() or (point.distance_squared_to(points[-1]) > 0.01 and point.distance_squared_to(points[0]) > 0.01):
				points.append(point)
	return points

func _get_draw_rect(rect: Rect2) -> Rect2:
	return rect.grow(shadow + shadow_drop) if shadow > 0 else rect
