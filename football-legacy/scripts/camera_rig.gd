extends RefCounted
class_name CameraRig

# Tipos de cámara de juego: todas miran el campo de lado, desde la grada principal, y siguen
# al balón. Cuanto más cerca, más grandes se ven los jugadores y más se mueve la cámara.

const NAMES := ["Amplia", "Normal", "Cercana"]
const OFFSETS := [Vector3(0.0, 20.0, 40.0), Vector3(0.0, 17.0, 26.0), Vector3(0.0, 13.0, 19.5)]
const LOOK_AHEAD := [-3.0, -2.5, -2.0]   # el punto mirado queda algo más hacia la banda lejana
const FOV := [42.0, 40.0, 40.0]
const X_MARGIN := [14.0, 9.0, 6.5]       # el foco no pasa de ±(medio largo - margen)
const Z_FOLLOW := [0.6, 0.75, 0.85]      # cuánto sigue al balón a lo ancho
const Z_LIMIT := [14.0, 14.0, 17.0]
const FOLLOW_RATE := [2.5, 3.0, 3.4]

static func focus_for(kind: int, ball: Vector3, half_l: float) -> Vector3:
	var k := clampi(kind, 0, NAMES.size() - 1)
	var m: float = X_MARGIN[k]
	var zl: float = Z_LIMIT[k]
	return Vector3(clampf(ball.x, -half_l + m, half_l - m), 0.0, clampf(ball.z * float(Z_FOLLOW[k]), -zl, zl))

static func position_for(kind: int, focus: Vector3) -> Vector3:
	return focus + (OFFSETS[clampi(kind, 0, NAMES.size() - 1)] as Vector3)

static func look_for(kind: int, focus: Vector3) -> Vector3:
	return focus + Vector3(0.0, 0.0, float(LOOK_AHEAD[clampi(kind, 0, NAMES.size() - 1)]))
