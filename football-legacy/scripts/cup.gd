extends RefCounted
class_name Cup

# Copa Legacy: dieciséis selecciones. Fase de grupos (cuatro grupos de cuatro, todos contra
# todos a una vuelta; 3 puntos la victoria y 1 el empate) y eliminatorias a partido único
# (cuartos, semifinales y final; si hay empate, penaltis). Pasan los dos primeros de cada
# grupo. El jugador lleva una selección; el resto de partidos se simulan con la fuerza de
# cada plantilla. Con menos equipos en la base de datos hay menos grupos (y la eliminatoria
# empieza en semifinales o en la final).

const TITLE := "Copa Legacy"
const GROUP_LETTERS := ["A", "B", "C", "D"]
enum Stage { GROUPS, QUARTERS, SEMIS, FINAL, DONE }
const STAGE_TITLES := ["Fase de grupos", "Cuartos de final", "Semifinales", "Final", "Copa terminada"]
const MATCH_TITLES := ["Fase de grupos", "Cuartos de final", "Semifinal", "Final", ""]
# Partidos de cada jornada dentro de un grupo (puestos 0-3 del sorteo).
const SCHEDULE := [[[0, 1], [2, 3]], [[0, 2], [3, 1]], [[3, 0], [1, 2]]]
const MATCHDAYS := 3
# Primera eliminatoria según el número de grupos: cada cruce es [grupo, puesto, grupo, puesto]
# (puesto 0 = primero). Los primeros juegan contra segundos de otro grupo.
const KO_SEEDS := {
	4: [[0, 0, 1, 1], [2, 0, 3, 1], [1, 0, 0, 1], [3, 0, 2, 1]],
	2: [[0, 0, 1, 1], [1, 0, 0, 1]],
	1: [[0, 0, 0, 1]],
}

var teams: Array[Dictionary] = []   # equipos de la base de datos (todos)
var user := 0                       # índice del equipo del jugador
var groups: Array = []              # cada grupo: Array de 4 índices de equipo (en orden de bombo)
var matchday := 0                   # jornada de la fase de grupos que toca (0-2)
var group_results: Array = []       # por grupo: lista de resultados
var rounds: Array = []              # eliminatorias: cada ronda es una lista de cruces [local, visitante]
var round_results: Array = []       # resultados de cada ronda (mismo orden que rounds)
var stage: int = Stage.GROUPS
var rng := RandomNumberGenerator.new()
var _tiebreak := {}                 # desempate final (sorteo) de cada equipo

static func create(all_teams: Array[Dictionary], user_team: int, seed_value := 0) -> Cup:
	var cup := Cup.new()
	cup.teams = all_teams
	cup.user = user_team
	if seed_value != 0:
		cup.rng.seed = seed_value
	else:
		cup.rng.randomize()
	cup._draw(cup._pick_entrants())
	return cup

# Selecciones (con bandera) por fuerza; si el jugador eligió un club, entra en lugar de la
# más débil. Si no hay bastantes selecciones, se completa con clubes.
func _pick_entrants() -> Array[int]:
	var nations: Array[int] = []
	var clubs: Array[int] = []
	for i in teams.size():
		if RosterDatabase.is_national(teams[i]):
			nations.append(i)
		else:
			clubs.append(i)
	var by_strength := func(a: int, b: int) -> bool: return strength(a) > strength(b)
	nations.sort_custom(by_strength)
	clubs.sort_custom(by_strength)
	var pool: Array[int] = []
	pool.assign(nations)
	pool.append_array(clubs)
	var count := clampi(pool.size() / 4, 1, 4) * 4
	var chosen: Array[int] = []
	chosen.assign(pool.slice(0, count))
	if not chosen.has(user):
		chosen[chosen.size() - 1] = user
	return chosen

