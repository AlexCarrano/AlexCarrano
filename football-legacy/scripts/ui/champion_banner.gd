extends Control
class_name ChampionBanner

# Rótulos de la entrega del trofeo: franjas de cine arriba y abajo y, cuando el capitán levanta
# la copa, un rótulo en el tercio inferior con la bandera y el nombre del campeón. Antes de
# eso, Intro adelanta al momento de levantarla; después, continúa al cuadro de la copa.

signal continue_pressed
signal skip

var team: Dictionary = {}
var kit: Dictionary = {}
var user_won := true
var user_team: Dictionary = {}

var _strip: Control
var _prompt: Label
var _bars: Array[ColorRect] = []
var _shown := false
var _time := 0.0

func setup(p_team: Dictionary, p_kit: Dictionary, p_user_won: bool, p_user_team: Dictionary) -> void:
	team = p_team
	kit = p_kit
	user_won = p_user_won
	user_team = p_user_team

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for top: bool in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color(0, 0, 0, 0.92)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_right = 1.0
		if top:
			bar.offset_bottom = 54.0
			bar.position.y = -54.0
		else:
			bar.anchor_top = 1.0
			bar.anchor_bottom = 1.0
			bar.offset_top = -54.0
			bar.position.y = 720.0
		add_child(bar)
		_bars.append(bar)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_bars[0], "position:y", 0.0, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_bars[1], "position:y", 720.0 - 54.0, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	_strip = Control.new()
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.position = Vector2(0, 470)
	_strip.size = Vector2(1280, 150)
	_strip.draw.connect(_draw_strip)
	_strip.modulate.a = 0.0
	add_child(_strip)
	var row := UiKit.hbox(26)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_child(row)
	var badge := TeamBadge.new(86.0)
	badge.set_team(team, kit)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(badge)
	var col := UiKit.vbox(0)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(col)
	col.add_child(UiKit.label("%s · CAMPEÓN" % Cup.TITLE.to_upper(), 16, UiKit.ACCENT, 3))
	col.add_child(UiKit.label("¡CAMPEONES!", 54, UiKit.ACCENT, 6))
	col.add_child(UiKit.label(str(team.get("name", "")), 28, UiKit.TEXT, 4))
	if not user_won and not user_team.is_empty():
		col.add_child(UiKit.label("%s, subcampeón" % str(user_team.get("name", "")), 16, UiKit.DIM, 3))

	_prompt = UiKit.label("Intro: ver la entrega", 17, UiKit.DIM, 3)
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_prompt)
	_place_prompt()

func _place_prompt() -> void:
	_prompt.size = _prompt.get_combined_minimum_size()
	_prompt.position = Vector2((1280.0 - _prompt.size.x) * 0.5, 720.0 - 27.0 - _prompt.size.y * 0.5)

# El capitán acaba de levantar la copa: entra el rótulo.
func reveal() -> void:
	if _shown:
		return
	_shown = true
	_strip.position.x = -220.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_strip, "modulate:a", 1.0, 0.35).set_delay(0.25)
	tw.tween_property(_strip, "position:x", 0.0, 0.55).set_delay(0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_prompt.text = "Pulsa Intro para continuar"
	_place_prompt()

func _process(delta: float) -> void:
	_time += delta
	_prompt.modulate.a = 0.6 + 0.4 * sin(_time * 3.5)
	_strip.queue_redraw()

func _input(event: InputEvent) -> void:
	var click := event is InputEventMouseButton and (event as InputEventMouseButton).pressed
	if event.is_action_pressed("ui_accept") or click:
		get_viewport().set_input_as_handled()
		if _shown:
			continue_pressed.emit()
		else:
			skip.emit()

# Fondo del rótulo: banda oscura que se difumina hacia los lados, con filetes dorados.
func _draw_strip() -> void:
	var w := _strip.size.x
	var h := _strip.size.y
	var solid := Color(0.02, 0.035, 0.08, 0.78)
	var clear := Color(0.02, 0.035, 0.08, 0.0)
	for side in 2:
		var x_out := 0.0 if side == 0 else w
		var x_in := w * 0.5
		var x_mid := w * (0.22 if side == 0 else 0.78)
		_strip.draw_polygon(PackedVector2Array([Vector2(x_out, 0), Vector2(x_mid, 0), Vector2(x_mid, h), Vector2(x_out, h)]),
			PackedColorArray([clear, solid, solid, clear]))
		_strip.draw_rect(Rect2(Vector2(minf(x_mid, x_in), 0), Vector2(absf(x_in - x_mid), h)), solid)
	var gold := Color(UiKit.ACCENT, 0.9)
	var shimmer := 0.5 + 0.5 * sin(_time * 2.0)
	for y: float in [0.0, h]:
		_strip.draw_line(Vector2(w * 0.12, y), Vector2(w * 0.88, y), Color(gold, 0.55 + 0.35 * shimmer), 2.0)
