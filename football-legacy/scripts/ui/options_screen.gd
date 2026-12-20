extends Control
class_name OptionsScreen

# Opciones generales: cámara, nombre sobre el jugador controlado y radar (cambian el diccionario
# `options` que le pasa main.gd) y los controles de teclado y mando (ControlsPanel).

signal closed

const YES_NO := ["Sí", "No"]

var options: Dictionary = {}

func setup(p_options: Dictionary) -> void:
	options = p_options

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.07, 0.5)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var title := UiKit.label("Opciones", 34, UiKit.TEXT, 5)
	title.position = Vector2(60, 34)
	add_child(title)

	var left := UiKit.panel(UiKit.BG, 22.0)
	left.position = Vector2(60, 110)
	add_child(left)
	var col := UiKit.vbox(12)
	left.add_child(col)
	col.add_child(UiKit.label("Partido", 20, UiKit.ACCENT))
	var cam_row := UiKit.option_row("Cámara", CameraRig.NAMES, int(options.get("camera", 1)), func(i: int) -> void: options["camera"] = i, 170.0, 190.0)
	col.add_child(cam_row)
	col.add_child(UiKit.option_row("Nombre del jugador", YES_NO, 0 if options.get("names", true) else 1, func(i: int) -> void: options["names"] = i == 0, 170.0, 190.0))
	col.add_child(UiKit.option_row("Radar", YES_NO, 0 if options.get("radar", true) else 1, func(i: int) -> void: options["radar"] = i == 0, 170.0, 190.0))
	var note := UiKit.label("Amplia: todo el ancho del campo. Normal: plano de juego habitual.\nCercana: los jugadores se ven más grandes y la cámara se mueve más.", 14, UiKit.DIM)
	col.add_child(note)

	var controls := ControlsPanel.new()
	controls.position = Vector2(604, 96)
	add_child(controls)

	var back_b := UiKit.primary_button("Aceptar", 20, 200.0)
	back_b.position = Vector2(60, 640)
	back_b.pressed.connect(func() -> void: closed.emit())
	add_child(back_b)
	UiKit.focus_target(cam_row).grab_focus.call_deferred()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()
