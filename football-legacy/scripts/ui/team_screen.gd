extends Control
class_name TeamScreen

# Alineación: sistema de juego, pizarra con los once en su sitio, lista de puestos y el
# hexágono de atributos del jugador con el foco. Pulsar dos jugadores los intercambia.

signal done(formation: String, slots: Array[int])
signal back

const STATS := [["VEL", "pace"], ["TIR", "shooting"], ["PAS", "passing"], ["REG", "dribbling"], ["DEF", "defending"], ["FÍS", "physical"]]

var team: Dictionary = {}
var kit: Dictionary = {}
var formation := "4-4-2"
var slots: Array[int] = []
var confirm_text := "¡A jugar!"

var _pitch: LineupPitch
var _hex: StatHexagon
var _rows: VBoxContainer
var _detail_name: Label
var _detail_info: Label
var _hint: Label
var _picked := -1
var _focus_slot := 0
var _row_buttons: Array[Button] = []

func setup(p_team: Dictionary, p_kit: Dictionary, p_formation: String, p_slots: Array[int], p_confirm := "¡A jugar!") -> void:
	team = p_team
	kit = p_kit
	formation = p_formation
	slots = p_slots.duplicate()
	confirm_text = p_confirm

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.07, 0.62)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var head := UiKit.hbox(14)
	head.position = Vector2(50, 26)
	add_child(head)
	var badge := TeamBadge.new(52.0)
	badge.set_team(team, kit)
	head.add_child(badge)
	var titles := UiKit.vbox(0)
	head.add_child(titles)
	titles.add_child(UiKit.label("Alineación", 30, UiKit.TEXT, 4))
	titles.add_child(UiKit.label(str(team["name"]), 18, UiKit.DIM))

	# Pizarra
	var board := UiKit.panel(UiKit.BG, 14.0)
	board.position = Vector2(50, 100)
	add_child(board)
	var board_col := UiKit.vbox(10)
	board.add_child(board_col)
	var on_formation := func(i: int) -> void:
		formation = str(Formations.NAMES[i])
		slots = Formations.auto_assign(team["players"], formation)
		_picked = -1
		_refresh()
	var f_index := maxi(0, Formations.NAMES.find(formation))
	var f_row := UiKit.option_row("Sistema", Formations.NAMES, f_index, on_formation, 76.0, 150.0)
	board_col.add_child(f_row)
	_pitch = LineupPitch.new()
	_pitch.custom_minimum_size = Vector2(340, 440)
	_pitch.screen = self
	board_col.add_child(_pitch)

	# Lista de puestos
	var list := UiKit.panel(UiKit.BG, 14.0)
	list.position = Vector2(430, 100)
	list.custom_minimum_size = Vector2(450, 0)
	add_child(list)
	var list_col := UiKit.vbox(8)
	list.add_child(list_col)
	list_col.add_child(UiKit.label("Puesto · dorsal · jugador", 15, UiKit.DIM))
	_rows = UiKit.vbox(4)
	list_col.add_child(_rows)
	_hint = UiKit.label("Pulsa dos jugadores para cambiarlos de puesto.", 14, UiKit.DIM)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(420, 0)
	list_col.add_child(_hint)

	# Ficha del jugador
	var card := UiKit.panel(UiKit.BG, 16.0)
	card.position = Vector2(900, 100)
	card.custom_minimum_size = Vector2(330, 0)
	add_child(card)
	var card_col := UiKit.vbox(6)
	card.add_child(card_col)
	_detail_name = UiKit.label("", 22, UiKit.TEXT)
	card_col.add_child(_detail_name)
	_detail_info = UiKit.label("", 15, UiKit.DIM)
	_detail_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_info.custom_minimum_size = Vector2(298, 0)
	card_col.add_child(_detail_info)
	_hex = StatHexagon.new()
	_hex.custom_minimum_size = Vector2(298, 270)
	card_col.add_child(_hex)

	var buttons := UiKit.hbox(14)
	buttons.position = Vector2(900, 640)
	add_child(buttons)
	var back_b := UiKit.button("Volver", 18, 130.0, 46.0)
	back_b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	back_b.pressed.connect(func() -> void: back.emit())
	buttons.add_child(back_b)
	var go := UiKit.primary_button(confirm_text, 20, 186.0)
	go.pressed.connect(func() -> void: done.emit(formation, slots))
	buttons.add_child(go)
	_refresh()
	go.grab_focus.call_deferred()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _picked >= 0:
			_picked = -1
			_refresh()
		else:
			back.emit()

