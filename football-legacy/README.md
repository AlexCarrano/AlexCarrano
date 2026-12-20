# Football Legacy 3D — Godot 4

![Partido](docs/captura-partido.jpg)

Juego de fútbol 3D original centrado en el ritmo clásico: control preciso, pases asistidos, barra de potencia y cámara de retransmisión lateral.

![Menús](docs/menus.jpg)

## Abrir el proyecto
1. Instala Godot 4.3 o posterior.
2. Importa `football-legacy/project.godot`.
3. Ejecuta con F5. El menú principal ofrece:
   - **Partido amistoso**: eliges los dos equipos (con su escudo y sus medias de ataque, medio y defensa), la dificultad, la duración, el estadio, la hora y la cámara. El estadio de fondo cambia al momento. Después ajustas la alineación.
   - **Copa Legacy**: dieciséis selecciones en cuatro grupos, cuartos, semifinales y final (ver más abajo).
   - **Plantillas**: el visor de jugadores.
   - **Opciones**: cámara, nombre sobre el jugador, radar y controles (distribución de teclado y mando, y reasignación de cada acción).
   - «Liga» y «Master League» aparecen como próximamente.

## Controles
Distribución por defecto: una mano en las flechas y la otra en S, D, A y W.

![Opciones: controles](docs/controles.jpg)

| Teclado | Mando | Con balón | Sin balón (defendiendo) |
|---|---|---|---|
| Flechas | Stick izquierdo / cruceta | Conducir | Moverse |
| S | A | Pase raso al compañero en la dirección indicada | Mantener: presión al poseedor |
| D | X | Tiro: mantén para cargar potencia y apunta con la dirección | Entrada |
| W | Y | Pase al hueco, por delante del compañero | — |
| A | B | Pase alto / centro | — |
| Espacio | RB / RT | Esprintar: el balón se adelanta a toques | Esprintar |
| Q | LB / LT | — | Cambiar al jugador más cercano al balón |
| Esc | Start | Pausa | Pausa |

En **Opciones → Controles** se elige otra distribución de teclado (WASD + J K L I, o la clásica E, R, Q, Espacio con Mayús para esprintar) o de mando (tiro en X o en B), la zona muerta del stick, y se puede reasignar cada acción: pulsa la casilla y después la tecla o el botón nuevo; si ya lo usaba otra acción, se intercambian. La configuración se guarda (`user://controles.cfg`) y «Restablecer» vuelve a la de fábrica. Con un mando tipo PlayStation los botones se muestran con sus nombres (Cruz, Círculo…). Los mandos no se han probado con un mando físico.

Puedes cargar el tiro o el pase antes de que llegue el balón: al soltar la tecla se golpea al primer toque. Si lo sueltas cuando el balón va por delante tras un toque largo, el golpeo sale en cuanto el jugador lo alcanza.

### Sensación de juego
- **Golpeo con preparación**: con el balón controlado, el jugador planta el pie de apoyo y arma la pierna antes del contacto (unos 0,12 s en un pase, 0,17 s en un pase alto y entre 0,15 y 0,25 s en un tiro, según la potencia). Mientras tanto frena, se orienta hacia el objetivo y se le puede quitar el balón. Al primer toque no hay preparación.
- **Pases tensos**: el pase raso sale fuerte y llega al compañero a 8,5-15 m/s según lo cargado; los tiros salen a 17,5-32 m/s.
- **Movimiento con peso**: los jugadores arrancan despacio, frenan en seco y a toda velocidad no pueden girar de golpe. Cada giro cuesta velocidad y, para darse la vuelta, primero frenan. El cuerpo gira a ritmo constante.
- **Control**: recibir un balón fuerte frena al receptor un instante (menos cuanto mejor regateador).

En la pausa puedes seguir, cambiar la alineación y el sistema, cambiar la cámara, ver los controles o abandonar el partido.

## Qué incluye
### Juego
- **Campo reglamentario** (105 × 68 m): bandas, líneas de meta, medio campo, círculo central, áreas, puntos de penalti, semicírculos, esquinas con banderines. Suelo con colisión física.
- **Porterías** con postes y larguero sólidos (el balón rebota) y red que lo frena.
- **Balón** de tamaño real (radio 11 cm, 430 g), bote, resistencia a la rodadura y efecto de giro visible.
- **Posesión y conducción**:
  - al trote, el balón va pegado al pie;
  - al esprintar, el jugador se lo adelanta a toques: sale por delante y lo vuelve a alcanzar. Entre toque y toque no se puede golpear, se gira peor y es más fácil que te lo quiten. Cuanto mejor regateador, más cortos y seguidos son los toques.
  - Disputas 1 contra 1 según los atributos de defensa y regate, y entradas con riesgo de quedarse tirado.
