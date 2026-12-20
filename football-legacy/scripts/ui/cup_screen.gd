extends Control
class_name CupScreen

# Copa Legacy: la clasificación de los cuatro grupos y el cuadro de eliminatorias (cuartos,
# semifinales, final y campeón). Recién creada la copa, el sorteo se presenta bombo a bombo.
# Abajo, el próximo partido del jugador (o cómo acabó su copa) y los botones.

signal play
signal leave

const ROW_H := 28.0
const STAT_W := 34.0
const PTS_W := 42.0
const BOX_W := 270.0
const BOX_H := 92.0
const BOX_GAP := 44.0
const TOP := 128.0

var cup: Cup
var kit_for: Callable          # índice de equipo -> equipación (para el escudo de los clubes)
var draw_anim := false         # presentar el sorteo

var _subtitle: Label
var _groups_view: GridContainer
var _bracket_view: Control
var _toggle: Button
var _leave_b: Button
var _go: Button
var _boxes: Array = []         # por ronda: lista de cajas de partido del cuadro
var _champ_box: Control
var _draw_items: Array = []    # por bombo: filas que aparecen en el sorteo
var _draw_tween: Tween
var _drawing := false
var _confirm_leave := false

func setup(p_cup: Cup, p_kit_for: Callable, p_draw_anim := false) -> void:
	cup = p_cup
	kit_for = p_kit_for
	draw_anim = p_draw_anim

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.07, 0.62)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var head := UiKit.label(Cup.TITLE.to_upper(), 16, UiKit.ACCENT, 3)
	head.position = Vector2(62, 24)
	add_child(head)
	var title := UiKit.label(_title_text(), 32, UiKit.TEXT, 5)
	title.position = Vector2(60, 44)
	add_child(title)
	_subtitle = UiKit.label(_subtitle_text(), 16, UiKit.DIM, 3)
	_subtitle.position = Vector2(62, 88)
	add_child(_subtitle)

	_build_groups()
	_build_bracket()
	_build_footer()

	_toggle = UiKit.button("", 17, 190.0, 42.0)
	_toggle.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toggle.position = Vector2(1030, 40)
	_toggle.pressed.connect(func() -> void: _show_bracket(_groups_view.visible))
	add_child(_toggle)
	_show_bracket(cup.stage != Cup.Stage.GROUPS)

	if draw_anim and cup.stage == Cup.Stage.GROUPS:
		_start_draw()
	else:
		_focus_default()

func _focus_default() -> void:
	(_go if _go != null else _leave_b).grab_focus.call_deferred()

func _input(event: InputEvent) -> void:
	# Durante el sorteo, Intro o un clic lo completan de golpe.
	if not _drawing:
		return
	var click := event is InputEventMouseButton and (event as InputEventMouseButton).pressed
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel") or click:
		get_viewport().set_input_as_handled()
		_finish_draw()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_leave()

func _process(_delta: float) -> void:
	if _bracket_view.visible:
		_bracket_view.queue_redraw()

# ---------------------------------------------------------------- textos

func _title_text() -> String:
	match cup.stage:
		Cup.Stage.GROUPS:
			return "Fase de grupos · Jornada %d de %d" % [cup.matchday + 1, Cup.MATCHDAYS]
		Cup.Stage.DONE:
			return "Copa terminada"
	return cup.stage_title()

func _subtitle_text() -> String:
	var g := cup.group_of(cup.user)
	match cup.stage:
		Cup.Stage.GROUPS:
			return "Grupos de cuatro a una vuelta · pasan los dos primeros · tu grupo: %s" % Cup.GROUP_LETTERS[g]
		Cup.Stage.DONE:
			if cup.champion() == cup.user:
				return "¡%s gana la %s!" % [_name(cup.user), Cup.TITLE]
			return "Campeón: %s · %s: %s" % [_name(cup.champion()), _name(cup.user), cup.user_finish().to_lower()]
	return "Eliminatorias a partido único · si hay empate, penaltis"