func player_at(slot: int) -> PlayerData:
	return (team["players"] as Array)[slots[slot]] as PlayerData

func role_at(slot: int) -> String:
	return str((Formations.slots(formation)[slot] as Array)[0])

func picked_slot() -> int:
	return _picked

func focus_slot() -> int:
	return _focus_slot

func press_slot(slot: int) -> void:
	if _picked < 0:
		_picked = slot
		_hint.text = "Elige con quién cambiar a %s." % player_at(slot).player_name
	elif _picked == slot:
		_picked = -1
		_hint.text = "Pulsa dos jugadores para cambiarlos de puesto."
	elif _picked == 0 or slot == 0:
		_hint.text = "El portero no puede jugar de campo (ni al revés)."
		_picked = -1
	else:
		var a := slots[_picked]
		slots[_picked] = slots[slot]
		slots[slot] = a
		_hint.text = "Cambio hecho: %s ↔ %s." % [player_at(_picked).player_name, player_at(slot).player_name]
		_picked = -1
	_refresh()
	if slot < _row_buttons.size():
		_row_buttons[slot].grab_focus()

func show_slot(slot: int) -> void:
	_focus_slot = slot
	var pd := player_at(slot)
	var look := PlayerLook.generate(pd.player_name, pd.position, pd.look)
	var role := role_at(slot)
	_detail_name.text = "%d · %s" % [pd.number, pd.player_name]
	var fit := Formations.fit(pd.position, role)
	var fit_text := "en su puesto" if fit >= 0.99 else ("se adapta bien" if fit >= 0.7 else "fuera de su puesto")
	_detail_info.text = "Puesto natural %s · juega de %s (%s)\nMedia %d · %s · %d cm" % [Formations.tag(pd.position), Formations.tag(role),
		fit_text, pd.rating, "Zurdo" if look.foot == "L" else "Diestro", roundi(PlayerLook.REFERENCE_HEIGHT * 100.0 * look.height_scale)]
	var values: Array[float] = []
	for s: Array in STATS:
		values.append(float(pd.get(str(s[1]))))
	_hex.set_values(values, STATS.map(func(s: Array) -> String: return str(s[0])), Formations.line_color(role))
	_pitch.queue_redraw()

