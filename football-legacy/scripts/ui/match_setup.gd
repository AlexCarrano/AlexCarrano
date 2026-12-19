extends Control
class_name MatchSetup

# Preparación del partido: equipos (con su escudo y sus medias por líneas) y opciones.
# En la copa solo se elige el equipo propio.

signal confirmed(settings: Dictionary)
signal back

const DIFFICULTIES := ["Fácil", "Normal", "Difícil"]
const LENGTHS := ["2 min", "3 min", "5 min"]

var teams: Array[Dictionary] = []
var kit_for: Callable          # índice de equipo -> equipación (para el escudo)
var on_stadium: Callable       # (estadio, hora) -> cambia el estadio al momento
var cup := false
var settings := {"home": 0, "away": 1, "difficulty": 1, "length": 1, "stadium": 0, "time": 0, "camera": 1}

var _cards: Array[Dictionary] = []

func setup(p_teams: Array[Dictionary], p_settings: Dictionary, p_cup: bool, p_kit_for: Callable, p_on_stadium: Callable) -> void:
	teams = p_teams
	settings.merge(p_settings, true)
	cup = p_cup
	kit_for = p_kit_for
	on_stadium = p_on_stadium

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.07, 0.45)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var title := UiKit.label("%s · Elige tu equipo" % Cup.TITLE if cup else "Partido amistoso", 34, UiKit.TEXT, 5)
	title.position = Vector2(60, 34)
	add_child(title)

	var cards_row := UiKit.hbox(24)
	cards_row.position = Vector2(60, 100)
	add_child(cards_row)
	_cards.append(_team_card(cards_row, "Tu equipo" if cup else "Local · tú", "home"))
	if not cup:
		_cards.append(_team_card(cards_row, "Visitante · CPU", "away"))

	var opts := UiKit.panel(UiKit.BG, 20.0)
	opts.position = Vector2(60, 408) if not cup else Vector2(500, 100)
	add_child(opts)
	var col := UiKit.vbox(10)
	opts.add_child(col)
	col.add_child(UiKit.label("Opciones del partido", 20, UiKit.ACCENT))
	# En el amistoso, las opciones van en dos columnas bajo las fichas de los equipos.
	var grid := GridContainer.new()
	grid.columns = 1 if cup else 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 10)
	col.add_child(grid)
	var label_w := 200.0 if cup else 170.0
	var set_stadium := func(i: int) -> void:
		settings["stadium"] = i
		on_stadium.call(i, int(settings["time"]))
	var set_time := func(i: int) -> void:
		settings["time"] = i
		on_stadium.call(int(settings["stadium"]), i)
	var rows: Array[Control] = []
	rows.append(UiKit.option_row("Dificultad", DIFFICULTIES, int(settings["difficulty"]), func(i: int) -> void: settings["difficulty"] = i, label_w))
	rows.append(UiKit.option_row("Estadio", Stadium.NAMES, int(settings["stadium"]), set_stadium, label_w))
	rows.append(UiKit.option_row("Duración por parte", LENGTHS, int(settings["length"]), func(i: int) -> void: settings["length"] = i, label_w))
	rows.append(UiKit.option_row("Hora", Stadium.TIMES, int(settings["time"]), set_time, label_w))
	rows.append(UiKit.option_row("Cámara", CameraRig.NAMES, int(settings["camera"]), func(i: int) -> void: settings["camera"] = i, label_w))
	for r in rows:
		grid.add_child(r)
	if cup:
		var note := UiKit.label("Dieciséis equipos: cuatro grupos, cuartos, semifinales y final.\nLa final se juega en el Estadio Olímpico Sierra, de noche.", 15, UiKit.DIM)
		col.add_child(UiKit.spacer(0, 4))
		col.add_child(note)

	var buttons := UiKit.hbox(14)
	buttons.position = Vector2(820, 640)
	add_child(buttons)
	var back_b := UiKit.button("Volver", 18, 140.0, 46.0)
	back_b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	back_b.pressed.connect(func() -> void: back.emit())
	buttons.add_child(back_b)
	var go := UiKit.primary_button("Alineación  ▶", 20, 240.0)
	go.pressed.connect(_confirm)
	buttons.add_child(go)
	UiKit.focus_target(_cards[0]["stepper"]).grab_focus.call_deferred()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back.emit()