- **Tiro** con potencia. La puntería depende del atributo de tiro, la presión rival, la distancia, el cansancio y el exceso de potencia (se puede ir por encima del larguero). Los tiros fuertes llevan algo de efecto.
- **Pases**:
  - raso, alto y al hueco, con receptor asistido y adelantado al movimiento; el control cambia al receptor automáticamente;
  - el pase raso llega más vivo cuanto más se carga;
  - el pase al hueco va al espacio por delante del compañero y la IA también lo usa;
  - los centros desde la banda llevan efecto hacia la portería.
- **Física del balón**: resistencia del aire (frena más cuanto más rápido va), efecto lateral en el aire, rozamiento del césped y bote algo más vivo. Antes de golpear un balón alto se simula su vuelo con las mismas cuentas del partido, así que cae donde se apunta (en las pruebas, a menos de 1 m de media).
- **Energía**: correr cansa y esprintar, el triple (menos cuanto mejor físico); andar apenas recupera, y en el descanso se recupera algo. El cansancio se acumula: en las pruebas, al final del partido los defensas rondan el 75 %, los medios el 65 % y los delanteros la mitad, y el que más esprinta acaba peor. El desgaste se adapta a la duración elegida. Cansado, el jugador corre menos y pierde precisión. La barra está bajo el nombre del jugador controlado.
- **Alineación y sistemas**: siete sistemas (4-4-2, 4-3-3, 4-2-3-1, 4-1-2-1-2, 4-5-1, 3-5-2 y 5-3-2) en una pizarra. Al elegir un sistema, cada jugador va al puesto más parecido al suyo. Pulsando dos jugadores se intercambian, y se ve si juegan en su puesto, se adaptan o están fuera de sitio. La ficha muestra un hexágono con velocidad, tiro, pase, regate, defensa y físico. El sistema se puede cambiar en la pausa. La CPU juega con el sistema de su equipo.
- **IA**: bloque que bascula con el balón, presión, cobertura, conducción evitando rivales, decisión de pase, pase al hueco o tiro según la situación. Porteros que se colocan, salen, atajan, rechazan y sacan. Que el portero pare depende de por dónde pasa el balón respecto a su cuerpo, de su velocidad y de la calidad del portero.
- **Reglas**: goles, saques de banda (con el balón sobre la cabeza), de puerta, de esquina y de centro; dos partes con descanso y final.
- **Datos**: carga `data/rosters.json` (plantillas completas), `data/nations.json` (catorce selecciones con jugadores de nombres inventados) y `data/teams.json` (clubes genéricos con plantilla generada). Los atributos se derivan de la valoración y la posición si el JSON no los trae.
- **Selecciones y banderas**: las dieciséis selecciones llevan la bandera de su país en los menús, el marcador, la copa y la grada, donde su afición ondea banderas. Los clubes muestran un escudo y un estandarte dibujados con los colores de su camiseta.
- **Interfaz**:
  - marcador con la bandera de cada selección (o el escudo del club), reloj y parte;
  - apellido y flecha sobre el jugador controlado (se ocultan en el primer plano del gol);
  - ficha abajo a la izquierda con su puesto, dorsal, nombre, energía y potencia del golpeo;
  - radar abajo en el centro.
- **Cámaras**: amplia (todo el ancho del campo), normal (la de serie) y cercana. Se eligen al preparar el partido, en Opciones o en la pausa. Están cerca del juego para que los jugadores se vean grandes (con la normal, unos 65 píxeles de alto a 720p en el centro de la imagen) y siguen el balón hasta la banda más cercana sin perderlo. Las tres se han comprobado contra la geometría de los cuatro estadios para que no atraviesen ninguna grada.
- **Final del partido**: resultado con goleadores y minuto, posesión, tiros, tiros a puerta y córneres. En el amistoso se puede jugar la revancha; en la copa se vuelve a la clasificación o al cuadro y, tras la final, llega la entrega del trofeo.

