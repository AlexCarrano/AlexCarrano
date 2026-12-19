extends Control
class_name PauseMenu

# Menú de pausa: el partido se congela (get_tree().paused) y este menú sigue funcionando.

signal resume
signal lineup
signal camera_changed(kind: int)
signal quit_match

const CONTROLS := [
	["Mover", "WASD / flechas", "Stick izquierdo / cruceta"],
	["Esprintar", "Mayús", "RB / RT"],
	["Pase raso / presionar", "E", "A"],
	["Pase al hueco", "R", "Y"],
	["Pase alto / centro", "Q", "B"],
	["Tiro (mantén = potencia) / entrada", "Espacio", "X"],
	["Cambiar de jugador", "Tab", "LB"],
	["Pausa", "Esc", "Start"],
]

var camera_kind := 1
var score_text := ""
var _main: VBoxContainer
var _controls: PanelContainer
var _first: Button

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.02, 0.05, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var panel := UiKit.panel(UiKit.BG, 26.0)
	panel.custom_minimum_size = Vector2(420, 0)
	add_child(panel)
	_main = UiKit.vbox(10)
	panel.add_child(_main)
	var t := UiKit.label("Pausa", 32, UiKit.TEXT)
	_main.add_child(t)
	_main.add_child(UiKit.label(score_text, 18, UiKit.DIM))
	_main.add_child(UiKit.spacer(0, 6))
	_first = _add("Continuar", func() -> void: resume.emit())
	_add("Alineación y sistema", func() -> void: lineup.emit())
	var on_cam := func(i: int) -> void:
		camera_kind = i
		camera_changed.emit(i)
	_main.add_child(UiKit.option_row("Cámara", CameraRig.NAMES, camera_kind, on_cam, 110.0))
	_add("Controles", _toggle_controls)
	_add("Abandonar partido", func() -> void: quit_match.emit())
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)

	_controls = UiKit.panel(UiKit.BG, 22.0)
	_controls.visible = false
	add_child(_controls)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 8)
	_controls.add_child(grid)
	for h: String in ["Acción", "Teclado", "Mando"]:
		grid.add_child(UiKit.label(h, 16, UiKit.ACCENT))
	for row: Array in CONTROLS:
		for k in 3:
			grid.add_child(UiKit.label(str(row[k]), 16, UiKit.TEXT if k == 0 else UiKit.DIM))
	_controls.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_first.grab_focus.call_deferred()

func focus_first() -> void:
	_first.grab_focus()

func _add(text: String, fn: Callable) -> Button:
	var b := UiKit.button(text, 19, 360.0, 44.0)
	b.pressed.connect(fn)
	_main.add_child(b)
	return b

func _toggle_controls() -> void:
	_controls.visible = not _controls.visible
	(_main.get_parent() as Control).visible = not _controls.visible
	if not _controls.visible:
		_first.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if _controls.visible:
			_toggle_controls()
		else:
			resume.emit()
	elif _controls.visible and (event.is_action_pressed("ui_accept") or event is InputEventMouseButton and (event as InputEventMouseButton).pressed):
		get_viewport().set_input_as_handled()
		_toggle_controls()
