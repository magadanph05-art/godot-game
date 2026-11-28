# Diseño: el caballero (personaje jugador)

Fecha: 2026-11-28 · Proyecto: `godot-game` (Godot 4.3, Forward+, PC)

## Intención

El juego es un **survival de oleadas en 3D**: el jugador aguanta oleadas de enemigos, sube de
nivel y en cada nivel elige mejoras. Este diseño cubre solo el primer paso: **el personaje jugador**,
un caballero con identidad visual propia que se controla en tercera persona con movimiento basado en
físicas (no atraviesa suelo, paredes ni objetos, ni siquiera durante la voltereta).

El usuario quiere un diseño **propio** (no un asset de terceros), aunque sea low-poly.

## Objetivos

1. Modelo 3D original del caballero, generado por un script de Blender versionado en el repo, de modo
   que se pueda regenerar y retocar.
2. Aspecto: **armadura de placas blanca con ribetes dorados, yelmo con visera, capa roja, espada
   "divina"** (hoja dorada luminosa con brillo suave).
3. **Proporciones heroicas**: humanas y esbeltas, ~7 cabezas de alto, ~1,85 m de altura total.
4. Esqueleto (rig) y animaciones propias: reposo, caminar, correr, voltereta, salto (impulso, en el aire, caída/aterrizaje) y un combo de 3 espadazos.
5. Cámara en **tercera persona tras el hombro**, orbitando con el ratón.
6. Controlador físico: movimiento relativo a la cámara, el caballero se gira hacia donde se mueve,
   colisiones correctas en todo momento, voltereta con recarga.
7. La capa se mueve con físicas (inercia al correr, girar y rodar) sin atravesar el cuerpo.

## No-objetivos (en esta fase)

- Enemigos, daño, vida, oleadas, subida de nivel y mejoras (fases posteriores).
- Los espadazos tienen animación pero no golpean nada todavía (sin hitbox funcional).
- Sonido, HUD, menús.
- Texturas pintadas a mano, realismo o detalle fino (arañazos, grabados).

## Anti-objetivos (sería un fracaso aunque "funcione")

- Que el caballero atraviese el suelo, las cajas o paredes en cualquier acción, incluida la voltereta.
- Que la capa atraviese el cuerpo o las piernas de forma visible y constante.
- Que se vea genérico o "de prototipo" (cápsulas grises): debe leerse claramente como un caballero
  blanco y dorado con capa roja.
- Que el modelo quede acoplado al código: cambiarlo por otro modelo más adelante no debe obligar a
  reescribir controles ni físicas.

## Restricciones

- Godot **4.3** estable, renderizador Forward+, objetivo PC con teclado y ratón.
- Blender se ejecuta en el entorno de desarrollo en modo sin interfaz (`blender -b -P script.py`); se
  instala con `apt-get install blender` (Blender 4.0, comprobado disponible). El script debe funcionar
  en esa versión.
- Godot 4.3 para verificar: el binario oficial de Linux ya descargado en el entorno de la sesión; se
  ejecuta sin interfaz para importar/probar y bajo `xvfb-run` con `--rendering-driver opengl3` para
  capturas (no hay GPU; las capturas se ven algo peor que con Forward+). Ninguno de los dos se añade
  al repositorio.
- Todo el modelado y animación se hace **por código**: no hay artista ni edición manual.
- Formato de intercambio: **glTF binario (`.glb`)** con malla, esqueleto, materiales y animaciones.
- Godot 4.3 no incluye `SpringBoneSimulator3D` (llega en 4.4): la física de la capa se resuelve
  con lo que hay en 4.3.

## Enfoques considerados

| Enfoque | Ventajas | Inconvenientes |
|---|---|---|
| A. Asset CC0 ya animado (KayKit/Quaternius), recoloreado + capa + espada | Rápido, buenas animaciones desde el día 1 | Estilo ajeno, no es un diseño propio |
| **B. Modelo, rig y animaciones generados por script de Blender** | Diseño 100 % propio, reproducible y versionado | Más lento; animación procedural tiende a la rigidez; acabado low-poly |
| C. Formas básicas en Godot con animación por código | Sin dependencias | Aspecto de prototipo/juguete |