### Copa Legacy
![Copa Legacy: grupos, cuadro, presentación de la final y entrega del trofeo](docs/copa.jpg)

- **Sorteo**: las dieciséis selecciones se reparten en cuatro bombos según su fuerza y cada grupo recibe una de cada bombo. Las filas de los grupos van entrando bombo a bombo; Intro, Esc o un clic completan el sorteo de golpe. Si eliges un club, entra en lugar de la selección más débil.
- **Fase de grupos**: tres jornadas a una vuelta. Cada tabla muestra PJ, G, E, P, DG y puntos, marca a los dos que pasan y a tu equipo, y da los resultados de la última jornada y los cruces de la siguiente. Los demás partidos se simulan según la fuerza de los equipos.
- **Cuadro final**: cuartos (el primero de un grupo contra el segundo de otro), semifinales y final. Cada cruce muestra el marcador y, si hubo empate, los penaltis. Las casillas sin decidir dicen de dónde saldrá cada equipo («1.º Grupo A», «Ganador de cuartos 2») y tu camino va resaltado. Se pasa de los grupos al cuadro con un botón.
- **Presentación de cada partido**: antes de jugar, una cortinilla con la fase (fase de grupos con la jornada y el grupo, cuartos de final, semifinal o «La gran final»), los dos equipos con su bandera, cómo llegó cada uno («Cuartos de final: ganó a Inglaterra 2-1», «1.º del Grupo A · 7 pts»), el estadio y la hora. En la final, los rayos y las líneas son dorados. Intro sigue a la alineación y Esc vuelve a la copa.
- **La final** se juega de noche en el Estadio Olímpico Sierra.
- **Entrega del trofeo**: al acabar la final, el campeón va al centro del campo y la cámara se acerca mientras el capitán sostiene la copa. Al levantarla:
  - el capitán la alza varias veces y sus compañeros saltan y celebran a su alrededor;
  - los subcampeones miran desde un lado, algunos cabizbajos;
  - cae confeti con los colores del campeón, vuelan serpentinas doradas y plateadas, saltan fuentes de chispas y estallan fuegos artificiales;
  - la afición del campeón celebra, la rival calla, y los videomarcadores dicen «¡CAMPEONES!»;
  - un rótulo con la bandera presenta al campeón mientras la cámara gira despacio alrededor del grupo.

  El trofeo es un diseño original hecho por código (copa de dos asas sobre una peana de piedra verde). Intro salta hasta el momento de levantarla y después vuelve al cuadro de la copa.

![Entrega del trofeo](docs/copa-trofeo.jpg)

### Apartado visual
![Primer plano de un gol](docs/captura-gol.jpg)

- **Futbolista con esqueleto** (38 huesos) generado por script en Blender y exportado a GLB. Las proporciones son compactas y robustas: piernas y cuello más cortos, tronco cuadrado (hombros anchos, cintura poco entallada y sección más rectangular que ovalada), caderas más anchas, miembros más gruesos y cabeza algo mayor. Los golpeos tienen un armado amplio y una continuación alta, y la carrera se hunde y rebota más, con los brazos bombeando. La malla mide 1,70 m. Cada jugador conserva su estatura relativa: la ficha de 1,80 m equivale a la malla base.
- **Cabeza realista** basada en la malla de dominio público (CC0) *Human Base Meshes* de Blender Studio, encajada en el cuello del cuerpo y con ojos propios. Tiene 11 rasgos ajustables (formas clave): nariz grande, chata o fina; mandíbula ancha; mentón marcado; pómulos altos; cejas prominentes; cara alargada o redonda; labios gruesos y orejas grandes. Hay 6 tonos de piel y 5 colores de ojos.
- **Rostros genéricos y estables**: el aspecto se deriva del nombre del jugador, así que siempre sale igual, y no reproduce la imagen de personas reales. Cada dato puede fijarse en el JSON (ver abajo).
- **Pelo**: 8 peinados (corto, peinado, rapado, rizado, cresta, melena, coleta, calvo) y 4 tipos de vello facial (barba corta, barba, perilla, bigote) con el borde fundido con la piel. Hay 6 colores de pelo.
- **Pelo con movimiento**: la melena y la coleta son cadenas de muelles con inercia, aire y gravedad, y chocan con la cabeza.
- **Equipaciones**:
  - camiseta con dibujo (liso, rayas, aros, mitades, banda diagonal, rayas finas, cuadros), mangas, ribetes y escudo;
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

