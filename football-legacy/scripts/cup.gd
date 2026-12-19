extends RefCounted
class_name Cup

# Copa por eliminatorias con cuatro equipos: dos semifinales y la final. El equipo del jugador
# juega siempre como local; el otro cruce se simula con la fuerza de cada plantilla. Si hay
# empate se tiran penaltis.

const ROUND_NAMES := ["Semifinal", "Final"]

var teams: Array[Dictionary] = []   # equipos de la base de datos (todos)
var user := 0                       # índice del equipo del jugador
var semis: Array = []               # [[local, visitante], [local, visitante]]
var results: Array = [null, null, null]  # semifinal 1, semifinal 2, final: diccionarios de resultado
var stage := 0                      # 0 semifinales, 1 final, 2 terminada
var rng := RandomNumberGenerator.new()

static func create(all_teams: Array[Dictionary], user_team: int, seed_value := 0) -> Cup:
	var cup := Cup.new()
	cup.teams = all_teams
	cup.user = user_team
	if seed_value != 0:
		cup.rng.seed = seed_value
	else:
		cup.rng.randomize()
	var others: Array[int] = []
	for i in all_teams.size():
		if i != user_team:
			others.append(i)
	# Sorteo: el rival del jugador sale al azar; los otros dos juegan la otra semifinal.
	for i in range(others.size() - 1, 0, -1):
		var j := cup.rng.randi_range(0, i)
		var t := others[i]
		others[i] = others[j]
		others[j] = t
	cup.semis = [[user_team, others[0]], [others[1], others[2]] if others.size() > 2 else [others[1], others[0]]]
	return cup

func finished() -> bool:
	return stage >= 2

func eliminated() -> bool:
	for i in 3:
		var r: Variant = results[i]
		if r is Dictionary and user in [(r as Dictionary)["home"], (r as Dictionary)["away"]] and int((r as Dictionary)["winner"]) != user:
			return true
	return false

func final_pair() -> Array:
	var a: Variant = results[0]
	var b: Variant = results[1]
	if a == null or b == null:
		return []
	return [int((a as Dictionary)["winner"]), int((b as Dictionary)["winner"])]

# Partido que le toca al jugador: [local, visitante], o [] si ya no juega más.
func next_user_match() -> Array:
	if finished() or eliminated():
		return []
	if stage == 0:
		return semis[0]
	var f := final_pair()
	if f.is_empty():
		return []
	return [user, f[1] if f[0] == user else f[0]]

func round_name() -> String:
	return ROUND_NAMES[mini(stage, 1)]

func champion() -> int:
	var r: Variant = results[2]
	return int((r as Dictionary)["winner"]) if r is Dictionary else -1

# Resultado del partido del jugador. pens: [] si no hubo penaltis.
func record_user_match(home: int, away: int, score: Array[int], pens: Array) -> void:
	var r := _result(home, away, score, pens)
	if stage == 0:
		results[0] = r
		# El otro cruce se juega a la vez.
		results[1] = simulate(int(semis[1][0]), int(semis[1][1]))
		stage = 1 if int(r["winner"]) == user else 2
		if stage == 2:
			var f := final_pair()
			results[2] = simulate(f[0], f[1])
	else:
		results[2] = r
		stage = 2

func _result(home: int, away: int, score: Array, pens: Array) -> Dictionary:
	var winner := home if int(score[0]) > int(score[1]) else away
	if int(score[0]) == int(score[1]) and pens.size() == 2:
		winner = home if int(pens[0]) > int(pens[1]) else away
	return {"home": home, "away": away, "score": [int(score[0]), int(score[1])], "pens": pens, "winner": winner}

# Fuerza de ataque y de defensa de una plantilla (media de sus líneas).
func _strength(team_index: int) -> Vector2:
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

func simulate(home: int, away: int) -> Dictionary:
	var sh := _strength(home)
	var sa := _strength(away)
	var score: Array[int] = [_goals(sh.x - sa.y), _goals(sa.x - sh.y)]
	var pens: Array = []
	if score[0] == score[1]:
		pens = shootout(home, away)
	return _result(home, away, score, pens)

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
