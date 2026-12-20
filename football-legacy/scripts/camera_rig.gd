extends RefCounted
class_name CameraRig

# Tipos de cámara de juego: todas miran el campo de lado, desde la grada principal, y siguen
# al balón. Cuanto más cerca, más grandes se ven los jugadores y más se mueve la cámara.
# Con la cámara normal un jugador en el centro del campo mide unos 68 píxeles de alto a 720p.

const NAMES := ["Amplia", "Normal", "Cercana"]
const OFFSETS := [Vector3(0.0, 19.0, 33.0), Vector3(0.0, 13.5, 19.5), Vector3(0.0, 10.5, 15.0)]
const LOOK_AHEAD := [-3.0, -2.0, -1.5]   # el punto mirado queda algo más hacia la banda lejana
const FOV := [40.0, 38.0, 38.0]
const X_MARGIN := [12.0, 7.5, 5.5]       # el foco no pasa de ±(medio largo - margen)
const Z_FOLLOW := [0.75, 0.95, 1.0]      # cuánto sigue al balón a lo ancho
# Hasta dónde llega el foco a lo ancho. Hacia la banda cercana llega más lejos (la cámara se
# retira entonces sobre la grada principal) para que el balón y los jugadores no se salgan por
# abajo de la imagen.
const Z_NEAR := [21.0, 28.0, 31.0]
const Z_FAR := [12.0, 16.0, 20.0]
const FOLLOW_RATE := [2.5, 3.0, 3.4]

static func focus_for(kind: int, ball: Vector3, half_l: float) -> Vector3:
	var k := clampi(kind, 0, NAMES.size() - 1)
	var m: float = X_MARGIN[k]
	return Vector3(clampf(ball.x, -half_l + m, half_l - m), 0.0, clampf(ball.z * float(Z_FOLLOW[k]), -float(Z_FAR[k]), float(Z_NEAR[k])))

static func position_for(kind: int, focus: Vector3) -> Vector3:
	return focus + (OFFSETS[clampi(kind, 0, NAMES.size() - 1)] as Vector3)

static func look_for(kind: int, focus: Vector3) -> Vector3:
	return focus + Vector3(0.0, 0.0, float(LOOK_AHEAD[clampi(kind, 0, NAMES.size() - 1)]))
