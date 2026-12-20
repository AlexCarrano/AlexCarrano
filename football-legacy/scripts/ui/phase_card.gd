extends Control
class_name PhaseCard

# Presentación de cada partido de la copa: el título de la fase, las dos selecciones que
# entran desde los lados con su bandera y su camino hasta aquí, y el estadio. Intro (o un clic)
# completa la animación y, una vez completa, continúa; Escape vuelve al cuadro.

signal done
signal back

var cup: Cup
var home := 0
var away := 1
var kit_for: Callable
var venue := ""                # «Estadio Olímpico Sierra · Noche»

var _colors: Array[Color] = [Color.WHITE, Color.WHITE]
var _final := false
var _tween: Tween
var _finished := false
var _time := 0.0
var _head: Label
var _title: Label
var _sub: Label
var _blocks: Array[Control] = []
var _vs: Label
var _venue: Label
var _note: Label
var _prompt: Label

func setup(p_cup: Cup, p_home: int, p_away: int, p_kit_for: Callable, p_venue: String) -> void:
	cup = p_cup
	home = p_home
	away = p_away
	kit_for = p_kit_for
	venue = p_venue

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_final = cup.is_final()
	for side in 2:
		var kit: Dictionary = kit_for.call(home if side == 0 else away)
		_colors[side] = kit.get("primary", Color.WHITE)

	_head = _centered(UiKit.label(Cup.TITLE.to_upper(), 18, UiKit.ACCENT, 3), Vector2(640, 72))
	var title_text: String
	var sub_text: String
	var note_text: String
	match cup.stage:
		Cup.Stage.GROUPS:
			title_text = "FASE DE GRUPOS"
			sub_text = "Jornada %d de %d · Grupo %s" % [cup.matchday + 1, Cup.MATCHDAYS, Cup.GROUP_LETTERS[cup.group_of(home)]]
			note_text = "Pasan a cuartos los dos primeros de cada grupo"
		Cup.Stage.QUARTERS:
			title_text = "CUARTOS DE FINAL"
			sub_text = "Partido único · el que gane, a semifinales"
			note_text = "Si hay empate, penaltis"
		Cup.Stage.SEMIS:
			title_text = "SEMIFINAL"
			sub_text = "A un paso de la final"
			note_text = "Si hay empate, penaltis"
		_:
			title_text = "LA GRAN FINAL"
			sub_text = "El campeón levanta la Copa Legacy"
			note_text = "Si hay empate, penaltis"
	_title = _centered(UiKit.label(title_text, 62 if _final else 54, UiKit.ACCENT if _final else UiKit.TEXT, 6), Vector2(640, 132))
	_sub = _centered(UiKit.label(sub_text, 22, UiKit.TEXT if _final else UiKit.ACCENT, 3), Vector2(640, 190))

	for side in 2:
		var t := home if side == 0 else away
		var block := UiKit.vbox(10)
		block.alignment = BoxContainer.ALIGNMENT_CENTER
		var badge := TeamBadge.new(104.0)
		badge.set_team(cup.teams[t], kit_for.call(t))
		badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		block.add_child(badge)
		var n := UiKit.label(str(cup.teams[t]["name"]), 36, UiKit.ACCENT if t == cup.user else UiKit.TEXT, 5)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		block.add_child(n)
		var info := UiKit.label(cup.team_path(t), 16, UiKit.DIM, 3)
		info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		block.add_child(info)
		_blocks.append(_centered(block, Vector2(330.0 if side == 0 else 950.0, 362.0)))
	_vs = _centered(UiKit.label("VS", 58, UiKit.ACCENT, 6), Vector2(640, 352))
	_venue = _centered(UiKit.label(venue, 21, UiKit.TEXT, 3), Vector2(640, 528))
	_note = _centered(UiKit.label(note_text, 16, UiKit.DIM, 3), Vector2(640, 560))
	_prompt = _centered(UiKit.label("Pulsa Intro para continuar", 18, UiKit.DIM, 3), Vector2(640, 650))
	_animate()

