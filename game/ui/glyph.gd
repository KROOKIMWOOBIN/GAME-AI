extends Control
var kind = "flame"
var ink = Color("e8b871")

func _draw():
	var center = size / 2
	var s = minf(size.x, size.y) / 80.0
	draw_set_transform(center, 0, Vector2(s, s))
	draw_circle(Vector2.ZERO, 31, Color(ink, 0.06))
	draw_arc(Vector2.ZERO, 31, 0, TAU, 48, Color(ink, 0.22), 1)
	match kind:
		"blade":
			draw_colored_polygon(PackedVector2Array([Vector2(-4,11),Vector2(-2,-21),Vector2(4,-28),Vector2(8,-20),Vector2(5,11)]),ink)
			draw_line(Vector2(-12,12),Vector2(13,12),ink,3)
			draw_line(Vector2(1,14),Vector2(1,25),ink,5)
		"shield":
			draw_colored_polygon(PackedVector2Array([Vector2(-20,-17),Vector2(0,-24),Vector2(20,-17),Vector2(17,7),Vector2(0,25),Vector2(-17,7)]), Color(ink,0.3))
			draw_polyline(PackedVector2Array([Vector2(-20,-17),Vector2(0,-24),Vector2(20,-17),Vector2(17,7),Vector2(0,25),Vector2(-17,7),Vector2(-20,-17)]),ink,2)
			draw_line(Vector2(0,-13),Vector2(0,12),ink,3)
		"eye":
			draw_arc(Vector2(0,11),26,PI*1.15,PI*1.85,20,ink,3)
			draw_arc(Vector2(0,-11),26,PI*0.15,PI*0.85,20,ink,3)
			draw_circle(Vector2.ZERO,7,ink)
		"cross":
			draw_rect(Rect2(-6,-23,12,46),ink)
			draw_rect(Rect2(-22,-7,44,14),ink)
		"poison":
			draw_colored_polygon(PackedVector2Array([Vector2(0,-28),Vector2(-18,5),Vector2(-17,17),Vector2(0,25),Vector2(17,17),Vector2(18,5)]),Color(ink,0.4))
			draw_circle(Vector2.ZERO,5,ink)
		_:
			draw_colored_polygon(PackedVector2Array([Vector2(0,-29),Vector2(4,-9),Vector2(16,-17),Vector2(22,5),Vector2(12,23),Vector2(-7,25),Vector2(-20,12),Vector2(-16,-6),Vector2(-7,4)]),ink)
			draw_colored_polygon(PackedVector2Array([Vector2(0,-5),Vector2(10,12),Vector2(1,21),Vector2(-8,14)]),Color("fff0c3"))
