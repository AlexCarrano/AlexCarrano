extends RefCounted
class_name PlayerData

# Atributos de un futbolista. Si el JSON no trae atributos detallados se derivan
# de la valoración general y de un perfil por posición.

var player_name := "Jugador"
var number := 0
var position := "CM"
var rating := 70
var pace := 70
var shooting := 70
var passing := 70
var dribbling := 70
var defending := 50
var physical := 70
var look := {}  # aspecto opcional (ver PlayerLook)

# Ajustes por posición: [pace, shooting, passing, dribbling, defending, physical]
const PROFILES := {
	"GK": [-14, -45, -12, -35, -20, 0],
	"CB": [-8, -28, -8, -16, 6, 6],
	"RB": [2, -20, -4, -6, 0, 0],
	"LB": [2, -20, -4, -6, 0, 0],
	"DM": [-6, -14, 0, -6, 2, 4],
	"CM": [-3, -8, 4, 0, -8, 0],
	"RM": [4, -6, 0, 2, -18, -4],
	"LM": [4, -6, 0, 2, -18, -4],
	"AM": [0, 0, 4, 4, -28, -6],
	"RW": [6, -2, -2, 4, -32, -8],
	"LW": [6, -2, -2, 4, -32, -8],
	"ST": [2, 4, -8, -2, -38, 2],
	"CF": [0, 4, 0, 4, -38, -2],
}

static func from_dictionary(data: Dictionary) -> PlayerData:
	var player := PlayerData.new()
	player.player_name = str(data.get("name", "Jugador"))
	player.number = int(data.get("number", 0))
	player.position = str(data.get("position", "CM")).to_upper()
	player.rating = int(data.get("rating", 70))
	var profile: Array = PROFILES.get(player.position, PROFILES["CM"])
	player.pace = _stat(data, "pace", player.rating, profile[0])
	player.shooting = _stat(data, "shooting", player.rating, profile[1])
	player.passing = _stat(data, "passing", player.rating, profile[2])
	player.dribbling = _stat(data, "dribbling", player.rating, profile[3])
	player.defending = _stat(data, "defending", player.rating, profile[4])
	player.physical = _stat(data, "physical", player.rating, profile[5])
	if data.get("look") is Dictionary:
		player.look = data["look"]
	return player

static func _stat(data: Dictionary, key: String, rating: int, offset: int) -> int:
	if data.has(key):
		return clampi(int(data[key]), 1, 99)
	return clampi(rating + offset, 30, 99)