# Sorteo con bombos: los equipos se ordenan por fuerza y cada grupo recibe uno de cada bombo.
func _draw(entrants: Array[int]) -> void:
	entrants.sort_custom(func(a: int, b: int) -> bool: return strength(a) > strength(b))
	var n := entrants.size() / 4
	groups.clear()
	for g in n:
		groups.append([])
	for pot in 4:
		var drawn: Array[int] = []
		drawn.assign(entrants.slice(pot * n, pot * n + n))
		_shuffle(drawn)
		for g in n:
			(groups[g] as Array).append(drawn[g])
	group_results.clear()
	for g in n:
		group_results.append([])
	for t in entrants:
		_tiebreak[t] = rng.randf()
	matchday = 0
	stage = Stage.GROUPS
	rounds.clear()
	round_results.clear()

func _shuffle(list: Array[int]) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := list[i]
		list[i] = list[j]
		list[j] = t

# ---------------------------------------------------------------- consultas

func entrants() -> Array[int]:
	var list: Array[int] = []
	for g: Array in groups:
		for t: int in g:
			list.append(t)
	return list

func finished() -> bool:
	return stage == Stage.DONE

func is_knockout() -> bool:
	return stage != Stage.GROUPS and stage != Stage.DONE

func group_of(team: int) -> int:
	for g in groups.size():
		if (groups[g] as Array).has(team):
			return g
	return -1

# Partidos de la jornada md en el grupo g: [[local, visitante], ...].
func fixtures(g: int, md: int) -> Array:
	var out := []
	for pair: Array in SCHEDULE[md]:
		out.append([groups[g][pair[0]], groups[g][pair[1]]])
	return out

# Resultado de un partido ya jugado entre dos equipos del grupo (o null).
func group_result(g: int, home: int, away: int) -> Variant:
	for r: Dictionary in group_results[g]:
		if int(r["home"]) == home and int(r["away"]) == away:
			return r
	return null

# Clasificación de un grupo: puntos, diferencia de goles, goles a favor y sorteo.
func standings(g: int) -> Array[Dictionary]:
	var table := {}
	for t: int in groups[g]:
		table[t] = {"team": t, "pj": 0, "g": 0, "e": 0, "p": 0, "gf": 0, "gc": 0, "pts": 0}
	for r: Dictionary in group_results[g]:
		var sc: Array = r["score"]
		for side in 2:
			var row: Dictionary = table[int(r["home"] if side == 0 else r["away"])]
			var mine := int(sc[side])
			var theirs := int(sc[1 - side])
			row["pj"] += 1
			row["gf"] += mine
			row["gc"] += theirs
			if mine > theirs:
				row["g"] += 1
				row["pts"] += 3
			elif mine == theirs:
				row["e"] += 1
				row["pts"] += 1
			else:
				row["p"] += 1
	var rows: Array[Dictionary] = []
	for t: int in groups[g]:
		rows.append(table[t])
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["pts"]) != int(b["pts"]):
			return int(a["pts"]) > int(b["pts"])
		var da := int(a["gf"]) - int(a["gc"])
		var db := int(b["gf"]) - int(b["gc"])
		if da != db:
			return da > db
		if int(a["gf"]) != int(b["gf"]):
			return int(a["gf"]) > int(b["gf"])
		return float(_tiebreak[int(a["team"])]) > float(_tiebreak[int(b["team"])]))
	return rows

# Etapa a la que corresponde la ronda de eliminatorias número i.
func round_stage(i: int) -> int:
	return Stage.FINAL - knockout_rounds() + 1 + i

func knockout_rounds() -> int:
	return int({4: 3, 2: 2, 1: 1}.get(groups.size(), 1))

# Partido que le toca al jugador: [jugador, rival], o [] si ya no juega más.
func next_user_match() -> Array:
	if stage == Stage.DONE:
		return []
	if stage == Stage.GROUPS:
		var g := group_of(user)
		for pair: Array in fixtures(g, matchday):
			if pair.has(user):
				return [user, int(pair[1]) if int(pair[0]) == user else int(pair[0])]
		return []
	for pair: Array in rounds[rounds.size() - 1]:
		if pair.has(user):
			return [user, int(pair[1]) if int(pair[0]) == user else int(pair[0])]
	return []

