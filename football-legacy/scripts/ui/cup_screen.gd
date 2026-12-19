extends Control
class_name CupScreen

# Cuadro de la copa: semifinales a la izquierda, final a la derecha y el campeón al final.

signal play
signal leave

var cup: Cup
var kit_for: Callable  # índice de equipo -> equipación (para el escudo)

var _lines: Control
var _boxes: Array[Control] = []

func setup(p_cup: Cup, p_kit_for: Callable) -> void:
	cup = p_cup
	kit_for = p_kit_for

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.07, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	_lines = Control.new()
	_lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.draw.connect(_draw_lines)
	add_child(_lines)

	var title := UiKit.label("Copa", 34, UiKit.TEXT, 5)
	title.position = Vector2(60, 34)
	add_child(title)
	var sub := UiKit.label("Eliminatorias a partido único · empate: penaltis", 17, UiKit.DIM, 3)
	sub.position = Vector2(62, 84)
	add_child(sub)

	_boxes.append(_match_box("Semifinal 1", cup.semis[0], cup.results[0], Vector2(70, 160)))
	_boxes.append(_match_box("Semifinal 2", cup.semis[1], cup.results[1], Vector2(70, 390)))
	_boxes.append(_match_box("Final", cup.final_pair(), cup.results[2], Vector2(500, 275)))

	var champ := UiKit.panel(UiKit.BG, 18.0)
	champ.position = Vector2(930, 268)
	champ.custom_minimum_size = Vector2(290, 150)
	add_child(champ)
	_boxes.append(champ)
	var cc := UiKit.vbox(8)
	champ.add_child(cc)
	cc.add_child(UiKit.label("Campeón", 16, UiKit.DIM))
	var winner := cup.champion()
	if winner >= 0:
		var row := UiKit.hbox(12)
		var badge := TeamBadge.new(64.0)
		badge.set_kit(kit_for.call(winner))
		row.add_child(badge)
		row.add_child(UiKit.label(str(cup.teams[winner]["name"]), 26, UiKit.ACCENT))
		cc.add_child(row)
	else:
		cc.add_child(UiKit.label("Por decidir", 22, UiKit.TEXT))

	var status := UiKit.label(_status_text(), 21, UiKit.TEXT, 3)
	status.position = Vector2(70, 600)
	add_child(status)

	var buttons := UiKit.hbox(14)
	buttons.position = Vector2(760, 640)
	add_child(buttons)
	var back_b := UiKit.button("Menú principal", 18, 190.0, 46.0)
	back_b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	back_b.pressed.connect(func() -> void: leave.emit())
	buttons.add_child(back_b)
	var next := cup.next_user_match()
	if not next.is_empty():
		var go := UiKit.primary_button("Jugar %s  ▶" % cup.round_name().to_lower(), 20, 250.0)
		go.pressed.connect(func() -> void: play.emit())
		buttons.add_child(go)
		go.grab_focus.call_deferred()
	else:
		back_b.grab_focus.call_deferred()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		leave.emit()

func _status_text() -> String:
	if cup.finished():
		if cup.champion() == cup.user:
			return "¡Campeones de la copa!"
		return "Eliminados. Campeón: %s." % str(cup.teams[cup.champion()]["name"])
	var next := cup.next_user_match()
	if next.is_empty():
		return ""
	return "Próximo partido · %s contra %s" % [cup.round_name(), str(cup.teams[int(next[1])]["name"])]

func _match_box(caption: String, pair: Array, result: Variant, pos: Vector2) -> Control:
	var box := UiKit.panel(UiKit.BG, 16.0)
	box.position = pos
	box.custom_minimum_size = Vector2(360, 0)
	add_child(box)
	var col := UiKit.vbox(8)
	box.add_child(col)
	col.add_child(UiKit.label(caption, 15, UiKit.DIM))
	for side in 2:
		var row := UiKit.hbox(12)
		col.add_child(row)
		if pair.size() < 2:
			row.add_child(UiKit.label("—", 20, UiKit.DIM))
			continue
		var t := int(pair[side])
		var badge := TeamBadge.new(34.0)
		badge.set_kit(kit_for.call(t))
		row.add_child(badge)
		var won := result is Dictionary and int((result as Dictionary)["winner"]) == t
		var lost := result is Dictionary and not won
		var name_color := UiKit.ACCENT if t == cup.user else (UiKit.DIM if lost else UiKit.TEXT)
		var n := UiKit.label(str(cup.teams[t]["name"]), 20, name_color)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(n)
		if result is Dictionary:
			var r := result as Dictionary
			var text := str((r["score"] as Array)[side])
			if (r["pens"] as Array).size() == 2:
				text += "  (%d)" % int((r["pens"] as Array)[side])
			var s := UiKit.label(text, 22, UiKit.TEXT if won else UiKit.DIM)
			s.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			row.add_child(s)
	return box

# Líneas del cuadro: de cada semifinal a la final y de la final al campeón.
func _draw_lines() -> void:
	if _boxes.size() < 4:
		return
	var col := Color(1, 1, 1, 0.3)
	var f := _boxes[2].get_rect()
	var c := _boxes[3].get_rect()
	for i in 2:
		var s := _boxes[i].get_rect()
		var a := Vector2(s.end.x, s.get_center().y)
		var mid := (a.x + f.position.x) / 2.0
		var b := Vector2(f.position.x, f.get_center().y)
		_lines.draw_polyline(PackedVector2Array([a, Vector2(mid, a.y), Vector2(mid, b.y), b]), col, 2.0)
	_lines.draw_line(Vector2(f.end.x, f.get_center().y), Vector2(c.position.x, c.get_center().y), col, 2.0)

func _process(_delta: float) -> void:
	_lines.queue_redraw()
