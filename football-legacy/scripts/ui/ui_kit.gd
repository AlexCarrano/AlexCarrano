extends RefCounted
class_name UiKit

# Estilo común de los menús: paneles azul noche, acento ámbar y botones con barra lateral al
# tener el foco. Todo se crea por código para no depender de escenas ni de temas externos.

const BG := Color(0.035, 0.06, 0.12, 0.93)
const CARD := Color(0.075, 0.11, 0.2, 0.96)
const CARD_HI := Color(0.12, 0.17, 0.29, 0.98)
const ACCENT := Color(1.0, 0.77, 0.2)
const TEAL := Color(0.2, 0.78, 0.72)
const TEXT := Color(0.94, 0.95, 0.97)
const DIM := Color(0.6, 0.66, 0.77)
const BAD := Color(0.95, 0.36, 0.3)

static func box(color: Color, margin := 16.0, radius := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_content_margin_all(margin)
	s.set_corner_radius_all(radius)
	return s

static func panel(color := BG, margin := 18.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(color, margin))
	return p

static func label(text: String, size := 16, color := TEXT, outline := 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline > 0:
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		l.add_theme_constant_override("outline_size", outline)
	return l

static func vbox(separation := 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", separation)
	return v

static func hbox(separation := 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", separation)
	return h

static func spacer(w := 0.0, h := 0.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

# Botón del menú: fondo oscuro, más claro al pasar por encima y barra ámbar con el foco.
static func button(text: String, size := 18, min_w := 0.0, min_h := 40.0) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color(0.05, 0.06, 0.1))
	b.add_theme_color_override("font_disabled_color", Color(DIM.r, DIM.g, DIM.b, 0.55))
	var normal := box(CARD, 10.0, 4)
	normal.content_margin_left = 16.0
	var hover := box(CARD_HI, 10.0, 4)
	hover.content_margin_left = 16.0
	var pressed := box(ACCENT, 10.0, 4)
	pressed.content_margin_left = 16.0
	var disabled := box(Color(CARD.r, CARD.g, CARD.b, 0.45), 10.0, 4)
	disabled.content_margin_left = 16.0
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_corner_radius_all(4)
	focus.border_width_left = 5
	focus.border_color = ACCENT
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_stylebox_override("focus", focus)
	return b

# Botón principal (ámbar).
static func primary_button(text: String, size := 20, min_w := 0.0) -> Button:
	var b := button(text, size, min_w, 46.0)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var normal := box(ACCENT, 10.0, 4)
	var hover := box(ACCENT.lightened(0.18), 10.0, 4)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_color_override("font_color", Color(0.06, 0.07, 0.12))
	b.add_theme_color_override("font_hover_color", Color(0.06, 0.07, 0.12))
	b.add_theme_color_override("font_focus_color", Color(0.06, 0.07, 0.12))
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_corner_radius_all(4)
	focus.set_border_width_all(2)
	focus.border_color = Color.WHITE
	b.add_theme_stylebox_override("focus", focus)
	return b

# Etiqueta de puesto (DFC, MC...) en una cajita del color de su línea.
static func tag(text: String, color: Color, size := 14, min_w := 46.0) -> PanelContainer:
	var p := PanelContainer.new()
	var s := box(color, 2.0, 3)
	s.content_margin_left = 6.0
	s.content_margin_right = 6.0
	p.add_theme_stylebox_override("panel", s)
	p.custom_minimum_size = Vector2(min_w, 0)
	var l := label(text, size, Color(0.04, 0.05, 0.08) if color.get_luminance() > 0.45 else Color.WHITE)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

# Selector «◀ valor ▶» que cambia con flechas o clic. on_change(índice) se llama al cambiar.
static func stepper(items: Array, index: int, on_change: Callable, width := 220.0) -> HBoxContainer:
	var row := hbox(4)
	var left := button("◀", 16, 40.0, 36.0)
	left.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var value := button(str(items[index]), 16, width, 36.0)
	value.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var right := button("▶", 16, 40.0, 36.0)
	right.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var state := {"i": index}
	var step := func(d: int) -> void:
		state["i"] = posmod(int(state["i"]) + d, items.size())
		value.text = str(items[int(state["i"])])
		on_change.call(int(state["i"]))
	left.pressed.connect(func() -> void: step.call(-1))
	right.pressed.connect(func() -> void: step.call(1))
	value.pressed.connect(func() -> void: step.call(1))
	value.gui_input.connect(func(e: InputEvent) -> void:
		if e.is_action_pressed("ui_left"):
			step.call(-1)
			value.accept_event()
		elif e.is_action_pressed("ui_right"):
			step.call(1)
			value.accept_event()
	)
	left.focus_mode = Control.FOCUS_NONE
	right.focus_mode = Control.FOCUS_NONE
	row.add_child(left)
	row.add_child(value)
	row.add_child(right)
	row.set_meta("value_button", value)
	return row

# Fila «nombre ........ selector» para las opciones.
static func option_row(caption: String, items: Array, index: int, on_change: Callable, label_w := 200.0, value_w := 220.0) -> HBoxContainer:
	var row := hbox(12)
	var l := label(caption, 17, DIM)
	l.custom_minimum_size = Vector2(label_w, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	row.add_child(stepper(items, index, on_change, value_w))
	return row

static func focus_target(row: Control) -> Control:
	if row.has_meta("value_button"):
		return row.get_meta("value_button") as Control
	for c in row.get_children():
		if c is Control and (c as Control).has_meta("value_button"):
			return (c as Control).get_meta("value_button") as Control
	return row