func eliminated() -> bool:
	if stage == Stage.GROUPS:
		return false
	if stage == Stage.DONE:
		return champion() != user
	return next_user_match().is_empty()

func champion() -> int:
	if stage != Stage.DONE or round_results.is_empty():
		return -1
	var last: Array = round_results[round_results.size() - 1]
	return int((last[0] as Dictionary)["winner"]) if not last.is_empty() else -1

# Último puesto alcanzado por el jugador, para el resumen: «Campeones», «Final»...
func user_finish() -> String:
	if champion() == user:
		return "Campeones"
	for i in range(rounds.size() - 1, -1, -1):
		for pair: Array in rounds[i]:
			if pair.has(user):
				return "Subcampeones" if round_stage(i) == Stage.FINAL else "Eliminados en %s" % STAGE_TITLES[round_stage(i)].to_lower()
	return "Eliminados en la fase de grupos"

# Título del partido que toca: «Fase de grupos · Jornada 2», «Cuartos de final», «Final»...
func round_title() -> String:
	if stage == Stage.GROUPS:
		return "Fase de grupos · Jornada %d" % (matchday + 1)
	return MATCH_TITLES[stage]

func stage_title() -> String:
	return STAGE_TITLES[stage]

# ¿Es la final la eliminatoria que toca?
func is_final() -> bool:
	return stage == Stage.FINAL

# Nombre de cada partido de una ronda en el cuadro: «Cuartos 2», «Semifinal 1», «Final».
func match_caption(round_index: int, i: int) -> String:
	match round_stage(round_index):
		Stage.QUARTERS:
			return "Cuartos %d" % (i + 1)
		Stage.SEMIS:
			return "Semifinal %d" % (i + 1)
	return "Final"

# Quién ocupará un hueco del cuadro que aún no se conoce: «1.º Grupo A», «Ganador de cuartos 2».
func slot_label(round_index: int, i: int, side: int) -> String:
	if round_index == 0:
		var seed: Array = KO_SEEDS[groups.size()][i]
		return "%d.º Grupo %s" % [int(seed[side * 2 + 1]) + 1, GROUP_LETTERS[int(seed[side * 2])]]
	return "Ganador de %s" % match_caption(round_index - 1, i * 2 + side).to_lower()

# Resultados de la jornada md en el grupo g (en el orden de SCHEDULE), o [] si no se ha jugado.
func matchday_results(g: int, md: int) -> Array:
	var list: Array = group_results[g]
	var per_day := (SCHEDULE[0] as Array).size()
	if list.size() < (md + 1) * per_day:
		return []
	return list.slice(md * per_day, (md + 1) * per_day)

# Jornadas ya jugadas en la fase de grupos.
func matchdays_played() -> int:
	return MATCHDAYS if stage != Stage.GROUPS else matchday

# Texto del botón para jugar el siguiente partido.
func play_label() -> String:
	match stage:
		Stage.GROUPS:
			return "Jugar jornada %d" % (matchday + 1)
		Stage.QUARTERS:
			return "Jugar cuartos"
		Stage.SEMIS:
			return "Jugar semifinal"
		Stage.FINAL:
			return "Jugar la final"
	return ""

