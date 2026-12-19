# Football Legacy 3D — Godot 4

![Partido](docs/captura-partido.png)

Juego de fútbol 3D original centrado en el ritmo clásico: control preciso, pases asistidos, barra de potencia y cámara de retransmisión lateral.

## Abrir el proyecto
1. Instala Godot 4.3 o posterior.
2. Importa `football-legacy/project.godot`.
3. Ejecuta con F5. En el menú elige equipo local (tú), visitante (CPU), dificultad y duración. «Ver plantillas» abre el visor de jugadores.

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

## Qué incluye
### Juego
- **Campo reglamentario** (105 × 68 m): bandas, líneas de meta, medio campo, círculo central, áreas, puntos de penalti, semicírculos, esquinas con banderines. Suelo con colisión física.
- **Porterías** con postes y larguero sólidos (el balón rebota) y red que lo frena.
- **Balón** de tamaño real (radio 11 cm, 430 g), bote, resistencia a la rodadura y efecto de giro visible.
- **Posesión y conducción**: el balón va pegado al pie y se aleja más al esprintar. Disputas 1 contra 1 según los atributos de defensa y regate, y entradas con riesgo de quedarse tirado.
- **Tiro** con potencia, puntería afectada por el atributo de tiro, la presión rival y el exceso de potencia (se puede ir por encima del larguero).
- **Pases** raso y alto con receptor asistido y adelantado al movimiento; el control cambia al receptor automáticamente.
- **IA**: bloque que bascula con el balón, presión, cobertura, conducción evitando rivales, decisión de pase/tiro según la situación. Porteros que se colocan, salen, atajan, rechazan y sacan.
- **Reglas**: goles, saques de banda (con el balón sobre la cabeza), de puerta, de esquina y de centro; dos partes con descanso y final.
- **Datos**: carga `data/rosters.json` (plantillas completas) y `data/teams.json` (equipos genéricos con plantilla generada). Los atributos se derivan de la valoración y la posición si el JSON no los trae.
- **Presentación**: estadio con gradas y vallas, marcador, reloj de partido, barra de potencia, nombre del jugador controlado, indicador bajo sus pies y radar.

### Apartado visual
![Primer plano de un gol](docs/captura-gol.png)

- **Futbolista con esqueleto** (38 huesos) generado por script en Blender y exportado a GLB. Cuerpo con proporciones reales y estatura propia de cada jugador.
- **Cabeza realista** basada en la malla de dominio público (CC0) *Human Base Meshes* de Blender Studio, encajada en el cuello del cuerpo y con ojos propios. Tiene 11 rasgos ajustables (formas clave): nariz grande, chata o fina; mandíbula ancha; mentón marcado; pómulos altos; cejas prominentes; cara alargada o redonda; labios gruesos y orejas grandes. Hay 6 tonos de piel y 5 colores de ojos.
- **Rostros genéricos y estables**: el aspecto se deriva del nombre del jugador, así que siempre sale igual, y no reproduce la imagen de personas reales. Cada dato puede fijarse en el JSON (ver abajo).
- **Pelo**: 8 peinados (corto, peinado, rapado, rizado, cresta, melena, coleta, calvo) y 4 tipos de vello facial (barba corta, barba, perilla, bigote) con el borde fundido con la piel. Hay 6 colores de pelo.
- **Pelo con movimiento**: la melena y la coleta son cadenas de muelles con inercia, aire y gravedad, y chocan con la cabeza.
- **Equipaciones**:
  - camiseta con dibujo (liso, rayas, aros, mitades, banda diagonal, rayas finas), mangas, ribetes y escudo;
  - dorsal delante y detrás y nombre a la espalda;
  - pliegues sombreados y faldón con física (cuatro muelles en el bajo que reaccionan al correr y girar);
  - pantalón con franja, medias con banda, 8 combinaciones de botas y guantes de portero.
  - Los colores se ajustan para que los equipos no se confundan, y el portero lleva equipación propia.
- **Animación**: 21 animaciones mezcladas con AnimationTree:
  - parado, andar, trote y sprint;
  - pase y tiro con cada pierna, cabezazo, entrada a cada lado y tropiezo;
  - saque de banda;
  - portero: guardia, estirada a cada lado, blocaje y balón en las manos;
  - dos celebraciones.
  Cabeza y cuello siguen el balón.
- **Primer plano del goleador**: tras el gol la cámara se acerca y el goleador celebra mirando a cámara mientras los compañeros van a abrazarlo.
- **Visor de plantillas**: cada jugador de cerca y girando. ←/→ cambian de jugador; los botones permiten girar, cambiar de equipo y volver.

![Rostros](docs/captura-rostros.png)

## Personalizar jugadores y equipaciones (JSON)
Bloque `look` de un jugador en `data/rosters.json`. Todos los campos son opcionales:
```json
"look": {"skin": 2, "hair": "rizado", "hair_color": "#2a1a10", "facial_hair": "perilla",
         "eyes": "#3a5a7a", "height": 1.84, "foot": "L", "boots": "#d01818",
         "face": {"nariz_grande": 0.6, "menton_marcado": 0.4}, "celebration": "celebrate_arms"}
```
- `skin`: índice de 0 (claro) a 5 (oscuro) o un color.
- `face`: rasgos de 0 a 1. Los nombres son los once de arriba en minúsculas y con guion bajo: `nariz_grande`, `nariz_chata`, `nariz_fina`, `mandibula_ancha`, `menton_marcado`, `pomulos_altos`, `cejas_prominentes`, `cara_alargada`, `cara_redonda`, `labios_gruesos`, `orejas_grandes`.

