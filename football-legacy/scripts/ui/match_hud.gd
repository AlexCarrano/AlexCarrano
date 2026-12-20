extends Control
class_name MatchHud

# Rótulos del partido: marcador con escudos y reloj arriba a la izquierda, avisos arriba al
# centro, radar abajo en el centro, ficha del jugador controlado (puesto, nombre, energía y
# potencia) abajo a la izquierda y el nombre con una flecha encima del jugador controlado.

var game: Node
var show_names := true

var _badges: Array[TeamBadge] = []
var _shorts: Array[Label] = []
var _score: Label
var _clock: Label
var _half: Label
var _message: Label
var _message_time := 0.0
var _tag: PanelContainer
var _tag_label: Label
var _name: Label
var _stamina: ProgressBar
var _power: ProgressBar
var _card: PanelContainer
var radar: Radar
var _overlay: Control

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)

	# Marcador
	var board := HBoxContainer.new()
	board.position = Vector2(22, 18)
	board.add_theme_constant_override("separation", 0)
	add_child(board)
	var left := UiKit.panel(Color(0.03, 0.05, 0.1, 0.9), 8.0)
	board.add_child(left)
	var row := UiKit.hbox(10)
	left.add_child(row)
	for side in 2:
		var badge := TeamBadge.new(30.0)
		var short := UiKit.label("", 20, UiKit.TEXT)
		_badges.append(badge)
		_shorts.append(short)
		if side == 0:
			row.add_child(badge)
			row.add_child(short)
			_score = UiKit.label("0 - 0", 22, UiKit.TEXT)
			var score_box := PanelContainer.new()
			var sb := UiKit.box(Color(1, 1, 1, 0.1), 2.0, 3)
			sb.content_margin_left = 10.0
			sb.content_margin_right = 10.0
			score_box.add_theme_stylebox_override("panel", sb)
			score_box.add_child(_score)
			row.add_child(score_box)
		else:
			row.add_child(short)
			row.add_child(badge)
	var right := UiKit.panel(Color(UiKit.ACCENT.r * 0.2, UiKit.ACCENT.g * 0.16, 0.04, 0.92), 8.0)
	board.add_child(right)
	var clock_row := UiKit.hbox(6)
	right.add_child(clock_row)
	_half = UiKit.label("1T", 15, UiKit.ACCENT)
	_half.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	clock_row.add_child(_half)
	_clock = UiKit.label("00:00", 22, UiKit.TEXT)
	clock_row.add_child(_clock)

	# Avisos
	_message = UiKit.label("", 26, UiKit.TEXT, 5)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_message.position.y = 84
	add_child(_message)

	# Radar centrado abajo
	radar = Radar.new()
	radar.size = Vector2(250, 150)
	radar.position = Vector2((1280 - 250) / 2.0, 720 - 150 - 14)
	radar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(radar)

	# Ficha del jugador controlado
	_card = UiKit.panel(Color(0.03, 0.05, 0.1, 0.88), 8.0)
	_card.position = Vector2(22, 720 - 78)
	_card.custom_minimum_size = Vector2(330, 0)
	add_child(_card)
	var col := UiKit.vbox(5)
	_card.add_child(col)
	var top := UiKit.hbox(10)
	col.add_child(top)
	_tag = PanelContainer.new()
	_tag.custom_minimum_size = Vector2(52, 0)
	_tag_label = UiKit.label("", 16, Color.WHITE)
	_tag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tag.add_child(_tag_label)
	top.add_child(_tag)
	_name = UiKit.label("", 20, UiKit.TEXT)
	top.add_child(_name)
	_stamina = _bar(UiKit.TEAL, 330.0, 6.0)
	col.add_child(_stamina)
	_power = _bar(UiKit.ACCENT, 330.0, 8.0)
	_power.visible = false
	col.add_child(_power)

	var help := UiKit.label("%s: pausa y controles" % Controls.key_text("pause"), 13, UiKit.DIM, 3)
	help.position = Vector2(1280 - 170, 720 - 26)
	add_child(help)

