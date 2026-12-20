extends PanelContainer
class_name ControlsPanel

# Opciones de control: distribución del teclado y del mando, zona muerta del stick y la tabla de
# acciones. Cada casilla se cambia pulsándola y pulsando después la tecla o el botón nuevo; si ya
# lo usaba otra acción, las dos se intercambian. Los cambios se guardan al momento (Controls).

const WAIT_TIME := 6.0

var _content: VBoxContainer
var _key_buttons := {}  # acción -> Button del teclado
var _pad_buttons := {}  # acción -> Button del mando
var _waiting := ""      # acción que espera tecla o botón
var _waiting_pad := false
var _wait_left := 0.0
var _note: Label
var _first: Control

func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.box(UiKit.BG, 20.0))
	_build()

func focus_first() -> void:
	if _first != null:
		_first.grab_focus()

func _build() -> void:
	if _content != null:
		_content.queue_free()
	_key_buttons.clear()
	_pad_buttons.clear()
	_content = UiKit.vbox(9)
	add_child(_content)
	var head := UiKit.hbox(12)
	_content.add_child(head)
	var title := UiKit.label("Controles", 20, UiKit.ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var reset_b := UiKit.button("Restablecer", 15, 0.0, 32.0)
	reset_b.pressed.connect(_on_reset)
	head.add_child(reset_b)

	var key_names: Array = []
	for l: Dictionary in Controls.KEY_LAYOUTS:
		key_names.append(l["name"])
	var pad_names: Array = []
	for l: Dictionary in Controls.PAD_LAYOUTS:
		pad_names.append(l["name"])
	var dz_names: Array = []
	var dz_index := 0
	for i in Controls.DEADZONES.size():
		dz_names.append("%d %%" % roundi(Controls.DEADZONES[i] * 100.0))
		if absf(Controls.DEADZONES[i] - Controls.deadzone) < 0.01:
			dz_index = i
	var on_keys := func(i: int) -> void:
		Controls.set_key_layout(i)
		_refresh()
	var on_pad := func(i: int) -> void:
		Controls.set_pad_layout(i)
		_refresh()
	var on_dz := func(i: int) -> void:
		Controls.set_deadzone(Controls.DEADZONES[i])
	var key_row := UiKit.option_row("Teclado", key_names, Controls.key_layout, on_keys, 170.0, 250.0)
	_content.add_child(key_row)
	_content.add_child(UiKit.option_row("Mando", pad_names, Controls.pad_layout, on_pad, 170.0, 250.0))
	_content.add_child(UiKit.option_row("Zona muerta del stick", dz_names, dz_index, on_dz, 170.0, 250.0))
	_first = UiKit.focus_target(key_row)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 5)
	_content.add_child(grid)
	for h: String in ["Acción", "Teclado", "Mando"]:
		grid.add_child(UiKit.label(h, 14, UiKit.DIM))
	# Mover: una casilla por dirección; el stick izquierdo siempre mueve.
	grid.add_child(_caption("Mover"))
	var moves := UiKit.hbox(4)
	for a: String in ["move_up", "move_left", "move_down", "move_right"]:
		moves.add_child(_bind_button(a, false, 35.0))
	grid.add_child(moves)
	var stick := UiKit.label("Stick / cruceta", 15, UiKit.DIM)
	stick.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	grid.add_child(stick)
	for row: Array in Controls.ACTIONS:
		grid.add_child(_caption(str(row[1])))
		grid.add_child(_bind_button(str(row[0]), false, 152.0))
		grid.add_child(_bind_button(str(row[0]), true, 152.0))
	_note = UiKit.label("", 14, UiKit.DIM)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size = Vector2(560, 40)
	_content.add_child(_note)
	_compact(_content)
	_refresh()

# Botones más bajos que los del resto de menús, para que la tabla quepa entera.
func _compact(node: Node) -> void:
	for c in node.get_children():
		if c is Button:
			var b := c as Button
			b.custom_minimum_size.y = minf(b.custom_minimum_size.y, 30.0)
			for state: String in ["normal", "hover", "pressed", "disabled"]:
				var sb := b.get_theme_stylebox(state) as StyleBoxFlat
				if sb != null:
					sb.content_margin_top = 4.0
					sb.content_margin_bottom = 4.0
		_compact(c)

func _caption(text: String) -> Label:
	var l := UiKit.label(text, 15, UiKit.TEXT)
	l.custom_minimum_size = Vector2(228, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

func _bind_button(action: String, on_pad: bool, width: float) -> Button:
	var b := UiKit.button("", 15, width, 30.0)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.pressed.connect(func() -> void: _start_wait(action, on_pad))
	if on_pad:
		_pad_buttons[action] = b
	else:
		_key_buttons[action] = b
	return b

func _refresh() -> void:
	for a: String in _key_buttons:
		(_key_buttons[a] as Button).text = Controls.key_text(a)
	for a: String in _pad_buttons:
		(_pad_buttons[a] as Button).text = Controls.pad_text(a)
	if _waiting == "":
		var tip := "Pulsa una casilla y después la tecla o el botón nuevo. Si ya lo usaba otra acción, se intercambian."
		if Controls.playstation_pad():
			tip += "\nMando de PlayStation conectado: los botones se nombran como en él."
		_note.text = tip

func _start_wait(action: String, on_pad: bool) -> void:
	_waiting = action
	_waiting_pad = on_pad
	_wait_left = WAIT_TIME
	var b: Button = (_pad_buttons if on_pad else _key_buttons)[action]
	b.text = "Pulsa un botón…" if on_pad else "Pulsa una tecla…"
	_note.text = "Esc cancela." if not on_pad else "Esc (en el teclado) cancela. Valen los botones, la cruceta y los gatillos."

func _finish() -> void:
	var b: Button = (_pad_buttons if _waiting_pad else _key_buttons)[_waiting]
	_waiting = ""
	_refresh()
	b.grab_focus()

func _process(delta: float) -> void:
	if _waiting == "":
		return
	_wait_left -= delta
	if _wait_left <= 0.0:
		_finish()

func _input(event: InputEvent) -> void:
	if _waiting == "":
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo:
			if k.physical_keycode == KEY_ESCAPE or k.keycode == KEY_ESCAPE:
				_finish()
			elif not _waiting_pad:
				var code := int(k.physical_keycode) if k.physical_keycode != KEY_NONE else int(k.keycode)
				Controls.rebind_key(_waiting, code)
				_finish()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if jb.pressed and _waiting_pad:
			Controls.rebind_pad(_waiting, int(jb.button_index))
			_finish()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadMotion:
		var m := event as InputEventJoypadMotion
		if _waiting_pad and m.axis_value > 0.6 and (m.axis == JOY_AXIS_TRIGGER_LEFT or m.axis == JOY_AXIS_TRIGGER_RIGHT):
			Controls.rebind_pad(_waiting, "LT" if m.axis == JOY_AXIS_TRIGGER_LEFT else "RT")
			_finish()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_finish()
		get_viewport().set_input_as_handled()

func is_waiting() -> bool:
	return _waiting != ""

func _on_reset() -> void:
	Controls.reset()
	_waiting = ""
	_build()
	focus_first.call_deferred()
