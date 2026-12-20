extends RefCounted
class_name Formations

# Sistemas de juego: cada uno es una lista de 11 puestos [papel, profundidad, lateral] en el
# marco del equipo (profundidad negativa = campo propio; lateral positivo = banda derecha).
# El primer puesto es siempre el portero.

const NAMES := ["4-4-2", "4-3-3", "4-2-3-1", "4-1-2-1-2", "4-5-1", "3-5-2", "5-3-2"]
const TEMPLATES := {
	"4-4-2": [["GK", -49.0, 0.0], ["RB", -33.0, 22.0], ["CB", -36.0, 8.0], ["CB", -36.0, -8.0], ["LB", -33.0, -22.0],
		["RM", -18.0, 21.0], ["CM", -21.0, 7.5], ["CM", -21.0, -7.5], ["LM", -18.0, -21.0], ["ST", -3.0, 5.5], ["ST", -3.0, -5.5]],
	"4-3-3": [["GK", -49.0, 0.0], ["RB", -33.0, 22.0], ["CB", -36.0, 8.0], ["CB", -36.0, -8.0], ["LB", -33.0, -22.0],
		["CM", -20.0, 11.0], ["DM", -25.0, 0.0], ["CM", -20.0, -11.0], ["RW", -7.0, 21.0], ["ST", -2.5, 0.0], ["LW", -7.0, -21.0]],
	"4-2-3-1": [["GK", -49.0, 0.0], ["RB", -33.0, 22.0], ["CB", -36.0, 8.0], ["CB", -36.0, -8.0], ["LB", -33.0, -22.0],
		["DM", -26.0, 7.0], ["DM", -26.0, -7.0], ["RW", -12.0, 19.0], ["AM", -11.0, 0.0], ["LW", -12.0, -19.0], ["ST", -2.5, 0.0]],
	"4-1-2-1-2": [["GK", -49.0, 0.0], ["RB", -33.0, 22.0], ["CB", -36.0, 8.0], ["CB", -36.0, -8.0], ["LB", -33.0, -22.0],
		["DM", -27.0, 0.0], ["CM", -19.0, 12.0], ["CM", -19.0, -12.0], ["AM", -11.0, 0.0], ["ST", -3.0, 6.0], ["ST", -3.0, -6.0]],
	"4-5-1": [["GK", -49.0, 0.0], ["RB", -33.0, 22.0], ["CB", -36.0, 8.0], ["CB", -36.0, -8.0], ["LB", -33.0, -22.0],
		["RM", -17.0, 21.0], ["CM", -21.0, 9.0], ["DM", -25.0, 0.0], ["CM", -21.0, -9.0], ["LM", -17.0, -21.0], ["ST", -3.0, 0.0]],
	"3-5-2": [["GK", -49.0, 0.0], ["CB", -36.0, 12.0], ["CB", -38.0, 0.0], ["CB", -36.0, -12.0],
		["RM", -18.0, 24.0], ["CM", -21.0, 9.0], ["DM", -26.0, 0.0], ["CM", -21.0, -9.0], ["LM", -18.0, -24.0], ["ST", -3.0, 6.0], ["ST", -3.0, -6.0]],
	"5-3-2": [["GK", -49.0, 0.0], ["RWB", -30.0, 25.0], ["CB", -36.0, 11.0], ["CB", -38.0, 0.0], ["CB", -36.0, -11.0], ["LWB", -30.0, -25.0],
		["CM", -21.0, 12.0], ["CM", -23.0, 0.0], ["CM", -21.0, -12.0], ["ST", -3.0, 6.0], ["ST", -3.0, -6.0]],
}
# Sitio natural de cada papel, para repartir a los jugadores entre los puestos.
const HOME := {
	"GK": Vector2(-49, 0), "CB": Vector2(-36, 0), "SW": Vector2(-38, 0), "RB": Vector2(-33, 22), "LB": Vector2(-33, -22),
	"RWB": Vector2(-30, 25), "LWB": Vector2(-30, -25), "DM": Vector2(-26, 0), "CDM": Vector2(-26, 0), "CM": Vector2(-21, 0),
	"RM": Vector2(-18, 21), "LM": Vector2(-18, -21), "AM": Vector2(-11, 0), "CAM": Vector2(-11, 0), "RW": Vector2(-8, 21),
	"LW": Vector2(-8, -21), "SS": Vector2(-6, 0), "CF": Vector2(-5, 0), "ST": Vector2(-3, 0),
}
# Abreviaturas en castellano y línea (0 portero, 1 defensa, 2 medio, 3 ataque).
const TAGS := {
	"GK": ["POR", 0], "CB": ["DFC", 1], "SW": ["LIB", 1], "RB": ["LD", 1], "LB": ["LI", 1], "RWB": ["CAD", 1], "LWB": ["CAI", 1],
	"DM": ["MCD", 2], "CDM": ["MCD", 2], "CM": ["MC", 2], "RM": ["MD", 2], "LM": ["MI", 2], "AM": ["MCO", 2], "CAM": ["MCO", 2],
	"RW": ["ED", 3], "LW": ["EI", 3], "SS": ["SD", 3], "CF": ["SD", 3], "ST": ["DC", 3],
}