### Estadios
![Los cuatro estadios](docs/estadios.jpg)

Hay cuatro estadios originales. Se construyen por código (`scripts/stand_geometry.gd`) a partir de la descripción de sus tribunas, y en el menú se eligen junto con la hora del partido (día, atardecer o noche):
- **Estadio del Puerto**: cuenco cerrado de dos anfiteatros con cubierta continua, focos en el borde de la cubierta, cinta LED entre los dos pisos y dos videomarcadores colgados. Alrededor, una ciudad.
- **Parque Ribera**: cuatro tribunas rectas, una tribuna principal de dos pisos, un fondo de pie, torres de focos en las esquinas y casas alrededor.
- **Estadio Olímpico Sierra**: gran estadio con pista de atletismo, cubierta solo sobre las rectas, cuatro torres de focos y montañas.
- **Campo Municipal**: tribuna cubierta pequeña, graderíos de pie, seis postes de luz, vallas impresas y árboles.

Lo que tiene cada estadio:
- **Gradas**:
  - asientos con pasillos, vomitorios y colores por zonas;
  - antepechos pintados o con pantalla LED;
  - cubiertas de chapa grecada con lucernarios, pilares y escaleras.
- **Público**: de unos 1.200 espectadores en el Municipal a unos 32.000 en el Olímpico. Cada uno es una silueta propia (pelo o gorra, ropa, bufanda) que lleva los colores del equipo al que anima, y la afición visitante se agrupa en su sector. Su reacción:
  - se anima cuando su equipo ataca y se levanta en las ocasiones;
  - con un gol salta y levanta los brazos, mientras la afición rival se queda sentada;
  - en los partidos de selecciones ondea banderas de su país, y en los de clubes, estandartes con sus colores.
- **Vallas LED** con patrocinadores inventados que van rotando. Con un gol todas muestran «¡GOL!».
- **Videomarcadores** con el resultado y el reloj en directo, y **banquillos** con suplentes y cuerpo técnico.
- **Césped**:
  - de color algo apagado, para que las camisetas resalten;
  - cinco dibujos de corte cuyas franjas cambian con el ángulo de la cámara;
  - desgaste en las áreas y el centro;
  - líneas nítidas a cualquier distancia;
  - zonas técnicas y, en el Olímpico, pista de atletismo.
- **Cielo y luz**:
  - de día, sol con sombras y nubes;
  - al atardecer, sol bajo, cielo naranja y sombras largas;
  - de noche, focos encendidos, estrellas y ventanas iluminadas en los edificios.
- **Sombras de los focos**: cada jugador proyecta una sombra alargada por cada torre de luz, que crece cuanto más lejos está de ella (la «X» de los partidos de noche; de día y al atardecer, tenue). Bajo los pies hay siempre una mancha de contacto. El balón tiene la suya, que se aclara cuando sube y, de noche, se separa en una por foco para calcular dónde cae.
- **Porterías y banderines**: la red tiene malla en rombo, se comba donde entra el balón y vuelve oscilando. Los banderines de córner ondean.
- **Presentación del partido**: antes del saque, la cámara entra desde el aire hasta el plano de juego. Se salta con Espacio, E o Intro.

![Partido de noche](docs/captura-noche.jpg)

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
- `pattern` admite `plain`/`liso`, `vertical_stripes`/`rayas`, `hoops`/`aros`, `halves`/`mitades`, `sash`/`banda`, `pinstripes`/`rayas_finas` y `checks`/`cuadros`.
- `stripes` (número de rayas) se aplica a las rayas y a las rayas finas.
- El color principal es el del equipo: `primary_color` en `rosters.json` y `nations.json`, y `color` en `teams.json`.

Una selección se distingue por el campo `flag` (en `rosters.json` o `nations.json`): el nombre de su bandera en `assets/flags/` sin la extensión, por ejemplo `"flag": "brasil"`. Un equipo sin `flag` se trata como club.

