extends Control
class_name Radar

# Radar de campo en la parte inferior de la pantalla.

var game: Node = null

func _process(_delta: float) -> void:
	if visible:
		queue_redraw()

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color(0.02, 0.18, 0.06, 0.6))
	draw_rect(rect, Color(1, 1, 1, 0.55), false, 1.0)
	draw_line(Vector2(size.x / 2.0, 0), Vector2(size.x / 2.0, size.y), Color(1, 1, 1, 0.35), 1.0)
	draw_arc(size / 2.0, size.y * 9.15 / 68.0, 0, TAU, 24, Color(1, 1, 1, 0.35), 1.0)
	var box_w := size.x * 16.5 / 105.0
	var box_h := size.y * 40.32 / 68.0
	draw_rect(Rect2(0, (size.y - box_h) / 2.0, box_w, box_h), Color(1, 1, 1, 0.35), false, 1.0)
	draw_rect(Rect2(size.x - box_w, (size.y - box_h) / 2.0, box_w, box_h), Color(1, 1, 1, 0.35), false, 1.0)
	if game == null:
		return
	for side in 2:
		var color: Color = game.radar_color(side)
		for p: Footballer in game.squad(side):
			draw_circle(_map(p.global_position), 3.2, color)
	var sel: Footballer = game.selected
	if sel != null:
		draw_arc(_map(sel.global_position), 5.5, 0, TAU, 16, Color(1.0, 0.9, 0.1), 1.5)
	draw_circle(_map(game.ball.global_position), 2.4, Color.WHITE)

func _map(v: Vector3) -> Vector2:
	return Vector2((v.x / 105.0 + 0.5) * size.x, (v.z / 68.0 + 0.5) * size.y)
