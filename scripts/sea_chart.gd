extends GridContainer
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.035,0.24,0.34))
	for row in 18:
		var points := PackedVector2Array()
		for x in range(0,int(size.x)+1,8):
			points.append(Vector2(x,float(row)*size.y/18.0+sin(float(x)*0.03+row)*3.0))
		draw_polyline(points,Color(0.18,0.55,0.62,0.22),1.0,true)
	var cols := maxi(columns, 1)
	var rows := 2
	var random := RandomNumberGenerator.new()
	random.seed=49281
	for index in cols * rows:
		var center := Vector2((float(index % cols) + 0.5) * size.x / float(cols), (float(index / cols) + 0.5) * size.y / float(rows))
		var outline := PackedVector2Array()
		for corner in 12:
			var angle := TAU*float(corner)/12.0
			outline.append(center+Vector2(cos(angle)*52.0,sin(angle)*30.0)*random.randf_range(0.65,1.25))
		draw_colored_polygon(outline,Color(0.56,0.75,0.76,0.48))
	for col in range(1, cols):
		draw_line(Vector2(size.x * float(col) / float(cols), 0.0), Vector2(size.x * float(col) / float(cols), size.y), Color(0.5, 0.8, 0.84, 0.4), 1.0)
	draw_line(Vector2(0.0, size.y * 0.5), Vector2(size.x, size.y * 0.5), Color(0.5, 0.8, 0.84, 0.4), 1.0)
