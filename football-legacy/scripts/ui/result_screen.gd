extends Control
class_name ResultScreen

# Final del partido: marcador con escudos, goleadores con su minuto y estadísticas básicas.

signal chosen(key: String)

var title := "Final del partido"
var names: Array = ["", ""]
var kits: Array = [{}, {}]
var teams: Array = []      # equipos (para la bandera de las selecciones)
var score: Array[int] = [0, 0]
var pens: Array = []
var goals: Array = []      # {side, name, minute, own_goal}
var stats := {}            # "Tiros": [a, b], "Posesión": [a, b] (porcentajes), ...
var buttons: Array = []    # [[texto, clave], ...]; el último es el principal

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.07, 0.6)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var panel := UiKit.panel(UiKit.BG, 28.0)
	panel.custom_minimum_size = Vector2(820, 0)
	add_child(panel)
	var col := UiKit.vbox(14)
	panel.add_child(col)
	var t := UiKit.label(title, 18, UiKit.ACCENT)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(t)

	# Marcador
	var board := UiKit.hbox(18)
	board.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(board)
	for side in 2:
		var team_box := UiKit.vbox(6)
		team_box.custom_minimum_size = Vector2(250, 0)
		var badge := TeamBadge.new(70.0)
		if teams.size() == 2:
			badge.set_team(teams[side], kits[side])
		else:
			badge.set_kit(kits[side])
		badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		team_box.add_child(badge)
		var n := UiKit.label(str(names[side]), 22, UiKit.TEXT)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		team_box.add_child(n)
		if side == 1:
			var mid := UiKit.vbox(2)
			mid.alignment = BoxContainer.ALIGNMENT_CENTER
			var s := UiKit.label("%d - %d" % [score[0], score[1]], 54, UiKit.TEXT, 4)
			s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			mid.add_child(s)
			if pens.size() == 2:
				var p := UiKit.label("Penaltis %d - %d" % [int(pens[0]), int(pens[1])], 18, UiKit.ACCENT)
				p.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				mid.add_child(p)
			board.add_child(mid)
		board.add_child(team_box)

	# Goleadores, cada uno bajo su equipo
	var scorers := UiKit.hbox(18)
	scorers.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(scorers)
	for side in 2:
		var list := UiKit.vbox(2)
		list.custom_minimum_size = Vector2(330, 0)
		for g: Dictionary in goals:
			if int(g["side"]) != side:
				continue
			var text := "%s  %d'" % [str(g["name"]), int(g["minute"])]
			if g.get("own_goal", false):
				text += " (p.p.)"
			var l := UiKit.label(text, 16, UiKit.TEXT)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if side == 0 else HORIZONTAL_ALIGNMENT_LEFT
			list.add_child(l)
		scorers.add_child(list)
		if side == 0:
			scorers.add_child(UiKit.spacer(60, 0))

	# Estadísticas
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 30)
	grid.add_theme_constant_override("v_separation", 6)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(grid)
	for key: String in stats:
		var pair: Array = stats[key]
		var a := UiKit.label(str(pair[0]), 18, UiKit.TEXT)
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		a.custom_minimum_size = Vector2(120, 0)
		grid.add_child(a)
		var k := UiKit.label(key, 16, UiKit.DIM)
		k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		k.custom_minimum_size = Vector2(150, 0)
		grid.add_child(k)
		var b := UiKit.label(str(pair[1]), 18, UiKit.TEXT)
		b.custom_minimum_size = Vector2(120, 0)
		grid.add_child(b)

	var row := UiKit.hbox(14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(UiKit.spacer(0, 4))
	col.add_child(row)
	var last: Button = null
	for i in buttons.size():
		var item: Array = buttons[i]
		var key := str(item[1])
		var b: Button
		if i == buttons.size() - 1:
			b = UiKit.primary_button(str(item[0]), 20, 220.0)
		else:
			b = UiKit.button(str(item[0]), 18, 200.0, 46.0)
			b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.pressed.connect(func() -> void: chosen.emit(key))
		row.add_child(b)
		last = b
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	if last != null:
		last.grab_focus.call_deferred()