func _name(t: int) -> String:
	return str(cup.teams[t]["name"]) if t >= 0 else "—"

func _short(t: int) -> String:
	return str(cup.teams[t]["short"])

func _badge(t: int, size_px: float) -> TeamBadge:
	var b := TeamBadge.new(size_px)
	b.set_team(cup.teams[t], kit_for.call(t))
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b

func _cell(text: String, size: int, color: Color, width: float, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := UiKit.label(text, size, color)
	l.custom_minimum_size = Vector2(width, 0)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

# ---------------------------------------------------------------- grupos

func _build_groups() -> void:
	_groups_view = GridContainer.new()
	_groups_view.columns = 2 if cup.groups.size() > 1 else 1
	_groups_view.add_theme_constant_override("h_separation", 24)
	_groups_view.add_theme_constant_override("v_separation", 14)
	_groups_view.position = Vector2(60, TOP)
	add_child(_groups_view)
	_draw_items.clear()
	for pot in 4:
		_draw_items.append([])
	for g in cup.groups.size():
		_groups_view.add_child(_group_panel(g))

func _group_panel(g: int) -> Control:
	var mine := cup.group_of(cup.user) == g
	var panel := PanelContainer.new()
	var style := UiKit.box(UiKit.BG, 12.0)
	if mine:
		style.border_color = Color(UiKit.ACCENT, 0.55)
		style.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(566, 0)
	var col := UiKit.vbox(3)
	panel.add_child(col)

	var head := UiKit.hbox(0)
	col.add_child(head)
	var title := UiKit.label("Grupo %s" % Cup.GROUP_LETTERS[g], 18, UiKit.ACCENT if mine else UiKit.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	for h: String in ["PJ", "G", "E", "P", "DG"]:
		head.add_child(_cell(h, 13, UiKit.DIM, STAT_W))
	head.add_child(_cell("Pts", 13, UiKit.DIM, PTS_W))

	# Antes de la primera jornada, los equipos van en el orden del sorteo (un bombo por fila).
	var rows := cup.standings(g)
	var draw_order: Array = cup.groups[g]
	if cup.matchdays_played() == 0:
		var by_team := {}
		for r in rows:
			by_team[int(r["team"])] = r
		rows.clear()
		for t: int in draw_order:
			rows.append(by_team[t])
	var decided := cup.stage != Cup.Stage.GROUPS
	for pos in rows.size():
		var row := _team_row(pos, rows[pos], decided)
		col.add_child(row)
		var pot := draw_order.find(int(rows[pos]["team"]))
		(_draw_items[pot] as Array).append(row.get_child(row.get_child_count() - 1))

	var played := cup.matchdays_played()
	if played > 0:
		col.add_child(_results_line("J%d" % played, cup.matchday_results(g, played - 1), true))
	if cup.stage == Cup.Stage.GROUPS:
		col.add_child(_results_line("J%d" % (cup.matchday + 1), cup.fixtures(g, cup.matchday), false))
	return panel

# Fila de la clasificación. El contenido va en un hijo libre para poder deslizarlo en el sorteo.
func _team_row(pos: int, data: Dictionary, decided: bool) -> Control:
	var t := int(data["team"])
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0, ROW_H)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var through := pos < 2 and cup.matchdays_played() > 0
	if through or t == cup.user:
		var bg := ColorRect.new()
		bg.color = Color(UiKit.ACCENT, 0.13) if t == cup.user else Color(UiKit.TEAL, 0.08)
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(bg)
	if through:
		var bar := ColorRect.new()
		bar.color = UiKit.TEAL
		bar.position = Vector2(0, 3)
		bar.size = Vector2(3, ROW_H - 6)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(bar)
	var content := UiKit.hbox(8)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(content)
	content.add_child(_cell(str(pos + 1), 15, UiKit.DIM, 22))
	content.add_child(_badge(t, 24.0))
	var out := decided and pos >= 2
	var name_color := UiKit.ACCENT if t == cup.user else (UiKit.DIM if out else UiKit.TEXT)
	var n := _cell(_name(t), 17, name_color, 0, HORIZONTAL_ALIGNMENT_LEFT)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.clip_text = true
	content.add_child(n)
	var dg := int(data["gf"]) - int(data["gc"])
	for v: String in [str(data["pj"]), str(data["g"]), str(data["e"]), str(data["p"]), ("+%d" % dg) if dg > 0 else str(dg)]:
		content.add_child(_cell(v, 15, UiKit.DIM if out else UiKit.TEXT, STAT_W))
	content.add_child(_cell(str(data["pts"]), 17, UiKit.DIM if out else UiKit.ACCENT, PTS_W))
	return holder

# «J2 resultados · BRA 2-1 MAR   ESP 0-0 SEN» o «J3 próxima · BRA - SEN   MAR - ESP».
func _results_line(caption: String, items: Array, results: bool) -> Label:
	var parts: Array[String] = []
	for item: Variant in items:
		if results:
			var r := item as Dictionary
			var sc: Array = r["score"]
			parts.append("%s %d-%d %s" % [_short(int(r["home"])), int(sc[0]), int(sc[1]), _short(int(r["away"]))])
		else:
			var pair := item as Array
			parts.append("%s - %s" % [_short(int(pair[0])), _short(int(pair[1]))])
	var prefix := ("%s resultados" if results else "%s próxima") % caption
	var l := UiKit.label("%s ·  %s" % [prefix, "     ".join(parts)], 14, UiKit.DIM if results else Color(UiKit.TEXT, 0.75))
	l.custom_minimum_size = Vector2(0, 20)
	return l

# ---------------------------------------------------------------- sorteo

func _start_draw() -> void:
	_drawing = true
	for pot_items: Array in _draw_items:
		for item: Control in pot_items:
			item.modulate.a = 0.0
			_slide(-40.0, item)
	_draw_tween = create_tween()
	_draw_tween.tween_interval(0.45)
	for pot in _draw_items.size():
		_draw_tween.tween_callback(_set_subtitle.bind("Sorteo de grupos · Bombo %d" % (pot + 1)))
		for item: Control in _draw_items[pot]:
			_draw_tween.tween_property(item, "modulate:a", 1.0, 0.22)
			_draw_tween.parallel().tween_method(_slide.bind(item), -40.0, 0.0, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_draw_tween.tween_interval(0.1)
		_draw_tween.tween_interval(0.35)
	_draw_tween.tween_callback(_finish_draw)

# Desplaza el contenido de una fila sin cambiar su anchura (va anclado a toda la fila).
func _slide(x: float, item: Control) -> void:
	item.offset_left = x
	item.offset_right = x

func _set_subtitle(text: String) -> void:
	_subtitle.text = text
	_subtitle.add_theme_color_override("font_color", UiKit.ACCENT)

func _finish_draw() -> void:
	if not _drawing:
		return
	_drawing = false
	if _draw_tween != null and _draw_tween.is_valid():
		_draw_tween.kill()
	for pot_items: Array in _draw_items:
		for item: Control in pot_items:
			item.modulate.a = 1.0
			_slide(0.0, item)
	var g := cup.group_of(cup.user)
	var rivals: Array[String] = []
	for t: int in cup.groups[g]:
		if t != cup.user:
			rivals.append(_name(t))
	_subtitle.text = "Sorteo hecho · %s, en el Grupo %s con %s" % [_name(cup.user), Cup.GROUP_LETTERS[g], ", ".join(rivals)]
	_subtitle.add_theme_color_override("font_color", UiKit.TEXT)
	_focus_default()

# ---------------------------------------------------------------- cuadro

func _show_bracket(on: bool) -> void:
	_groups_view.visible = not on
	_bracket_view.visible = on
	_toggle.text = "◀  Grupos" if on else "Cuadro final  ▶"

func _build_bracket() -> void:
	_bracket_view = Control.new()
	_bracket_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bracket_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bracket_view.draw.connect(_draw_bracket_lines)
	add_child(_bracket_view)
	var n := cup.knockout_rounds()
	var first := 1 << (n - 1)
	var height := 462.0
	var x0 := 60.0 + (3 - n) * (BOX_W + BOX_GAP) * 0.5
	_boxes.clear()
	var centers: Array = []
	for r in n:
		var count := first >> r
		var col: Array = []
		var cs: Array[float] = []
		for i in count:
			var cy := TOP + height * (i + 0.5) / count
			if r > 0:
				cy = (float(centers[r - 1][i * 2]) + float(centers[r - 1][i * 2 + 1])) * 0.5
			cs.append(cy)
			var box := _match_box(r, i)
			box.position = Vector2(x0 + r * (BOX_W + BOX_GAP), cy - BOX_H * 0.5)
			_bracket_view.add_child(box)
			col.append(box)
		centers.append(cs)
		_boxes.append(col)
	_champ_box = _champion_box()
	_bracket_view.add_child(_champ_box)
	_champ_box.position = Vector2(x0 + n * (BOX_W + BOX_GAP), float(centers[n - 1][0]) - 84.0)

func _match_box(r: int, i: int) -> Control:
	var pair: Array = []
	var result: Variant = null
	if r < cup.rounds.size():
		pair = cup.rounds[r][i]
		if r < cup.round_results.size():
			result = cup.round_results[r][i]
	var box := PanelContainer.new()
	var style := UiKit.box(UiKit.BG, 8.0)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	if pair.has(cup.user) and result == null:
		style.border_color = UiKit.ACCENT
		style.set_border_width_all(2)
	box.add_theme_stylebox_override("panel", style)
	box.custom_minimum_size = Vector2(BOX_W, BOX_H)
	var col := UiKit.vbox(4)
	box.add_child(col)
	col.add_child(UiKit.label(cup.match_caption(r, i), 13, UiKit.DIM))
	for side in 2:
		var row := UiKit.hbox(8)
		row.custom_minimum_size = Vector2(0, 26)
		col.add_child(row)
		if pair.size() < 2:
			row.add_child(UiKit.spacer(29, 0))
			row.add_child(_cell(cup.slot_label(r, i, side), 15, Color(UiKit.DIM, 0.8), 0, HORIZONTAL_ALIGNMENT_LEFT))
			continue
		var t := int(pair[side])
		row.add_child(_badge(t, 24.0))
		var won := result is Dictionary and int((result as Dictionary)["winner"]) == t
		var lost := result is Dictionary and not won
		var color := UiKit.ACCENT if t == cup.user else (UiKit.DIM if lost else UiKit.TEXT)
		var n := _cell(_name(t), 17, color, 0, HORIZONTAL_ALIGNMENT_LEFT)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.clip_text = true
		row.add_child(n)
		if result is Dictionary:
			var res := result as Dictionary
			var pens: Array = res["pens"]
			if pens.size() == 2:
				row.add_child(_cell("(%d)" % int(pens[side]), 14, UiKit.DIM, 28))
			row.add_child(_cell(str((res["score"] as Array)[side]), 19, UiKit.TEXT if won else UiKit.DIM, 22))
	return box

func _champion_box() -> Control:
	var box := PanelContainer.new()
	var style := UiKit.box(UiKit.CARD, 16.0)
	style.border_color = UiKit.ACCENT
	style.border_width_top = 3
	box.add_theme_stylebox_override("panel", style)
	box.custom_minimum_size = Vector2(214, 168)
	var col := UiKit.vbox(10)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(col)
	var cap := UiKit.label("Campeón", 16, UiKit.ACCENT)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(cap)
	var winner := cup.champion()
	if winner >= 0:
		var badge := _badge(winner, 62.0)
		badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(badge)
		var n := UiKit.label(_name(winner), 22, UiKit.TEXT, 3)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(n)
	else:
		var n := UiKit.label("Por decidir", 19, UiKit.DIM)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(n)
	return box

# Líneas del cuadro: de cada partido al siguiente. El camino del equipo del jugador, en ámbar.
func _draw_bracket_lines() -> void:
	var plain := Color(1, 1, 1, 0.26)
	var mine := Color(UiKit.ACCENT, 0.85)
	for r in range(1, _boxes.size()):
		for i in (_boxes[r] as Array).size():
			var to := (_boxes[r][i] as Control).get_rect()
			var b := Vector2(to.position.x, to.get_center().y)
			for k in 2:
				var from := (_boxes[r - 1][i * 2 + k] as Control).get_rect()
				var a := Vector2(from.end.x, from.get_center().y)
				var mid := (a.x + b.x) * 0.5
				var color := mine if _winner_of(r - 1, i * 2 + k) == cup.user else plain
				_bracket_view.draw_polyline(PackedVector2Array([a, Vector2(mid, a.y), Vector2(mid, b.y), b]), color, 2.0)
	var last := _boxes.size() - 1
	var f := (_boxes[last][0] as Control).get_rect()
	var c := _champ_box.get_rect()
	var color := mine if _winner_of(last, 0) == cup.user else plain
	_bracket_view.draw_line(Vector2(f.end.x, f.get_center().y), Vector2(c.position.x, f.get_center().y), color, 2.0)

func _winner_of(r: int, i: int) -> int:
	if r >= cup.round_results.size():
		return -1
	return int((cup.round_results[r][i] as Dictionary)["winner"])

# ---------------------------------------------------------------- pie: próximo partido y botones

func _build_footer() -> void:
	var info := UiKit.panel(UiKit.BG, 14.0)
	info.position = Vector2(60, 612)
	info.custom_minimum_size = Vector2(700, 0)
	add_child(info)
	var col := UiKit.vbox(4)
	info.add_child(col)
	var next := cup.next_user_match()
	if not next.is_empty():
		var caption := cup.round_title()
		if cup.stage == Cup.Stage.GROUPS:
			caption += " · Grupo %s" % Cup.GROUP_LETTERS[cup.group_of(cup.user)]
		col.add_child(UiKit.label("Próximo partido · %s" % caption, 14, UiKit.DIM))
		var row := UiKit.hbox(10)
		col.add_child(row)
		row.add_child(_badge(int(next[0]), 28.0))
		row.add_child(_cell(_name(int(next[0])), 20, UiKit.ACCENT, 0, HORIZONTAL_ALIGNMENT_LEFT))
		row.add_child(_cell("contra", 15, UiKit.DIM, 0))
		row.add_child(_badge(int(next[1]), 28.0))
		row.add_child(_cell(_name(int(next[1])), 20, UiKit.TEXT, 0, HORIZONTAL_ALIGNMENT_LEFT))
	else:
		var won := cup.champion() == cup.user
		col.add_child(UiKit.label("Tu copa", 14, UiKit.DIM))
		var row := UiKit.hbox(10)
		col.add_child(row)
		row.add_child(_badge(cup.user, 28.0))
		row.add_child(_cell("%s · %s" % [_name(cup.user), cup.user_finish()], 20, UiKit.ACCENT if won else UiKit.TEXT, 0, HORIZONTAL_ALIGNMENT_LEFT))

	var buttons := UiKit.hbox(14)
	add_child(buttons)
	if cup.finished():
		_leave_b = UiKit.primary_button("Menú principal", 20, 230.0)
	else:
		_leave_b = UiKit.button("Abandonar copa", 18, 190.0, 46.0)
		_leave_b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_leave_b.pressed.connect(_on_leave)
	buttons.add_child(_leave_b)
	if not next.is_empty():
		_go = UiKit.primary_button("%s  ▶" % cup.play_label(), 20, 230.0)
		_go.pressed.connect(func() -> void: play.emit())
		buttons.add_child(_go)
	buttons.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 40)
	buttons.position.y -= 4.0

# Abandonar a mitad de copa pide confirmación (se pierde la copa).
func _on_leave() -> void:
	if cup.finished() or _confirm_leave:
		leave.emit()
		return
	_confirm_leave = true
	_leave_b.text = "¿Seguro? Pulsa otra vez"
	_leave_b.grab_focus()
