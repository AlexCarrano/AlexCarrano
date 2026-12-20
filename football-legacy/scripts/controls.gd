extends RefCounted
class_name Controls

# Controles del partido: distribuciones de teclado y de mando, teclas y botones cambiados por el
# jugador y zona muerta del stick. Se guardan en user://controles.cfg y se aplican al InputMap al
# arrancar (sustituyen a los de project.godot). Las teclas son físicas: van por posición, así que
# la distribución se respeta con cualquier idioma de teclado.

const PATH := "user://controles.cfg"
const MOVES := ["move_up", "move_down", "move_left", "move_right"]
# Acciones que se pueden cambiar, en el orden de la tabla de Opciones.
const ACTIONS := [
	["pass_ball", "Pase raso / presionar"],
	["shoot", "Tiro (mantén: potencia) / entrada"],
	["through_pass", "Pase al hueco"],
	["lob_pass", "Pase alto / centro"],
	["sprint", "Esprintar"],
	["switch_player", "Cambiar de jugador"],
	["pause", "Pausa"],
]
const KEY_LAYOUTS := [
	{"id": "flechas", "name": "Flechas + S D A W", "keys": {
		"move_up": [KEY_UP], "move_down": [KEY_DOWN], "move_left": [KEY_LEFT], "move_right": [KEY_RIGHT],
		"pass_ball": [KEY_S], "shoot": [KEY_D], "through_pass": [KEY_W], "lob_pass": [KEY_A],
		"sprint": [KEY_SPACE], "switch_player": [KEY_Q], "pause": [KEY_ESCAPE]}},
	{"id": "wasd", "name": "WASD + J K L I", "keys": {
		"move_up": [KEY_W], "move_down": [KEY_S], "move_left": [KEY_A], "move_right": [KEY_D],
		"pass_ball": [KEY_J], "shoot": [KEY_K], "through_pass": [KEY_I], "lob_pass": [KEY_L],
		"sprint": [KEY_SPACE], "switch_player": [KEY_U], "pause": [KEY_ESCAPE]}},
	{"id": "clasica", "name": "Clásica: E, R, Q, Espacio", "keys": {
		"move_up": [KEY_W, KEY_UP], "move_down": [KEY_S, KEY_DOWN], "move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"pass_ball": [KEY_E], "shoot": [KEY_SPACE], "through_pass": [KEY_R], "lob_pass": [KEY_Q],
		"sprint": [KEY_SHIFT], "switch_player": [KEY_TAB], "pause": [KEY_ESCAPE]}},
]
# Botones del mando con la numeración estándar (A abajo, B derecha, X izquierda, Y arriba);
# "LT" y "RT" son los gatillos, que van por eje.
const PAD_LAYOUTS := [
	{"id": "tiro_x", "name": "Pase A · Tiro X", "buttons": {
		"pass_ball": [JOY_BUTTON_A], "shoot": [JOY_BUTTON_X], "through_pass": [JOY_BUTTON_Y], "lob_pass": [JOY_BUTTON_B],
		"sprint": [JOY_BUTTON_RIGHT_SHOULDER, "RT"], "switch_player": [JOY_BUTTON_LEFT_SHOULDER, "LT"], "pause": [JOY_BUTTON_START]}},
	{"id": "tiro_b", "name": "Pase A · Tiro B", "buttons": {
		"pass_ball": [JOY_BUTTON_A], "shoot": [JOY_BUTTON_B], "through_pass": [JOY_BUTTON_Y], "lob_pass": [JOY_BUTTON_X],
		"sprint": [JOY_BUTTON_RIGHT_SHOULDER, "RT"], "switch_player": [JOY_BUTTON_LEFT_SHOULDER, "LT"], "pause": [JOY_BUTTON_START]}},
]
const DPAD := {"move_up": JOY_BUTTON_DPAD_UP, "move_down": JOY_BUTTON_DPAD_DOWN, "move_left": JOY_BUTTON_DPAD_LEFT, "move_right": JOY_BUTTON_DPAD_RIGHT}
const STICK := {"move_up": [JOY_AXIS_LEFT_Y, -1.0], "move_down": [JOY_AXIS_LEFT_Y, 1.0], "move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0]}
const DEADZONES := [0.15, 0.2, 0.25, 0.3, 0.35, 0.4]
const KEY_NAMES := {"Up": "↑", "Down": "↓", "Left": "←", "Right": "→", "Space": "Espacio", "Shift": "Mayús",
	"Escape": "Esc", "Enter": "Intro", "Kp Enter": "Intro", "Ctrl": "Ctrl", "Alt": "Alt", "Backspace": "Retroceso",
	"CapsLock": "Bloq Mayús", "Tab": "Tab"}
const PAD_NAMES := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_BACK: "Back",
	JOY_BUTTON_GUIDE: "Guía", JOY_BUTTON_START: "Start", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_DPAD_UP: "Cruceta ↑",
	JOY_BUTTON_DPAD_DOWN: "Cruceta ↓", JOY_BUTTON_DPAD_LEFT: "Cruceta ←", JOY_BUTTON_DPAD_RIGHT: "Cruceta →"}
