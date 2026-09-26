extends Control
## Decorative geometry never receives input.
var _elapsed := 0.0

func _process(delta: float) -> void:
	_elapsed += delta
	queue_redraw()

func _draw() -> void:
	var gold := Color("c7ac79")
	var faint := Color(gold, 0.27)
	draw_line(Vector2(76, 91), Vector2(1524, 91), faint, 1.0, true)
	draw_line(Vector2(76, 827), Vector2(1524, 827), faint, 1.0, true)
	draw_line(Vector2(101, 363), Vector2(367, 363), faint, 1.0, true)
	_diamond(Vector2(380, 363), 4.0, gold)
	draw_line(Vector2(393, 363), Vector2(548, 363), faint, 1.0, true)
	var seal := Vector2(125, 155)
	var points := PackedVector2Array()
	for i in range(7):
		var angle := float(i) * TAU / 6.0 - PI / 2.0
		points.append(seal + Vector2(cos(angle), sin(angle)) * 23.0)
	draw_polyline(points, gold, 1.0, true)
	_diamond(seal, 12.0, gold)
	draw_line(seal - Vector2(0, 33), seal + Vector2(0, 33), faint, 1.0, true)
	draw_line(Vector2(163, 155), Vector2(269, 155), faint, 1.0, true)
	for i in range(24):
		var phase := float(i) * 2.39996
		var x := 690.0 + fmod(float(i) * 137.0, 810.0) + sin(_elapsed * 0.2 + phase) * 9.0
		var y := 790.0 - fmod(float(i) * 79.0 + _elapsed * (5.0 + float(i % 4)), 640.0)
		var alpha := 0.12 + (sin(_elapsed * 0.7 + phase) + 1.0) * 0.12
		draw_circle(Vector2(x, y), 1.3, Color(gold, alpha), true, -1, true)

func _diamond(center: Vector2, radius: float, color: Color) -> void:
	draw_polyline(PackedVector2Array([center + Vector2(0, -radius), center + Vector2(radius, 0), center + Vector2(0, radius), center + Vector2(-radius, 0), center + Vector2(0, -radius)]), color, 1.0, true)