static func slots(formation: String) -> Array:
	return TEMPLATES.get(formation, TEMPLATES["4-4-2"])

static func tag(role: String) -> String:
	return str(TAGS.get(role, ["MC", 2])[0])

static func line(role: String) -> int:
	return int(TAGS.get(role, ["MC", 2])[1])

static func line_color(role: String) -> Color:
	match line(role):
		0: return Color(0.96, 0.70, 0.16)
		1: return Color(0.22, 0.52, 0.95)
		2: return Color(0.24, 0.74, 0.36)
	return Color(0.90, 0.26, 0.24)

# Reparte a los jugadores entre los puestos: devuelve, para cada puesto, el índice del jugador.
# El portero va al puesto de portero; el resto, por cercanía entre su sitio natural y el puesto.
static func auto_assign(players: Array, formation: String) -> Array[int]:
	var sl := slots(formation)
	var result: Array[int] = []
	result.resize(sl.size())
	result.fill(-1)
	var used := {}
	var gk := -1
	for i in players.size():
		if (players[i] as PlayerData).position == "GK":
			gk = i
			break
	if gk < 0:
		gk = 0
	result[0] = gk
	used[gk] = true
	var edges: Array = []
	for s in range(1, sl.size()):
		var slot: Array = sl[s]
		var spot := Vector2(float(slot[1]), float(slot[2]))
		for i in players.size():
			if used.has(i):
				continue
			var pos := (players[i] as PlayerData).position
			var home: Vector2 = HOME.get(pos, HOME["CM"])
			var cost := home.distance_to(spot) + (0.0 if pos == str(slot[0]) else 3.0)
			edges.append([cost, s, i])
	edges.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for e: Array in edges:
		var s := int(e[1])
		var i := int(e[2])
		if result[s] < 0 and not used.has(i):
			result[s] = i
			used[i] = true
	for s in result.size():
		if result[s] < 0:
			for i in players.size():
				if not used.has(i):
					result[s] = i
					used[i] = true
					break
	return result

# Lo bien que encaja un jugador en un papel (1 = su puesto; baja con la distancia).
static func fit(player_position: String, role: String) -> float:
	if player_position == role:
		return 1.0
	if (player_position == "GK") != (role == "GK"):
		return 0.0
	var a: Vector2 = HOME.get(player_position, HOME["CM"])
	var b: Vector2 = HOME.get(role, HOME["CM"])
	var f := clampf(1.0 - a.distance_to(b) / 45.0, 0.1, 0.95)
	# En la misma línea (por ejemplo, un mediapunta en la banda) se adapta razonablemente.
	if line(player_position) == line(role):
		f = maxf(f, 0.7)
	return f