# Cómo llega un equipo a su próximo partido: puesto y puntos en el grupo o su último cruce.
func team_path(t: int) -> String:
	for ri in range(round_results.size() - 1, -1, -1):
		for r: Dictionary in round_results[ri]:
			if int(r["home"]) != t and int(r["away"]) != t:
				continue
			var mine := 0 if int(r["home"]) == t else 1
			var other := int(r["away"]) if mine == 0 else int(r["home"])
			var sc: Array = r["score"]
			var text := "%d-%d" % [int(sc[mine]), int(sc[1 - mine])]
			var pens: Array = r["pens"]
			if pens.size() == 2:
				text += " (%d-%d pen.)" % [int(pens[mine]), int(pens[1 - mine])]
			var verb := "ganó a" if int(r["winner"]) == t else "cayó ante"
			return "%s: %s %s %s" % [STAGE_TITLES[round_stage(ri)], verb, str(teams[other]["name"]), text]
	var g := group_of(t)
	if g < 0:
		return ""
	var rows := standings(g)
	for pos in rows.size():
		if int(rows[pos]["team"]) == t and int(rows[pos]["pj"]) > 0:
			return "%d.º del Grupo %s · %d pts" % [pos + 1, GROUP_LETTERS[g], int(rows[pos]["pts"])]
	return "Grupo %s · media %d" % [GROUP_LETTERS[g], roundi(strength(t))]

# ---------------------------------------------------------------- avanzar

# Resultado del partido del jugador (home = jugador). pens: [] si no hubo penaltis.
func record_user_match(home: int, away: int, score: Array[int], pens: Array) -> void:
	if stage == Stage.GROUPS:
		var g := group_of(user)
		for gi in groups.size():
			for pair: Array in fixtures(gi, matchday):
				var r: Dictionary
				if gi == g and pair.has(home) and pair.has(away):
					r = _oriented(int(pair[0]), int(pair[1]), home, score, pens, false)
				else:
					r = simulate(int(pair[0]), int(pair[1]), false)
				(group_results[gi] as Array).append(r)
		matchday += 1
		if matchday >= MATCHDAYS:
			_start_knockout()
	elif stage != Stage.DONE:
		var results: Array = []
		for pair: Array in rounds[rounds.size() - 1]:
			if pair.has(home) and pair.has(away):
				results.append(_oriented(int(pair[0]), int(pair[1]), home, score, pens, true))
			else:
				results.append(simulate(int(pair[0]), int(pair[1]), true))
		round_results.append(results)
		_next_round()
	if stage != Stage.DONE and next_user_match().is_empty():
		simulate_rest()

# Resultado de un cruce visto desde su local, a partir del marcador del jugador.
func _oriented(pair_home: int, pair_away: int, user_side_team: int, score: Array, pens: Array, knockout: bool) -> Dictionary:
	if pair_home == user_side_team:
		return _result(pair_home, pair_away, score, pens, knockout)
	var p := [] if pens.size() != 2 else [pens[1], pens[0]]
	return _result(pair_home, pair_away, [score[1], score[0]], p, knockout)

func _start_knockout() -> void:
	var tables: Array = []
	for g in groups.size():
		tables.append(standings(g))
	var first: Array = []
	for seed: Array in KO_SEEDS[groups.size()]:
		var a: Dictionary = tables[int(seed[0])][int(seed[1])]
		var b: Dictionary = tables[int(seed[2])][int(seed[3])]
		first.append([int(a["team"]), int(b["team"])])
	rounds.append(first)
	stage = round_stage(0)

func _next_round() -> void:
	var last: Array = round_results[round_results.size() - 1]
	if last.size() == 1:
		stage = Stage.DONE
		return
	var next: Array = []
	for i in range(0, last.size(), 2):
		next.append([int((last[i] as Dictionary)["winner"]), int((last[i + 1] as Dictionary)["winner"])])
	rounds.append(next)
	stage = round_stage(rounds.size() - 1)

# El jugador ya no juega: se simula lo que queda hasta conocer al campeón.
func simulate_rest() -> void:
	while stage == Stage.GROUPS:
		for gi in groups.size():
			for pair: Array in fixtures(gi, matchday):
				(group_results[gi] as Array).append(simulate(int(pair[0]), int(pair[1]), false))
		matchday += 1
		if matchday >= MATCHDAYS:
			_start_knockout()
	while stage != Stage.DONE:
		var results: Array = []
		for pair: Array in rounds[rounds.size() - 1]:
			results.append(simulate(int(pair[0]), int(pair[1]), true))
		round_results.append(results)
		_next_round()