## Prueba automática y capturas
```
godot --headless --fixed-fps 60 -- --autotest                 # CPU contra CPU, partes de 60 s
godot --headless --fixed-fps 60 -- --autotest --human         # el local recibe pulsaciones simuladas
godot --headless --fixed-fps 60 -- --autotest --teams=BRA,ESP   # equipos por abreviatura o por índice (local,visitante)
godot --headless --fixed-fps 60 -- --autotest --stadium=2 --time=2   # estadio 0-3 y hora 0 día, 1 atardecer, 2 noche
godot --headless --fixed-fps 60 -- --autotest --half=180      # partes de 180 s, como la duración de serie
```
Las abreviaturas, en el orden de los índices (0 a 17): ARG, FRA, BRA, ALE, ESP, ING, POR, PBA, ITA, CRO, URU, COL, MAR, SEN, MEX, JPN y los clubes AZU y ROJ.

Imprime los eventos del partido, las estadísticas, el registro de goles, la energía de cada línea en el descanso y al final, y el resultado. También da el error medio y máximo de caída de los balones altos. Sale con error si el balón abandona el mundo. `--stadium=`, `--time=` y `--camera=` (0 amplia, 1 normal, 2 cercana) también sirven al abrir el juego normal.

Las capturas necesitan ventana, no `--headless`:
```
godot --fixed-fps 60 -- --autotest --shot=partido.png             # a los pocos segundos de juego
godot --fixed-fps 60 -- --autotest --introshot --shot=intro.png   # en mitad de la presentación aérea
godot --fixed-fps 60 -- --autotest --netshot --shot=red.png       # primer gol, con la red en su máxima comba
godot --fixed-fps 60 -- --autotest --human --goalshot --shot=gol.png  # primer plano del primer gol
godot -- --viewer=0,9,0,2.5 --shot=jugador.png                    # visor: equipo,jugador,ángulo,distancia
godot -- --uishot=alineacion --shot=menu.png                       # pantallas: menu, amistoso, copa, alineacion,
                                                                   # opciones, partido, pausa, resultado, sorteo,
                                                                   # grupos, cuadro, campeon, fase, fase_final
godot -- --uishot=ceremonia --stadium=2 --time=2 --at=6 --shot=t.png  # entrega del trofeo, a los 6 s
```

## Regenerar los recursos
El GLB, las texturas de los dorsales y los datos de la cabeza ya vienen generados. Para rehacerlos, desde `football-legacy/`:
```
blender -b --python tools/blender/build_footballer.py   # assets/characters/footballer.glb (probado con Blender 5.3)
python3 tools/make_glyphs.py                            # assets/kits/*.png y scripts/kit_glyphs.gd (Pillow)
python3 tools/make_ads.py                               # assets/stadium/ads.png: anuncios de las vallas (Pillow)
python3 tools/make_nations.py                           # data/nations.json: selecciones con jugadores inventados
python3 tools/make_flags.py                             # assets/flags/*.png: banderas (Pillow)
```
`tools/blender/data/cabeza_base.json` sale del paquete *Human Base Meshes* de Blender Studio (v1.4.1, CC0), en https://download.blender.org/demo/asset-bundles/human-base-meshes/. Ese paquete solo hace falta para volver a extraer la cabeza:
```
blender -b --disable-autoexec --python tools/blender/extract_head.py -- ruta/human_base_meshes_bundle.blend
```