# Coloca un control libre centrado en un punto (y deja su pivote en el centro para escalarlo).
func _centered(c: Control, center: Vector2) -> Control:
	add_child(c)
	c.size = c.get_combined_minimum_size()
	c.position = center - c.size * 0.5
	c.pivot_offset = c.size * 0.5
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _animate() -> void:
	modulate.a = 0.0
	for c: Control in [_head, _title, _sub, _vs, _venue, _note, _prompt]:
		c.modulate.a = 0.0
	_title.scale = Vector2(1.3, 1.3)
	_vs.scale = Vector2(2.4, 2.4)
	var targets: Array[float] = []
	for side in 2:
		targets.append(_blocks[side].position.x)
		_blocks[side].position.x += -640.0 if side == 0 else 640.0
		_blocks[side].modulate.a = 0.0
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, 0.25)
	_tween.tween_property(_head, "modulate:a", 1.0, 0.3).set_delay(0.1)
	_tween.tween_property(_title, "modulate:a", 1.0, 0.3).set_delay(0.25)
	_tween.tween_property(_title, "scale", Vector2.ONE, 0.4).set_delay(0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_sub, "modulate:a", 1.0, 0.3).set_delay(0.5)
	for side in 2:
		_tween.tween_property(_blocks[side], "position:x", targets[side], 0.5).set_delay(0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tween.tween_property(_blocks[side], "modulate:a", 1.0, 0.3).set_delay(0.6)
	_tween.tween_property(_vs, "modulate:a", 1.0, 0.2).set_delay(1.05)
	_tween.tween_property(_vs, "scale", Vector2.ONE, 0.35).set_delay(1.05).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_venue, "modulate:a", 1.0, 0.3).set_delay(1.3)
	_tween.tween_property(_note, "modulate:a", 1.0, 0.3).set_delay(1.4)
	_tween.chain().tween_callback(func() -> void: _finished = true)

func _process(delta: float) -> void:
	_time += delta
	if _finished:
		_prompt.modulate.a = 0.55 + 0.45 * sin(_time * 4.0)
	queue_redraw()

func _input(event: InputEvent) -> void:
	var click := event is InputEventMouseButton and (event as InputEventMouseButton).pressed
	if event.is_action_pressed("ui_accept") or click:
		get_viewport().set_input_as_handled()
		if _finished:
			done.emit()
		elif _tween != null and _tween.is_valid():
			_tween.custom_step(10.0)
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back.emit()

# Fondo: velo oscuro, una franja central con los colores de los dos equipos, rayos diagonales
# que se deslizan despacio y filetes dorados (más gruesos en la final).
func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.012, 0.02, 0.05, 0.86))
	var top := h * 0.32
	var bottom := h * 0.68
	var mid := Color(0.02, 0.03, 0.07, 0.25)
	for side in 2:
		var c := _colors[side].darkened(0.35)
		c.a = 0.62
		var x_out := 0.0 if side == 0 else w
		var x_in := w * 0.5
		draw_polygon(PackedVector2Array([Vector2(x_out, top), Vector2(x_in, top), Vector2(x_in, bottom), Vector2(x_out, bottom)]),
			PackedColorArray([c, mid, mid, c]))
	var ray := Color(1.0, 0.85, 0.45, 0.06) if _final else Color(1, 1, 1, 0.035)
	for i in 7:
		var x := fmod(i * 230.0 + _time * (28.0 + i * 4.0), w + 400.0) - 200.0
		var rw := 40.0 + (i % 3) * 45.0
		draw_colored_polygon(PackedVector2Array([Vector2(x, 0), Vector2(x + rw, 0), Vector2(x + rw - 260.0, h), Vector2(x - 260.0, h)]), ray)
	var gold := Color(UiKit.ACCENT, 0.9)
	var line_w := 3.0 if _final else 2.0
	draw_line(Vector2(0, top), Vector2(w, top), gold, line_w)
	draw_line(Vector2(0, bottom), Vector2(w, bottom), gold, line_w)
	if _head != null:
		var hy := _head.position.y + _head.size.y * 0.5
		var half := _head.size.x * 0.5 + 18.0
		var c := Color(UiKit.ACCENT, 0.7 * _head.modulate.a)
		draw_line(Vector2(w * 0.5 - half - 220.0, hy), Vector2(w * 0.5 - half, hy), c, 2.0)
		draw_line(Vector2(w * 0.5 + half, hy), Vector2(w * 0.5 + half + 220.0, hy), c, 2.0)