func _result(home: int, away: int, score: Array, pens: Array, knockout: bool) -> Dictionary:
	var winner := -1
	if int(score[0]) != int(score[1]):
		winner = home if int(score[0]) > int(score[1]) else away
	elif knockout and pens.size() == 2:
		winner = home if int(pens[0]) > int(pens[1]) else away
	return {"home": home, "away": away, "score": [int(score[0]), int(score[1])], "pens": pens if knockout else [], "winner": winner}

# ---------------------------------------------------------------- simulación

# Fuerza de un equipo: media de sus valoraciones.
func strength(team_index: int) -> float:
	var total := 0.0
	var players: Array = teams[team_index]["players"]
	for item: Variant in players:
		total += (item as PlayerData).rating
	return total / maxf(1.0, players.size())

# Fuerza de ataque y de defensa de una plantilla (media de sus líneas).
func _lines(team_index: int) -> Vector2:
	var att := 0.0
	var defn := 0.0
	var na := 0
	var nd := 0
	for item: Variant in teams[team_index]["players"]:
		var pd := item as PlayerData
		var ln := Formations.line(pd.position)
		if ln >= 2:
			att += pd.rating
			na += 1
		if ln <= 1:
			defn += pd.rating
			nd += 1
	return Vector2(att / maxf(1.0, na), defn / maxf(1.0, nd))

func simulate(home: int, away: int, knockout := true) -> Dictionary:
	var sh := _lines(home)
	var sa := _lines(away)
	var score: Array[int] = [_goals(sh.x - sa.y), _goals(sa.x - sh.y)]
	var pens: Array = []
	if knockout and score[0] == score[1]:
		pens = shootout(home, away)
	return _result(home, away, score, pens, knockout)

# Goles de un equipo: Poisson con media según la diferencia entre su ataque y la defensa rival.
func _goals(edge: float) -> int:
	var mean := clampf(1.25 + edge * 0.06, 0.3, 3.2)
	var l := exp(-mean)
	var k := 0
	var p := 1.0
	while true:
		p *= rng.randf()
		if p <= l:
			break
		k += 1
	return k

# Tanda de penaltis: cinco por equipo y, si siguen empatados, muerte súbita.
func shootout(home: int, away: int) -> Array:
	var takers := [_takers(home), _takers(away)]
	var keepers := [_keeper_rating(home), _keeper_rating(away)]
	var goals := [0, 0]
	var kicks := 0
	while true:
		for side in 2:
			var shooter: PlayerData = (takers[side] as Array)[kicks % (takers[side] as Array).size()]
			var chance := clampf(0.76 + (shooter.shooting - 75) * 0.004 - (float(keepers[1 - side]) - 75.0) * 0.004, 0.55, 0.92)
			if rng.randf() < chance:
				goals[side] += 1
		kicks += 1
		if kicks >= 5 and goals[0] != goals[1]:
			break
		if kicks < 5:
			# Ya no se puede alcanzar al otro: se acaba antes.
			var left := 5 - kicks
			if goals[0] > goals[1] + left or goals[1] > goals[0] + left:
				break
		if kicks > 30:
			goals[rng.randi_range(0, 1)] += 1
			break
	return goals

func _takers(team_index: int) -> Array:
	var list: Array = []
	for item: Variant in teams[team_index]["players"]:
		var pd := item as PlayerData
		if pd.position != "GK":
			list.append(pd)
	list.sort_custom(func(a: PlayerData, b: PlayerData) -> bool: return a.shooting > b.shooting)
	return list

func _keeper_rating(team_index: int) -> float:
	for item: Variant in teams[team_index]["players"]:
		var pd := item as PlayerData
		if pd.position == "GK":
			return float(pd.rating)
	return 70.0
