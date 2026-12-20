extends Control
## The settlement is a render of the game's own 3D scene.
const VILLAGE = preload("res://art/royal/ashvale.png")
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	var span := maxf(size.x * 0.81, size.y * VILLAGE.get_width() / VILLAGE.get_height())
	var extent := Vector2(span,span * VILLAGE.get_height() / VILLAGE.get_width())
	draw_rect(Rect2(Vector2.ZERO,size), Color("081e29"))
	draw_texture_rect(VILLAGE, Rect2(Vector2(size.x*0.69-extent.x*0.5,(size.y-extent.y)*0.5),extent),false)
	# A continuous dusk gradient protects both short and long menu labels.
	var offsets := [0.0,0.20,0.32,0.45,0.65,1.0]
	var shades := ["081e29","081e29","081e29e8","081e2977","081e2900","081e2900"]
	for i in range(offsets.size()-1):
		var l: float = size.x*offsets[i]
		var r: float = size.x*offsets[i+1]
		var a := Color(shades[i])
		var b := Color(shades[i+1])
		draw_polygon(PackedVector2Array([Vector2(l,0), Vector2(r,0),Vector2(r,size.y),Vector2(l,size.y)]), PackedColorArray([a,b,b,a]))
	for side in [0.0,1.0]:
		var y: float = size.y * side
		var edge := y + (155.0 if side==0 else -155.0)
		var c := Color("061923ac")
		var d := Color("06192300")
		draw_polygon(PackedVector2Array([Vector2(0,y),Vector2(size.x,y),Vector2(size.x,edge),Vector2(0,edge)]),PackedColorArray([c,c,d,d]))
	for margin in [18.0,23.0]:
		draw_rect(Rect2(Vector2.ONE*margin,size-Vector2.ONE*margin*2),Color("e9bd7466") if margin==18 else Color("e9bd7433"),false,1)
	for x in [21.0,size.x-21]:
		for y in [21.0,size.y-21]:
			draw_colored_polygon(PackedVector2Array([Vector2(x-7,y),Vector2(x,y-7),Vector2(x+7,y),Vector2(x,y+7)]),Color("e5b56a"))