func _bar(color: Color, w: float, h: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(w, h)
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.add_theme_stylebox_override("background", UiKit.box(Color(1, 1, 1, 0.1), 0.0, 2))
	bar.add_theme_stylebox_override("fill", UiKit.box(color, 0.0, 2))
	return bar

func set_teams(kits: Array, shorts: Array, teams: Array = []) -> void:
	for side in 2:
		if teams.size() == 2:
			_badges[side].set_team(teams[side], kits[side])
		else:
			_badges[side].set_kit(kits[side])
		_shorts[side].text = str(shorts[side])

func show_message(text: String, seconds: float) -> void:
	_message.text = text
	_message_time = seconds
	_message.visible = true

func update_hud(delta: float, score: Array[int], clock_text: String, half: int, selected: Footballer, charge: float, charging: bool) -> void:
	_score.text = "%d - %d" % [score[0], score[1]]
	_clock.text = clock_text
	_half.text = "%dT" % half
	_message_time -= delta
	_message.visible = _message_time > 0.0
	_card.visible = selected != null  # sin jugador humano (CPU contra CPU) no hay ficha
	if selected != null:
		var role := selected.role
		var col := Formations.line_color(role)
		_tag.add_theme_stylebox_override("panel", UiKit.box(col, 2.0, 3))
		_tag_label.text = Formations.tag(role)
		_tag_label.add_theme_color_override("font_color", Color(0.04, 0.05, 0.08) if col.get_luminance() > 0.45 else Color.WHITE)
		_name.text = "%d  %s" % [selected.data.number, selected.data.player_name]
		_stamina.value = selected.stamina
	_power.visible = charging
	_power.value = charge
	_overlay.queue_redraw()

# Apellido para el indicador: «Lionel Messi» → «Messi», «Ángel Di María» → «Di María»;
# si el nombre acaba en número («Jugador 9»), entero.
const NAME_PARTICLES := ["de", "del", "di", "da", "das", "do", "dos", "van", "von", "der", "den", "la", "le", "ter", "ten", "mac"]

static func short_name(full: String) -> String:
	var words := full.strip_edges().split(" ", false)
	if words.size() <= 1 or words[words.size() - 1].is_valid_int():
		return full.strip_edges()
	var first := words.size() - 1
	while first > 1 and words[first - 1].to_lower() in NAME_PARTICLES:
		first -= 1
	return " ".join(words.slice(first))

func _draw_overlay() -> void:
	if game == null or not show_names:
		return
	var sel: Footballer = game.get("selected")
	var cam: Camera3D = game.get("camera")
	if sel == null or cam == null or not sel.visible:
		return
	var close_blend: float = game.get("close_blend")
	if close_blend > 0.05:  # en el primer plano del gol sobra
		return
	var head := sel.global_position + Vector3.UP * (PlayerVisual.BASE_HEIGHT * sel.look.height_scale + 0.12)
	if cam.is_position_behind(head):
		return
	var p := cam.unproject_position(head) - Vector2(0, 10)
	var font := get_theme_default_font()
	var text := short_name(sel.data.player_name)
	var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 17)
	# Si el jugador se sale de la imagen, el nombre se queda en el borde con una flecha
	# lateral que señala hacia él.
	var area := _overlay.size
	var q := Vector2(clampf(p.x, ts.x / 2.0 + 24.0, area.x - ts.x / 2.0 - 24.0), clampf(p.y, 40.0, area.y - 12.0))
	var base := q + Vector2(-ts.x / 2.0, -16.0)
	_overlay.draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 4, Color(0, 0, 0, 0.85))
	_overlay.draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
	var tri := PackedVector2Array([q + Vector2(-7, -9), q + Vector2(7, -9), q])
	if p.x > q.x + 1.0 or p.x < q.x - 1.0:
		var side := signf(p.x - q.x)
		var c := Vector2(q.x + side * (ts.x / 2.0 + 7.0), q.y - 22.0)
		tri = PackedVector2Array([c + Vector2(0, -7), c + Vector2(side * 10.0, 0), c + Vector2(0, 7)])
	_overlay.draw_colored_polygon(tri, UiKit.ACCENT)
	_overlay.draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(0, 0, 0, 0.7), 1.5, true)
