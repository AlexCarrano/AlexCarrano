# Football Legacy 3D — Godot 4

![Partido](docs/captura-partido.png)

Juego de fútbol 3D original centrado en el ritmo clásico: control preciso, pases asistidos, barra de potencia y cámara de retransmisión lateral.

## Abrir el proyecto
1. Instala Godot 4.3 o posterior.
2. Importa `football-legacy/project.godot`.
3. Ejecuta con F5. En el menú elige equipo local (tú), visitante (CPU), dificultad y duración.

## Controles (teclado)
| Tecla | Con balón | Sin balón (defendiendo) |
|---|---|---|
| WASD / Flechas | Conducir | Moverse |
| Shift | Sprint (toques más largos) | Sprint |
| Espacio | Tiro: mantén para cargar potencia y apunta con la dirección | Entrada |
| E | Pase raso al compañero en la dirección indicada | Mantener: presión al poseedor |
| Q | Pase alto / centro | — |
| Tab | — | Cambiar al jugador más cercano al balón |
| Esc | Volver al menú | |

Puedes cargar el tiro o el pase antes de que llegue el balón: al soltar la tecla se golpea al primer toque.

## Qué incluye esta iteración
- **Campo reglamentario** (105 × 68 m): bandas, líneas de meta, medio campo, círculo central, áreas, puntos de penalti, semicírculos, esquinas con banderines. Suelo con colisión física.
- **Porterías** con postes y larguero sólidos (el balón rebota) y red que lo frena.
- **Balón** de tamaño real (radio 11 cm, 430 g), bote, resistencia a la rodadura y efecto de giro visible.
- **Posesión y conducción**: el balón va pegado al pie y se aleja más al esprintar. Disputas 1 contra 1 según los atributos de defensa y regate, y entradas con riesgo de quedarse tirado.
- **Tiro** con potencia, puntería afectada por el atributo de tiro, la presión rival y el exceso de potencia (se puede ir por encima del larguero).
- **Pases** raso y alto con receptor asistido y adelantado al movimiento; el control cambia al receptor automáticamente.
- **IA**: bloque que bascula con el balón, presión, cobertura, conducción evitando rivales, decisión de pase/tiro según la situación. Porteros que se colocan, salen, atajan, rechazan y sacan.
- **Reglas**: goles, saques de banda, de puerta, de esquina y de centro; dos partes con descanso y final.
- **Datos**: carga `data/rosters.json` (plantillas completas) y `data/teams.json` (equipos genéricos con plantilla generada). Los atributos se derivan de la valoración y la posición si el JSON no los trae.
- **Presentación**: estadio con gradas y vallas, marcador, reloj de partido, barra de potencia, nombre del jugador controlado, indicador bajo sus pies y radar.

## Prueba automática
```
godot --headless --fixed-fps 60 -- --autotest          # CPU contra CPU, partes de 60 s
godot --headless --fixed-fps 60 -- --autotest --human  # el local recibe pulsaciones simuladas
```
Imprime los eventos del partido, estadísticas y el resultado final, y sale con error si el balón abandona el mundo.

## Estructura
```
scenes/main.tscn          Escena principal
scripts/main.gd           Partido: fases, reglas, posesión, control humano, IA, cámara, HUD, menú
scripts/footballer.gd     Futbolista: datos, movimiento con inercia, colocación por posición
scripts/player_visual.gd  Cuerpo procedural animado (provisional)
scripts/player_data.gd    Atributos
scripts/roster_database.gd Carga de equipos JSON
scripts/pitch_builder.gd  Estadio, campo y porterías
scripts/radar.gd          Radar
data/                     Equipos
```

## Límites actuales
- Modelos y animaciones procedurales provisionales; el siguiente paso visual es un rig con esqueleto (GLB) y mezcla de animaciones.
- Sin faltas, fueras de juego, tarjetas, cambios ni penaltis.
- Los equipos no cambian de campo en el descanso.
- Solo teclado, para un jugador.
- El equilibrio de la IA se ha ajustado con partidos simulados; hay que afinarlo jugando.

## Derechos
Las plantillas de `rosters.json` usan nombres reales como datos de referencia para un prototipo privado. Para distribuir el juego hacen falta licencias de nombres, imágenes y equipaciones, o sustituirlas por equipos ficticios (como los de `teams.json`).

## Exportación
El proyecto usa el renderizador Compatibility. Al exportar, añade `data/*.json` al filtro de archivos no-recurso del preset para que se incluyan los equipos.
