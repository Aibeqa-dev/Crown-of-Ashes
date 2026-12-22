extends Control

const PANORAMA = preload("res://art/royal/citadel.png")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	var image := PANORAMA.get_size()
	var extent := image * maxf(size.x/image.x, size.y/image.y)
	var origin := (size - extent) * Vector2(.74, .4)
	origin.y = maxf(origin.y, -extent.y * .025)
	draw_texture_rect(PANORAMA, Rect2(origin, extent), false)
	var edge := Color("080908ba")
	var clear := Color("08090800")
	draw_polygon(PackedVector2Array([Vector2.ZERO,Vector2(size.x*.53,0),Vector2(size.x*.53,size.y),Vector2(0,size.y)]),PackedColorArray([edge,clear,clear,edge]))
	draw_polygon(PackedVector2Array([Vector2(0,size.y*.78),Vector2(size.x,size.y*.78),size,Vector2(0,size.y)]),PackedColorArray([clear,clear,edge,edge]))
	draw_rect(Rect2(Vector2(17,17),size-Vector2(34,34)), Color("deb67442"),false,1.)
	for x in [17.,size.x-17]:
		for y in [17.,size.y-17]:
			var at := Vector2(x,y)
			var h := Vector2(44. if x<20 else -44.,0.)
			var v := Vector2(0.,44. if y<20 else -44.)
			draw_line(at,at+h,Color("caae78"))
			draw_line(at,at+v,Color("caae78"))
			draw_line(at+h*.4,at+v*.4,Color("caae78"))
