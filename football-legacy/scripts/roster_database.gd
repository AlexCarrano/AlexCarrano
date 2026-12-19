extends RefCounted
class_name RosterDatabase

# Carga los equipos desde data/rosters.json (plantillas completas) y
# data/teams.json (equipos genéricos, se les genera una plantilla 4-4-2).
# Nota de exportación: añade "data/*.json" al filtro de archivos no-recurso
# del preset de exportación para que FileAccess pueda leerlos.

const ROSTERS_PATH := "res://data/rosters.json"
const TEAMS_PATH := "res://data/teams.json"
const GENERIC_LINEUP := ["GK", "RB", "CB", "CB", "LB", "RM", "CM", "CM", "LM", "ST", "ST"]
const GENERIC_NUMBERS := [1, 2, 4, 5, 3, 7, 6, 8, 11, 9, 10]

static func load_teams() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var rosters: Variant = _read_json(ROSTERS_PATH)
	if rosters is Dictionary:
		for t: Variant in rosters.get("teams", []):
			if t is Dictionary:
				result.append(_team_from_roster(t))
	var generic: Variant = _read_json(TEAMS_PATH)
	if generic is Dictionary:
		for t: Variant in generic.get("teams", []):
			if t is Dictionary:
				result.append(_generic_team(t))
	if result.size() < 2:
		result.append(_generic_team({"id": "local", "name": "Local", "short": "LOC", "color": "#1538D1", "rating": 70}))
		result.append(_generic_team({"id": "visitante", "name": "Visitante", "short": "VIS", "color": "#C71924", "rating": 70}))
	return result

static func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		push_warning("No se encontró %s" % path)
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed == null:
		push_warning("JSON no válido en %s" % path)
	return parsed

static func _team_from_roster(t: Dictionary) -> Dictionary:
	var players: Array[PlayerData] = []
	for p: Variant in t.get("players", []):
		if p is Dictionary and players.size() < 11:
			players.append(PlayerData.from_dictionary(p))
	var primary := Color.html(str(t.get("primary_color", "#3355cc")))
	var secondary := Color.html(str(t.get("secondary_color", "#ffffff")))
	return _finish_team(t, primary, secondary, players)

static func _generic_team(t: Dictionary) -> Dictionary:
	var base_rating := int(t.get("rating", 70))
	var seed_value := hash(str(t.get("id", "team")))
	var players: Array[PlayerData] = []
	for i in GENERIC_LINEUP.size():
		var variation := int(posmod(seed_value + i * 7919, 9)) - 4
		players.append(PlayerData.from_dictionary({
			"name": "Jugador %d" % GENERIC_NUMBERS[i],
			"number": GENERIC_NUMBERS[i],
			"position": GENERIC_LINEUP[i],
			"rating": base_rating + variation,
		}))
	var primary := Color.html(str(t.get("color", t.get("primary_color", "#3355cc"))))
	var secondary := Color.html(str(t.get("secondary_color", "#ffffff")))
	return _finish_team(t, primary, secondary, players)

static func _finish_team(t: Dictionary, primary: Color, secondary: Color, players: Array[PlayerData]) -> Dictionary:
	# Rellena hasta 11 y garantiza un portero.
	var has_gk := false
	for p in players:
		if p.position == "GK":
			has_gk = true
	while players.size() < 11:
		var pos := "GK" if not has_gk else "CM"
		has_gk = true
		players.append(PlayerData.from_dictionary({"name": "Suplente", "number": 12 + players.size(), "position": pos}))
	var shorts := Color(0.07, 0.07, 0.09) if primary.get_luminance() > 0.5 else secondary
	return {
		"id": str(t.get("id", "team")),
		"name": str(t.get("name", "Equipo")),
		"short": str(t.get("short", "EQU")),
		"primary": primary,
		"secondary": secondary,
		"shorts": shorts,
		"formation": str(t.get("formation", "4-4-2")),
		"kit": t.get("kit", {}) if t.get("kit") is Dictionary else {},
		"players": players,
	}