## Estructura
```
scenes/main.tscn             Escena principal
scripts/main.gd              Partido: fases, reglas, posesión, física del balón, control humano, IA, cámara,
                             flujo de pantallas, pausa, visor
scripts/footballer.gd        Futbolista: datos, movimiento con inercia, energía, puesto en el sistema
scripts/formations.gd        Sistemas de juego, abreviaturas de puesto y reparto automático de jugadores
scripts/camera_rig.gd        Tipos de cámara de juego
scripts/cup.gd               Copa: sorteo por bombos, grupos y clasificación, cuadro, simulación de los demás
                             partidos y penaltis
scripts/ceremony.gd          Entrega del trofeo: colocación de los equipos, levantamiento, cámara, confeti,
                             serpentinas, chispas y fuegos artificiales
scripts/trophy.gd            Trofeo de la copa (geometría por código)
scripts/flag_art.gd          Banderas de las selecciones y estandartes de los clubes
scripts/ui/                  Menú principal, preparación del partido, alineación, copa (grupos, sorteo y cuadro),
                             presentación de fase, rótulo del campeón, opciones, pausa, marcador del partido,
                             resultado final, escudos y banderas, y estilo común
scripts/player_visual.gd     Modelo animado: mallas, materiales, AnimationTree, acciones
scripts/player_look.gd       Aspecto del jugador (piel, pelo, rasgos, estatura...) y lectura del bloque "look"
scripts/secondary_motion.gd  Mirada, pelo y faldón con muelles
scripts/shirt_print.gd       Dorsal y nombre de la camiseta
scripts/kit_glyphs.gd        Métricas de los caracteres (generado)
scripts/player_data.gd       Atributos
scripts/roster_database.gd   Carga de equipos JSON
scripts/pitch_builder.gd     Suelo físico, porterías con red y banderines
scripts/stadium.gd           Estadios: diseños, luz y cielo por hora, público, vallas, marcadores, banquillos, alrededores
scripts/ground_shadows.gd    Sombras de los focos y de contacto bajo jugadores y balón
scripts/stand_geometry.gd    Geometría de tribunas: gradas, antepechos, cubiertas, pilares y posición de cada espectador
scripts/radar.gd             Radar
shaders/                     Jugador (piel, ojos, pelo, equipación), estadio (césped, asientos, público, banderas
                             de la grada, vallas, focos, cubiertas, edificios, red, banderines, cielo), oro del
                             trofeo y chispas
assets/characters/           Futbolista (GLB)
assets/kits/                 Números y letras de los dorsales
assets/stadium/              Anuncios de las vallas
assets/flags/                Banderas de las selecciones
tools/                       Generadores del modelo, la cabeza, los caracteres, los anuncios, las selecciones
                             y las banderas
data/                        Equipos y selecciones
```

## Límites actuales
- El pelo son capas sobre el cuero cabelludo (no mechones sueltos). Solo la melena, la coleta y el faldón tienen física; el resto de la ropa se mueve con el esqueleto.
- Sin animación facial (parpadeo, boca) ni texturas de piel.
- Sin faltas, fueras de juego, tarjetas ni cambios: las plantillas tienen once jugadores y no hay suplentes. Los penaltis de la copa se simulan, no se juegan.
- Los equipos no cambian de campo en el descanso.
- Un solo jugador humano. El mando está configurado pero no se ha probado con uno físico.
- El público son siluetas dibujadas sobre planos que miran al campo, no modelos 3D. Las sombras de los focos están pintadas sobre el césped (no salen de la luz) y no tienen la silueta exacta del jugador.
- El equilibrio de la IA se ha ajustado con partidos simulados (de CPU contra CPU con partes de 180 s salen de 1 a 4 goles); hay que afinarlo jugando.

## Derechos y créditos
- La cabeza base procede de *Human Base Meshes* de Blender Studio, publicada como CC0 1.0 (dominio público).
- Los números y letras de los dorsales y los anuncios de las vallas se generan con Noto Sans (SIL Open Font License 1.1).
- Los estadios, los menús, el marcador, los escudos, la Copa Legacy y su trofeo son diseños originales, y los patrocinadores de las vallas son marcas inventadas. No se ha extraído ni usado contenido de otros juegos: las referencias de otros juegos solo se han usado para estudiar el ritmo y el manejo.
- Las banderas son las de los países, dibujadas por `tools/make_flags.py`. Las selecciones de `nations.json` no llevan escudos de federación y sus jugadores tienen nombres inventados.
- Las plantillas de `rosters.json` usan nombres reales como datos de referencia para un prototipo privado. Los rostros son genéricos y no reproducen a esas personas. Para distribuir el juego hacen falta licencias de nombres, imágenes y equipaciones, o sustituirlas por equipos ficticios (como los de `teams.json`).

## Exportación
El proyecto usa el renderizador Compatibility. `export_presets.cfg` trae dos presets, Windows Desktop y Linux (64 bits). Los dos incluyen `data/*.json` (los equipos) y meten los datos del juego dentro del ejecutable. Con las plantillas de exportación de Godot 4.3 instaladas, desde `football-legacy/`:
```
godot --headless --export-release "Windows Desktop" export/windows/FootballLegacy3D.exe
godot --headless --export-release "Linux" export/linux/FootballLegacy3D.x86_64
```
El ejecutable de Windows no está firmado, así que Windows puede avisar la primera vez que se abre. Necesita una tarjeta gráfica con OpenGL 3.3.