func _refresh() -> void:
	for c in _rows.get_children():
		c.queue_free()
	_row_buttons.clear()
	for slot in slots.size():
		var pd := player_at(slot)
		var role := role_at(slot)
		var row := UiKit.hbox(8)
		row.add_child(UiKit.tag(Formations.tag(role), Formations.line_color(role), 14, 50.0))
		var b := UiKit.button("%2d   %s" % [pd.number, pd.player_name], 16, 0.0, 32.0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if slot == _picked:
			b.add_theme_stylebox_override("normal", UiKit.box(Color(UiKit.ACCENT.r, UiKit.ACCENT.g, UiKit.ACCENT.b, 0.35), 6.0, 4))
		var s := slot
		b.pressed.connect(func() -> void: press_slot(s))
		b.focus_entered.connect(func() -> void: show_slot(s))
		b.mouse_entered.connect(func() -> void: show_slot(s))
		row.add_child(b)
		var fit := Formations.fit(pd.position, role)
		var nat := UiKit.label("%s  %d" % [Formations.tag(pd.position), pd.rating], 15, UiKit.TEXT if fit >= 0.7 else UiKit.BAD)
		nat.custom_minimum_size = Vector2(70, 0)
		nat.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(nat)
		_rows.add_child(row)
		_row_buttons.append(b)
	show_slot(clampi(_focus_slot, 0, slots.size() - 1))


# Pizarra vertical con los once en su puesto (se ataca hacia arriba).
class LineupPitch extends Control:
	var screen: TeamScreen

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _slot_point(slot: Array) -> Vector2:
		var depth := float(slot[1])
		var lateral := float(slot[2])
		var u := 0.5 + lateral / 64.0
		var v := 0.94 - (depth + 52.5) / 52.5 * 0.86
		return Vector2(u * size.x, v * size.y)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var pos := (event as InputEventMouseButton).position
			var sl := Formations.slots(screen.formation)
			for i in sl.size():
				if _slot_point(sl[i]).distance_to(pos) < 22.0:
					screen.press_slot(i)
					accept_event()
					return

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.1, 0.32, 0.14))
		for k in 8:
			if k % 2 == 0:
				draw_rect(Rect2(0, size.y * k / 8.0, size.x, size.y / 8.0), Color(1, 1, 1, 0.035))
		var line := Color(1, 1, 1, 0.55)
		var inner := r.grow(-8)
		draw_rect(inner, line, false, 1.5)
		draw_line(Vector2(inner.position.x, inner.position.y + inner.size.y * 0.5), Vector2(inner.end.x, inner.position.y + inner.size.y * 0.5), line, 1.5)
		draw_arc(inner.get_center(), inner.size.x * 0.14, 0, TAU, 32, line, 1.5)
		var bw := inner.size.x * 0.6
		var bh := inner.size.y * 0.14
		draw_rect(Rect2(inner.get_center().x - bw / 2, inner.end.y - bh, bw, bh), line, false, 1.5)
		draw_rect(Rect2(inner.get_center().x - bw / 2, inner.position.y, bw, bh), line, false, 1.5)
		if screen == null:
			return
		var font := get_theme_default_font()
		var sl := Formations.slots(screen.formation)
		for i in sl.size():
			var p := _slot_point(sl[i])
			var role := str((sl[i] as Array)[0])
			var pd := screen.player_at(i)
			var col := Formations.line_color(role)
			if i == screen.picked_slot():
				draw_circle(p, 21.0, UiKit.ACCENT)
			elif i == screen.focus_slot():
				draw_circle(p, 20.0, Color.WHITE)
			draw_circle(p, 17.0, col.darkened(0.25))
			draw_circle(p, 15.0, col)
			var num := str(pd.number)
			var ns := font.get_string_size(num, HORIZONTAL_ALIGNMENT_CENTER, -1, 15)
			draw_string(font, p + Vector2(-ns.x / 2.0, 5.0), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE if col.get_luminance() < 0.5 else Color(0.05, 0.05, 0.08))
			var short := pd.player_name.get_slice(" ", pd.player_name.get_slice_count(" ") - 1)
			var ts := font.get_string_size(short, HORIZONTAL_ALIGNMENT_CENTER, -1, 12)
			draw_string_outline(font, p + Vector2(-ts.x / 2.0, 32.0), short, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0, 0, 0, 0.8))
			draw_string(font, p + Vector2(-ts.x / 2.0, 32.0), short, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)


# Hexágono de atributos (0-99 en cada eje).
class StatHexagon extends Control:
	var values: Array[float] = []
	var names: Array = []
	var color := UiKit.TEAL

	func set_values(v: Array[float], n: Array, c: Color) -> void:
		values = v
		names = n
		color = c
		queue_redraw()

	func _axis(i: int, n: int) -> Vector2:
		var a := -PI / 2.0 + TAU * i / n
		return Vector2(cos(a), sin(a))

	func _draw() -> void:
		var n := values.size()
		if n < 3 or size.x < 20.0 or size.y < 20.0:
			return
		var c := Vector2(size.x / 2.0, size.y / 2.0 + 4.0)
		var radius := minf(size.x, size.y) * 0.36
		for ring: float in [0.25, 0.5, 0.75, 1.0]:
			var pts := PackedVector2Array()
			for i in n + 1:
				pts.append(c + _axis(i % n, n) * radius * ring)
			draw_polyline(pts, Color(1, 1, 1, 0.16 if ring < 1.0 else 0.35), 1.0, true)
		for i in n:
			draw_line(c, c + _axis(i, n) * radius, Color(1, 1, 1, 0.12), 1.0)
		var poly := PackedVector2Array()
		for i in n:
			poly.append(c + _axis(i, n) * radius * clampf((values[i] - 20.0) / 79.0, 0.05, 1.0))
		draw_colored_polygon(poly, Color(color.r, color.g, color.b, 0.45))
		var outline := poly.duplicate()
		outline.append(poly[0])
		draw_polyline(outline, color.lightened(0.25), 2.0, true)
		var font := get_theme_default_font()
		for i in n:
			var p := c + _axis(i, n) * (radius + 24.0)
			var text := "%s %d" % [str(names[i]), roundi(values[i])]
			var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 14)
			draw_string(font, p + Vector2(-ts.x / 2.0, 5.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiKit.TEXT)
