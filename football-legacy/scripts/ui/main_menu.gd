extends Control
class_name MainMenu

# Menú principal: lista de modos a la izquierda y, a la derecha, la descripción del que tiene
# el foco. El estadio sigue girando detrás.

signal chosen(mode: String)

const MODES := [
	["amistoso", "Partido amistoso", "Un partido suelto contra la CPU. Eliges los dos equipos, el estadio, la hora y la duración, y antes de empezar ajustas la alineación."],
	["copa", "Copa Legacy", "Dieciséis selecciones en cuatro grupos; los dos primeros pasan a cuartos, luego semifinales y la final, de noche en el Estadio Olímpico Sierra. En las eliminatorias, si hay empate, penaltis. El campeón levanta la copa."],
	["plantillas", "Plantillas", "Recorre los equipos jugador a jugador, con la cámara alrededor de cada futbolista."],
	["opciones", "Opciones", "Tipo de cámara, nombres sobre los jugadores y radar. Controles: distribución del teclado y del mando, y cada tecla o botón a tu gusto."],
	["liga", "Liga (próximamente)", ""],
	["master", "Master League (próximamente)", ""],
	["salir", "Salir", "Cierra el juego."],
]

var _title: Label
var _text: Label
var _first: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.07, 0.35)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var head := UiKit.vbox(0)
	head.position = Vector2(60, 40)
	add_child(head)
	var title := UiKit.hbox(10)
	title.add_child(UiKit.label("FOOTBALL LEGACY", 46, UiKit.TEXT, 6))
	title.add_child(UiKit.label("3D", 46, UiKit.ACCENT, 6))
	head.add_child(title)
	head.add_child(UiKit.label("Fútbol clásico · temporada de prueba", 17, UiKit.DIM, 3))

	var column := UiKit.vbox(8)
	column.position = Vector2(60, 170)
	column.custom_minimum_size = Vector2(380, 0)
	add_child(column)
	for m: Array in MODES:
		var key := str(m[0])
		var b := UiKit.button(str(m[1]), 20, 380.0, 50.0)
		b.disabled = str(m[2]) == ""
		b.pressed.connect(func() -> void: chosen.emit(key))
		b.focus_entered.connect(func() -> void: _describe(m))
		b.mouse_entered.connect(func() -> void: _describe(m))
		column.add_child(b)
		if _first == null:
			_first = b

	var card := UiKit.panel(UiKit.BG, 26.0)
	card.position = Vector2(480, 170)
	card.custom_minimum_size = Vector2(560, 230)
	add_child(card)
	var info := UiKit.vbox(14)
	card.add_child(info)
	_title = UiKit.label("", 28, UiKit.ACCENT)
	info.add_child(_title)
	_text = UiKit.label("", 18, UiKit.TEXT)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(508, 0)
	info.add_child(_text)

	var foot := UiKit.label("↑ ↓ elegir   ·   Intro / Espacio aceptar   ·   Esc volver", 15, UiKit.DIM, 3)
	foot.position = Vector2(60, 680)
	add_child(foot)
	_describe(MODES[0])
	_first.grab_focus.call_deferred()

func _describe(m: Array) -> void:
	_title.text = str(m[1])
	_text.text = str(m[2]) if str(m[2]) != "" else "Todavía no está disponible."