**Elegido: B**, por decisión del usuario (quiere un caballero propio). Riesgo asumido: la calidad de
las animaciones; se mitiga con curvas de animación suavizadas, solapamiento (overlap) entre partes y
revisión visual con capturas en cada paso.

## Decisiones tomadas

### Aspecto
- Paleta: blanco marfil para placas (ligeramente metálico, rugosidad media), dorado para ribetes,
  hebillas, guarda y pomo; rojo intenso para la capa (tela, sin brillo); gris oscuro/cuero para
  juntas, cinturón y guantes interiores.
- Yelmo cerrado con visera (ranura oscura), cresta o detalle dorado sobrio.
- Hombreras grandes pero dentro de proporciones heroicas; peto con detalle dorado central
  (emblema simple, p. ej. un sol o una cruz estilizada) — *decisión de Claude, ajustable*.
- Espada larga a una mano: hoja con material emisivo dorado claro; el brillo lo produce el *glow*
  del entorno (ya activado en `main.tscn`) más una luz puntual suave y débil pegada a la hoja.
- Capa: desde los hombros hasta la parte posterior de las rodillas.
- Low-poly estilizado con sombreado plano o suavizado por partes; materiales de color sin texturas.

### Cámara y controles
- Cámara orbital tras el hombro (ligeramente desplazada a la derecha), con `SpringArm3D` para que no
  atraviese paredes; rotación con el ratón, inclinación vertical limitada.
- Movimiento relativo a la cámara; el caballero rota suavemente hacia la dirección de movimiento.
- Mapa de teclas (sustituye al de primera persona):

  | Acción | Tecla |
  |---|---|
  | Moverse | W A S D |
  | Correr | Shift izquierdo |
  | Saltar | Espacio |
  | Voltereta | Ctrl izquierdo (sustituye a "agacharse", que se elimina) |
  | Atacar (combo) | Clic izquierdo |
  | Interactuar / Inventario / Apuntar | E / Tab / Clic derecho — reservadas, sin uso aún |
  | Soltar ratón | Esc |

### Físicas y movimiento
- El jugador sigue siendo un `CharacterBody3D` con colisión de cápsula (radio ≈0,35 m, alto ≈1,8 m);
  la física es la de colisión cinemática de Godot (`move_and_slide`), no un cuerpo rígido.
- **Voltereta**: impulso en la dirección de entrada (o hacia delante si no hay entrada) de ≈4–5 m en
  ≈0,6 s, recarga ≈0,8 s, no se puede iniciar en el aire. La cápsula **no cambia de tamaño**
  durante la voltereta (evita quedar encajado al levantarse). Se expone un indicador de
  invulnerabilidad (i-frames) para cuando existan enemigos, sin efecto aún.
- La gravedad actúa siempre, también durante la voltereta y el ataque.
- **Dirección de la voltereta**: la de las teclas de movimiento pulsadas (relativa a la cámara); sin
  teclas, hacia donde mira el caballero.
- **Dirección del ataque (decisión del usuario)**: hacia donde mira la **cámara** (proyectada en el
  plano horizontal). Al iniciar cada espadazo el caballero gira rápidamente hacia esa dirección.
- Ataque: combo de 3 golpes encadenables pulsando de nuevo dentro de una ventana de tiempo; durante
  el golpe el desplazamiento se reduce mucho y hay un pequeño avance hacia delante.

### Qué interrumpe a qué (*decisión de Claude, estilo acción clásico, ajustable*)
- La **voltereta cancela** el final (recuperación) de un espadazo, pero no el instante del golpe.
- No se puede atacar en el aire ni saltar durante un espadazo o una voltereta.
- Al terminar la voltereta se puede atacar inmediatamente (empieza el combo desde el golpe 1).
- El combo se reinicia si no se pulsa a tiempo o si se rueda/salta.
- Caer de un borde durante un espadazo lo interrumpe y pasa al estado "en el aire".

### Arquitectura
- Script de generación: `tools/blender/build_knight.py` → genera `assets/models/knight/knight.glb`.
  El `.glb` generado también se versiona para que el proyecto abra sin tener Blender.