# Los mismos botones en un mando de PlayStation.
const PS_NAMES := {JOY_BUTTON_A: "Cruz", JOY_BUTTON_B: "Círculo", JOY_BUTTON_X: "Cuadrado", JOY_BUTTON_Y: "Triángulo",
	JOY_BUTTON_BACK: "Share", JOY_BUTTON_START: "Options", JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1",
	"LT": "L2", "RT": "R2"}

static var key_layout := 0
static var pad_layout := 0
static var deadzone := 0.25
static var _custom_keys := {}  # acción -> [teclas físicas] cambiadas por el jugador
static var _custom_pad := {}   # acción -> [botones o "LT"/"RT"]

static func all_actions() -> Array:
	var list: Array = []
	for row: Array in ACTIONS:
		list.append(row[0])
	list.append_array(MOVES)
	return list

static func keys(action: String) -> Array:
	if _custom_keys.has(action):
		return _custom_keys[action]
	return (KEY_LAYOUTS[key_layout]["keys"] as Dictionary).get(action, [])

static func pad(action: String) -> Array:
	if _custom_pad.has(action):
		return _custom_pad[action]
	if DPAD.has(action):
		return [DPAD[action]]
	return (PAD_LAYOUTS[pad_layout]["buttons"] as Dictionary).get(action, [])

# ---------------------------------------------------------------- guardar y aplicar

static func load_and_apply() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		key_layout = clampi(_layout_index(KEY_LAYOUTS, str(cfg.get_value("teclado", "distribucion", "flechas"))), 0, KEY_LAYOUTS.size() - 1)
		pad_layout = clampi(_layout_index(PAD_LAYOUTS, str(cfg.get_value("mando", "distribucion", "tiro_x"))), 0, PAD_LAYOUTS.size() - 1)
		deadzone = clampf(float(cfg.get_value("mando", "zona_muerta", 0.25)), 0.05, 0.6)
		_custom_keys = _clean(cfg.get_value("teclado", "cambios", {}))
		_custom_pad = _clean(cfg.get_value("mando", "cambios", {}))
	apply()

static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("teclado", "distribucion", KEY_LAYOUTS[key_layout]["id"])
	cfg.set_value("teclado", "cambios", _custom_keys)
	cfg.set_value("mando", "distribucion", PAD_LAYOUTS[pad_layout]["id"])
	cfg.set_value("mando", "cambios", _custom_pad)
	cfg.set_value("mando", "zona_muerta", deadzone)
	cfg.save(PATH)

static func _layout_index(layouts: Array, id: String) -> int:
	for i in layouts.size():
		if layouts[i]["id"] == id:
			return i
	return 0

# Solo acciones conocidas con listas de teclas o botones válidos (el archivo lo puede editar cualquiera).
static func _clean(value: Variant) -> Dictionary:
	var out := {}
	if not value is Dictionary:
		return out
	for action: Variant in value:
		if str(action) in all_actions() and value[action] is Array:
			var items: Array = []
			for item: Variant in value[action]:
				if item is int or (item is String and item in ["LT", "RT"]):
					items.append(item)
			if not items.is_empty():
				out[str(action)] = items
	return out

static func apply() -> void:
	for action: String in all_actions():
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.5)
		InputMap.action_erase_events(action)
		InputMap.action_set_deadzone(action, deadzone if action in MOVES else 0.5)
		for k: int in keys(action):
			var e := InputEventKey.new()
			e.physical_keycode = k as Key
			InputMap.action_add_event(action, e)
		for b: Variant in pad(action):
			if b is String:
				var m := InputEventJoypadMotion.new()
				m.device = -1
				m.axis = JOY_AXIS_TRIGGER_LEFT if b == "LT" else JOY_AXIS_TRIGGER_RIGHT
				m.axis_value = 1.0
				InputMap.action_add_event(action, m)
			else:
				var jb := InputEventJoypadButton.new()
				jb.device = -1
				jb.button_index = int(b) as JoyButton
				InputMap.action_add_event(action, jb)
		if STICK.has(action):
			var s := InputEventJoypadMotion.new()
			s.device = -1
			s.axis = int(STICK[action][0]) as JoyAxis
			s.axis_value = float(STICK[action][1])
			InputMap.action_add_event(action, s)