Bloque `kit` de un equipo (en `rosters.json` o `teams.json`):
```json
"kit": {"pattern": "vertical_stripes", "stripes": 5, "stripe_color": "#FFFFFF", "sleeve_color": "#C71924",
        "trim_color": "#FFFFFF", "number_color": "#FFFFFF", "shorts_color": "#FFFFFF", "socks_color": "#C71924"}
```
- `pattern` admite `plain`/`liso`, `vertical_stripes`/`rayas`, `hoops`/`aros`, `halves`/`mitades`, `sash`/`banda` y `pinstripes`/`rayas_finas`.
- `stripes` (número de rayas) se aplica a las rayas y a las rayas finas.
- El color principal es el del equipo: `primary_color` en `rosters.json` y `color` en `teams.json`.

## Prueba automática y capturas
```
godot --headless --fixed-fps 60 -- --autotest                 # CPU contra CPU, partes de 60 s
godot --headless --fixed-fps 60 -- --autotest --human         # el local recibe pulsaciones simuladas
godot --headless --fixed-fps 60 -- --autotest --teams=3,2     # equipos por índice (local,visitante)
```
Imprime los eventos del partido, estadísticas y el resultado final, y sale con error si el balón abandona el mundo.

Las capturas necesitan ventana, no `--headless`:
```
godot --fixed-fps 60 -- --autotest --shot=partido.png             # a los pocos segundos de juego
godot --fixed-fps 60 -- --autotest --human --goalshot --shot=gol.png  # primer plano del primer gol
godot -- --viewer=0,9,0,2.5 --shot=jugador.png                    # visor: equipo,jugador,ángulo,distancia
```

## Regenerar los recursos
El GLB, las texturas de los dorsales y los datos de la cabeza ya vienen generados. Para rehacerlos, desde `football-legacy/`:
```
blender -b --python tools/blender/build_footballer.py   # assets/characters/footballer.glb (probado con Blender 5.3)
python3 tools/make_glyphs.py                            # assets/kits/*.png y scripts/kit_glyphs.gd (Pillow)
```
`tools/blender/data/cabeza_base.json` sale del paquete *Human Base Meshes* de Blender Studio (v1.4.1, CC0), en https://download.blender.org/demo/asset-bundles/human-base-meshes/. Ese paquete solo hace falta para volver a extraer la cabeza:
```
blender -b --disable-autoexec --python tools/blender/extract_head.py -- ruta/human_base_meshes_bundle.blend
```

## Estructura
```
scenes/main.tscn             Escena principal
scripts/main.gd              Partido: fases, reglas, posesión, control humano, IA, cámara, HUD, menú, visor
scripts/footballer.gd        Futbolista: datos, movimiento con inercia, colocación por posición
scripts/player_visual.gd     Modelo animado: mallas, materiales, AnimationTree, acciones
scripts/player_look.gd       Aspecto del jugador (piel, pelo, rasgos, estatura...) y lectura del bloque "look"
scripts/secondary_motion.gd  Mirada, pelo y faldón con muelles
scripts/shirt_print.gd       Dorsal y nombre de la camiseta
scripts/kit_glyphs.gd        Métricas de los caracteres (generado)
scripts/player_data.gd       Atributos
scripts/roster_database.gd   Carga de equipos JSON
scripts/pitch_builder.gd     Estadio, campo y porterías
scripts/radar.gd             Radar
shaders/                     Piel, ojos, pelo, camiseta y resto de la equipación
assets/characters/           Futbolista (GLB)
assets/kits/                 Números y letras de los dorsales
tools/                       Generadores del modelo, la cabeza y los caracteres
data/                        Equipos
```

## Límites actuales
- El pelo son capas sobre el cuero cabelludo (no mechones sueltos). Solo la melena, la coleta y el faldón tienen física; el resto de la ropa se mueve con el esqueleto.
- Sin animación facial (parpadeo, boca) ni texturas de piel.
- Sin faltas, fueras de juego, tarjetas, cambios ni penaltis.
- Los equipos no cambian de campo en el descanso.
- Solo teclado, para un jugador.
- El equilibrio de la IA se ha ajustado con partidos simulados; hay que afinarlo jugando.

## Derechos y créditos
- La cabeza base procede de *Human Base Meshes* de Blender Studio, publicada como CC0 1.0 (dominio público).
- Los números y letras de los dorsales se generan con Noto Sans (SIL Open Font License 1.1).
- Las plantillas de `rosters.json` usan nombres reales como datos de referencia para un prototipo privado. Los rostros son genéricos y no reproducen a esas personas. Para distribuir el juego hacen falta licencias de nombres, imágenes y equipaciones, o sustituirlas por equipos ficticios (como los de `teams.json`).

## Exportación
El proyecto usa el renderizador Compatibility. Al exportar, añade `data/*.json` al filtro de archivos no-recurso del preset para que se incluyan los equipos.