- `scenes/player/player.tscn`: `CharacterBody3D` + colisión + rig de cámara + un nodo hijo `Model`
  que instancia el modelo. El controlador **no** conoce la estructura interna del modelo: se
  comunica con él a través de un script de "visual" (`knight_visual.gd`) que expone una interfaz
  pequeña (estado de locomoción/velocidad, `play_roll()`, `play_attack(n)`, salto/aire/aterrizaje).
  Cambiar de modelo = otra escena que cumpla la misma interfaz.
- Animación en Godot mediante `AnimationTree` (máquina de estados + mezcla caminar/correr por
  velocidad).
- Capa: cadena de huesos en el `.glb`, simulada en Godot 4.3 con un script propio de muelles/verlet
  sobre esos huesos y colisión simple contra esferas/cápsulas del cuerpo (piernas y torso).

## Criterios de aceptación

1. Al abrir el proyecto y pulsar F5 se juega en tercera persona con el caballero visible.
2. Capturas de frente, espalda, perfil y en acción (correr, voltereta, espadazo) muestran
   armadura blanca y dorada, capa roja y espada luminosa, con proporciones heroicas.
3. Prueba automatizada que: camina, corre, rueda contra una caja y contra el suelo inclinado/plano,
   salta, y comprueba que la posición nunca queda por debajo del suelo ni dentro de una caja.
4. `tools/blender/build_knight.py` regenera el `.glb` desde cero sin pasos manuales.
5. Ningún error ni aviso de script al importar y ejecutar en Godot 4.3.

## Queda a criterio de quien lo construya

- Número de polígonos, topología exacta y estructura de huesos (esqueleto humanoide razonable).
- Valores finos de velocidades, tiempos, curvas y sensibilidad de cámara.
- Detalles decorativos menores de la armadura dentro de la paleta y el estilo.
- Si el sombreado es plano o suavizado por partes.

## Ampliación: movimiento fluido (2026-11-28)

Pedido por el usuario: que el movimiento no se sienta tosco (giros/arranques, cámara, animaciones
y combate encadenado). Decisiones de Claude:

- Aceleración 40 m/s² y frenada 60 m/s² separadas (media vuelta: ambas); 10 m/s² en el aire.
- Giro del modelo más rápido (16/s) e inclinación lateral de hasta 10° al girar corriendo.
- Cámara: el pivote sigue al caballero con retardo exponencial (20/s); la distancia se acorta al
  instante ante una pared y vuelve a 5 m/s; FOV 70° → 78° al correr. La cámara ya no es hija del
  `SpringArm3D` (este solo mide la distancia libre).
- Animaciones: zancadas más largas (walk 0,73 s, run 0,6 s) y escala de tiempo según la velocidad
  real (nodo `TimeScale`) para que los pies patinen menos; fundidos de 0,15 s; los espadazos ya no
  vuelven solos a `locomotion` (lo decide el controlador), así un combo no pasa por la pose de reposo.
- Combate: búfer de ataque de 0,2 s (un clic al final de la voltereta ataca al terminarla); moverse
  corta la recuperación del golpe desde 0,35 s; salto con margen tras salir de un borde (0,12 s) y
  búfer de salto antes de aterrizar (0,12 s).

## Ampliación: movimiento más humano (2026-11-28)

Pedido por el usuario: no patinar al bloquear, espada natural al moverse, movimiento más humano.

- Pasos en guardia: animaciones `block_walk_f/b` y `block_strafe_l/r` (0,8 s, ≈1,8 m/s) mezcladas
  en un `BlendSpace2D` según la dirección relativa a donde mira el caballero, con escala de tiempo.
- La espada se lleva baja y hacia atrás al andar/correr (separada de las piernas) y descansa baja
  en reposo; pruebas que miden la dirección de la hoja.
- Ciclo de paso: talón al apoyar y punta al despegar, caída de cadera del lado que vuela con leve
  desplazamiento lateral, codo izquierdo que se dobla al adelantar el brazo, y zancadas más cortas
  y frecuentes (walk 0,67 s, run 0,53 s). En reposo, leve cambio del peso entre piernas.

## Ampliación: espada envainada y espadazos humanos (2026-11-28)

Pedido por el usuario: la espada envainada hasta atacar, y ataques lo más humanos posible.