# ---------------------------------------------------------------- cambios desde Opciones

static func set_key_layout(index: int) -> void:
	key_layout = posmod(index, KEY_LAYOUTS.size())
	_custom_keys.clear()
	_commit()

static func set_pad_layout(index: int) -> void:
	pad_layout = posmod(index, PAD_LAYOUTS.size())
	_custom_pad.clear()
	_commit()

static func set_deadzone(value: float) -> void:
	deadzone = value
	_commit()

static func reset() -> void:
	key_layout = 0
	pad_layout = 0
	deadzone = 0.25
	_custom_keys.clear()
	_custom_pad.clear()
	_commit()

# Pone `key` en la acción. Si ya la usaba otra, esa se queda con las teclas que tenía esta
# (se intercambian), así ninguna acción se queda sin tecla ni hay dos con la misma.
static func rebind_key(action: String, key: int) -> void:
	_rebind(action, key, false)

static func rebind_pad(action: String, button: Variant) -> void:
	_rebind(action, button, true)

static func _bindings(action: String, on_pad: bool) -> Array:
	return pad(action) if on_pad else keys(action)

static func _rebind(action: String, value: Variant, on_pad: bool) -> void:
	var custom: Dictionary = _custom_pad if on_pad else _custom_keys
	var old: Array = _bindings(action, on_pad).duplicate()
	if old.size() == 1 and old[0] == value:
		return
	for other: String in all_actions():
		if other == action:
			continue
		var list: Array = _bindings(other, on_pad).duplicate()
		var i := list.find(value)
		if i < 0:
			continue
		list.remove_at(i)
		for v: Variant in old:
			if not list.has(v):
				list.insert(mini(i, list.size()), v)
				break
		custom[other] = list
	custom[action] = [value]
	_commit()

static func _commit() -> void:
	apply()
	save()

# ---------------------------------------------------------------- textos

static func key_name(code: int) -> String:
	var shown := code
	if DisplayServer.get_name() != "headless":
		var mapped := int(DisplayServer.keyboard_get_keycode_from_physical(code as Key))
		if mapped != 0:
			shown = mapped
	var text := OS.get_keycode_string(shown as Key)
	return KEY_NAMES.get(text, text)

static func pad_name(button: Variant) -> String:
	if playstation_pad():
		if PS_NAMES.has(button):
			return PS_NAMES[button]
	if button is String:
		return str(button)
	return PAD_NAMES.get(int(button), "Botón %d" % int(button))

static func key_text(action: String) -> String:
	var parts: Array[String] = []
	for k: int in keys(action):
		parts.append(key_name(k))
	return " / ".join(parts) if not parts.is_empty() else "—"

static func pad_text(action: String) -> String:
	var parts: Array[String] = []
	for b: Variant in pad(action):
		parts.append(pad_name(b))
	return " / ".join(parts) if not parts.is_empty() else "—"

# «↑ ← ↓ →», «W A S D» o, con dos juegos de teclas, «W A S D / ↑ ← ↓ →».
static func move_key_text() -> String:
	var sets: Array[String] = []
	for i in 2:
		var parts: Array[String] = []
		for a: String in ["move_up", "move_left", "move_down", "move_right"]:
			var list := keys(a)
			if i < list.size():
				parts.append(key_name(int(list[i])))
		if parts.size() == 4:
			sets.append(" ".join(parts))
	return " / ".join(sets) if not sets.is_empty() else "—"

# Hay un mando de PlayStation conectado: los botones se nombran como en él.
static func playstation_pad() -> bool:
	for id in Input.get_connected_joypads():
		var n := Input.get_joy_name(id).to_lower()
		for mark in ["ps3", "ps4", "ps5", "playstation", "dualshock", "dualsense", "sony"]:
			if n.contains(mark):
				return true
	return false

# Tabla para la pausa y la ayuda: [acción, teclado, mando].
static func table() -> Array:
	var rows: Array = [["Mover", move_key_text(), "Stick izquierdo / cruceta"]]
	for row: Array in ACTIONS:
		rows.append([row[1], key_text(row[0]), pad_text(row[0])])
	return rows