func _confirm() -> void:
	if not cup and int(settings["home"]) == int(settings["away"]):
		settings["away"] = (int(settings["away"]) + 1) % teams.size()
	confirmed.emit(settings)

func _team_names() -> Array:
	var names: Array = []
	for t in teams:
		names.append(str(t["name"]))
	return names

func _team_card(parent: Control, caption: String, key: String) -> Dictionary:
	var card := UiKit.panel(UiKit.BG, 20.0)
	card.custom_minimum_size = Vector2(410, 270)
	parent.add_child(card)
	var col := UiKit.vbox(10)
	card.add_child(col)
	col.add_child(UiKit.label(caption, 16, UiKit.DIM))
	var top := UiKit.hbox(16)
	col.add_child(top)
	var badge := TeamBadge.new(84.0)
	top.add_child(badge)
	var names := UiKit.vbox(4)
	top.add_child(names)
	var name_l := UiKit.label("", 28, UiKit.TEXT)
	names.add_child(name_l)
	var info_l := UiKit.label("", 16, UiKit.DIM)
	names.add_child(info_l)
	var entry := {"badge": badge, "name": name_l, "info": info_l, "bars": [], "key": key}
	var on_team := func(i: int) -> void:
		settings[key] = i
		_refresh(entry)
	var step := UiKit.stepper(_team_names(), int(settings[key]), on_team, 250.0)
	entry["stepper"] = step
	col.add_child(step)
	for line_name: String in ["Ataque", "Medio", "Defensa"]:
		var row := UiKit.hbox(10)
		var l := UiKit.label(line_name, 15, UiKit.DIM)
		l.custom_minimum_size = Vector2(80, 0)
		row.add_child(l)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(230, 14)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.min_value = 50
		bar.max_value = 95
		bar.show_percentage = false
		var bg := UiKit.box(Color(1, 1, 1, 0.08), 0.0, 2)
		var fill := UiKit.box(UiKit.TEAL, 0.0, 2)
		bar.add_theme_stylebox_override("background", bg)
		bar.add_theme_stylebox_override("fill", fill)
		row.add_child(bar)
		var v := UiKit.label("", 15, UiKit.TEXT)
		row.add_child(v)
		(entry["bars"] as Array).append([bar, v])
		col.add_child(row)
	_refresh(entry)
	return entry

func _refresh(entry: Dictionary) -> void:
	var team: Dictionary = teams[int(settings[str(entry["key"])])]
	(entry["badge"] as TeamBadge).set_team(team, kit_for.call(int(settings[str(entry["key"])])))
	(entry["name"] as Label).text = str(team["name"])
	var players: Array = team["players"]
	var sums: Array[float] = [0.0, 0.0, 0.0]
	var counts: Array[int] = [0, 0, 0]
	var total := 0.0
	for item: Variant in players:
		var pd := item as PlayerData
		total += pd.rating
		var ln := Formations.line(pd.position)
		var idx := 0 if ln == 3 else (1 if ln == 2 else 2)
		if ln == 0:
			continue
		sums[idx] += pd.rating
		counts[idx] += 1
	(entry["info"] as Label).text = "Sistema %s · media %d" % [str(team.get("formation", "4-4-2")), roundi(total / maxf(1.0, players.size()))]
	for i in 3:
		var avg := sums[i] / maxf(1.0, counts[i])
		var pair: Array = (entry["bars"] as Array)[i]
		(pair[0] as ProgressBar).value = avg
		(pair[1] as Label).text = str(roundi(avg))