- Vaina en la cadera izquierda (parte de la malla, hueso `hips`); la espada es un objeto aparte
  (`Sword`) que `KnightVisual` pone en la mano (hueso `sword`) o en la vaina (hueso `hips`).
- Envainada: brazos libres al andar/correr (`idle_u`, `walk_u`, `run_u`), sin brillo. Desenvainada:
  el brazo derecho usa las animaciones con espada (mezcla `Blend2` filtrada al brazo).
- El primer ataque con la espada envainada es un tajo al desenvainar (`attack_draw`, impacto a
  0,2 s como los demás). Bloquear la desenvaina (`draw`, solo parte superior). Tras 5 s sin
  atacar ni bloquear la envaina (`sheathe`, solo parte superior: se puede andar a la vez).
- La postura de agarre en la vaina y el brazo de los espadazos se resolvieron numéricamente
  (mano y dirección de la hoja objetivo en cada fase) para que el cambio vaina↔mano no se note y
  el impacto ocurra delante del cuerpo.
- Espadazos con preparación, punto álgido, impacto, remate y asentamiento; la cadera adelanta
  al torso; paso adelante con la pierna contraria. Pruebas: la hoja recorre un arco curvo
  (> 1 m, curvatura > 12 cm, giro > 70°) y en el impacto la mano está delante y la hoja al frente.
- Las acciones urgentes (atacar, rodar, saltar) no esperan a que termine un fundido.

## Ampliación: animaciones de captura de movimiento (Mixamo) (2026-11-28)

Pedido por el usuario: movimiento como en Elden Ring. Las animaciones hechas por código se
sustituyen por capturas de movimiento de Mixamo (descargadas por el usuario en `tools/mixamo/`),
trasladadas al esqueleto del caballero por `tools/blender/retarget_mixamo.py`:

- Por hueso: giro respecto al reposo en espacio del mundo, con corrección de la dirección en
  reposo; en la mano, la hoja se alinea con el puño de Mixamo (meñique → índice). Sin
  desplazamiento horizontal (lo hace el juego); la altura de cadera se escala.
- Brazo izquierdo relajado parcialmente (el paquete es de espada y escudo); con la espada
  envainada, ambos brazos.
- Combo: impacto a 0,30 / 0,37 / 0,40 s y duración 0,7 / 0,8 / 0,93 s (más peso que antes).
  Con la espada envainada el primer golpe espera 0,3 s a desenvainar.
- Desenvainar = envainar al revés (la animación de Mixamo "Draw Sword 1" no sale de la cadera).
- Nuevas: recibir golpe y golpe bloqueado (parte superior) y muerte del caballero (estado DEAD).
- Saltos: siguen siendo los hechos por código.
- Agarre de la espada (2026-11-28, pedido del usuario): agarre de "apretón de manos" en vez de
  martillo; la hoja se inclina desde el eje del puño hacia la línea del antebrazo (GRIP_TILT = 1,0,
  ≈45°) y en reposo/carrera la muñeca baja 90° para llevar la espada baja y por delante.
- Combo más ágil: un golpe en cola empieza 0,15 s después del impacto del anterior, sin esperar a
  que termine su animación (0,45 / 0,52 s entre golpes).
- Segundo golpe: `slash (3)` (de pie) en lugar de `slash (5)` (se agachaba).
- Combo a una mano sin escudo (pedido del usuario): Mixamo `Standing Melee Attack Horizontal` →
  `Backhand` → `Downward`, usando solo el tramo del golpe; salto de Mixamo (`Jump`) troceado en
  impulso / aire / aterrizaje (en el aire sin subir la cadera: la altura la pone la física).
- Continuidad del combo (pedido del usuario): animaciones de enlace `attack_2_chain` y
  `attack_3_chain`, generadas en Blender (`make_chain`): empiezan exactamente en la postura en que
  el golpe anterior queda 5 fotogramas (0,167 s) después de su impacto, pasan en 0,2 s (con
  aceleración suave) a la postura de 4 fotogramas antes del impacto del golpe siguiente y siguen esa
  animación. Así el golpe encadenado no repite la preparación desde reposo. Impacto encadenado a
  0,333 s. Desde reposo se usan las animaciones normales. Prueba: el enlace arranca a < 5 cm de la
  postura de salida.
