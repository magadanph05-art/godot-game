# Caballero jugador — Plan de implementación

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Sustituir el jugador en primera persona por un caballero propio (modelo, rig y animaciones generados con Blender) controlado en tercera persona con físicas, voltereta, combo de espada y capa simulada.

**Architecture:** Un script de Blender (`tools/blender/build_knight.py`) genera `assets/models/knight/knight.glb`. En Godot, `Player` (`CharacterBody3D`, `scripts/player/player.gd`) gestiona entrada, estados y físicas y habla solo con una interfaz visual (`KnightVisual`), que envuelve el modelo, su `AnimationTree` y la simulación de la capa. Las pruebas son scripts GDScript ejecutados por un runner sin interfaz.

**Tech Stack:** Godot 4.3 (GDScript, Forward+), Blender 4.0 (bpy, headless), glTF binario.

**Spec:** `docs/superpowers/specs/2026-11-28-caballero-jugador-design.md`

## Global Constraints

- Godot **4.3** estable; nada de APIs de 4.4+ (p. ej. `SpringBoneSimulator3D`).
- Blender **4.0** (`apt-get install -y blender`), ejecutado con `blender -b -P tools/blender/build_knight.py`.
- Binario de Godot para verificar: `$GODOT` = `/tmp/claude-0/-home-user/be8a1f4c-0d1f-5501-8aa7-15f8e00999a3/scratchpad/godot/Godot_v4.3-stable_linux.x86_64` (no se versiona). Capturas: `xvfb-run -a -s "-screen 0 1280x720x24" $GODOT --path . --rendering-driver opengl3 ...`.
- Altura del caballero ≈ **1,85 m**, proporciones heroicas (~7 cabezas). Cápsula: radio **0,35**, alto **1,8**.
- Paleta: placas blanco marfil `#EDE8DC` (metallic 0.6, roughness 0.35); dorado `#D4A72C` (metallic 1.0, roughness 0.25); capa rojo `#A3141C` (metallic 0, roughness 0.9); juntas/cuero `#3A3430`; visera `#111111`; hoja emisiva `#FFE7A0` (emission energy ≥ 2).
- Voltereta: **4,5 m en 0,6 s**, recarga **0,8 s**, solo en el suelo, cápsula sin cambiar.
- Ataque orientado a la **cámara** (proyección horizontal). Combo de 3 golpes.
- Teclas: WASD, Shift correr, Espacio saltar, **Ctrl izq. = `roll`** (se elimina `crouch`), clic izq. `attack`, Esc soltar ratón.
- Todo texto visible y comentarios en español. Archivos `snake_case`, clases `PascalCase`.
- Simular entrada en pruebas con `InputEventKey`/`InputEventMouseButton` vía `Input.parse_input_event` y esperar `physics_frame` (no `process_frame`); nunca `InputEventAction` doble en el mismo frame.

## Review Focus

1. Voltereta a máxima velocidad contra una caja o pared → se detiene en la superficie, nunca dentro (prueba en Task 6).
2. Voltereta que termina fuera de un borde → la gravedad actúa, cae y aterriza en estado normal (Task 6).
3. Pulsar ataque y voltereta en el mismo frame, o repetidamente → estado coherente, nunca bloqueado (Task 6).
4. Cámara contra una pared → el `SpringArm3D` la acerca; la cámara no queda dentro de la pared (Task 5).
5. Con el ratón liberado (Esc), el clic que lo recaptura no lanza un espadazo ni el ratón mueve la cámara (Task 5).

---

### Task 1: Banco de pruebas, mapa de teclas y escena de pruebas

**Files:**
- Create: `tests/test_runner.gd`, `tests/test_case.gd`, `tests/test_smoke.gd`, `scenes/test/test_arena.tscn`
- Modify: `project.godot` (sección `[input]`)

**Interfaces:**
- Produces: `TestCase` (`class_name TestCase extends RefCounted`) con `var tree: SceneTree`, `func wait_physics(n: int) -> void` (async), `func press_key(k: Key, pressed: bool) -> void`, `func click(button: MouseButton) -> void`, `func assert_true(c: bool, msg: String)`, `func assert_near(a: float, b: float, tol: float, msg: String)`, `func spawn(path: String) -> Node`. Cada archivo `tests/test_*.gd` extiende `TestCase`; los métodos `test_*` se ejecutan en orden, con `await`.
- Produces: `test_arena.tscn` con: suelo `StaticBody3D` (layer 1) en y=0; caja 1×1×1 en `(0, 0.5, -4)`; pared 6×3×0,5 en `(0, 1.5, 8)`; rampa de 20° hacia +X empezando en x=5; plataforma elevada a y=1 centrada en `(-6, 0.5, 0)`. Nodo `Spawn` (`Marker3D`) en el origen.
- Produces: acción `roll` (Ctrl izq., physical_keycode 4194326); `crouch` eliminada.

- [ ] **Step 1:** Escribir `test_runner.gd` (`extends SceneTree`): carga cada `res://tests/test_*.gd`, ejecuta sus `test_*`, imprime `PASS`/`FAIL <archivo>::<test>: <msg>` y sale con `quit(1)` si algo falla, `quit(0)` si no. Filtro opcional por argumento de usuario `-- --only=<archivo>`.
- [ ] **Step 2:** Escribir `test_smoke.gd` con `test_arena_loads`: instancia la arena, espera 5 frames de física, comprueba que existe `Spawn`.
- [ ] **Step 3:** Ejecutar `$GODOT --headless --path . --script res://tests/test_runner.gd` → falla (no hay arena).
- [ ] **Step 4:** Crear `test_arena.tscn`; cambiar `[input]` (`roll` sustituye a `crouch`).
- [ ] **Step 5:** Ejecutar de nuevo → `PASS test_smoke.gd::test_arena_loads`, código de salida 0.
- [ ] **Step 6:** Commit `"Banco de pruebas y escena de pruebas"`.

### Task 2: Modelo del caballero en Blender (malla, materiales, esqueleto)

**Files:**
- Create: `tools/blender/build_knight.py`, `tools/blender/README.md`, `assets/models/knight/knight.glb`, `tests/test_knight_asset.gd`

**Interfaces:**
- Produces: `knight.glb` con un `Skeleton3D` y estos huesos exactos: `root, hips, spine, chest, neck, head, shoulder_L, upper_arm_L, forearm_L, hand_L, shoulder_R, upper_arm_R, forearm_R, hand_R, thigh_L, shin_L, foot_L, thigh_R, shin_R, foot_R, cape_1, cape_2, cape_3, cape_4` (`cape_1` hijo de `chest`, cadena hacia abajo); un hueso `sword` hijo de `hand_R`.
- Produces: materiales con nombres `Armor_White`, `Armor_Gold`, `Cape_Red`, `Leather`, `Visor`, `Blade_Glow`.
- Produces: el modelo mira a **−Z** en Godot (la exportación glTF con `+Y up`), pies en y=0.

- [ ] **Step 1:** `apt-get install -y blender`; comprobar `blender --version` → 4.0.x.
- [ ] **Step 2:** Escribir `test_knight_asset.gd`: `test_bones_present` (todos los huesos de la lista), `test_materials_present`, `test_height` (AABB combinado de las mallas: alto entre 1,78 y 1,92 m, `min.y` entre −0,02 y 0,02), `test_faces_minus_z` (la punta del pie `foot_L` en pose de reposo tiene z < z de `shin_L`).
- [ ] **Step 3:** Ejecutar con `--only=test_knight_asset.gd` → FAIL (no existe el `.glb`).
- [ ] **Step 4:** Escribir `build_knight.py`: limpia la escena, construye la armadura de placas por piezas (peto con emblema de sol dorado, faldones, hombreras grandes con ribete dorado, guanteletes, grebas, yelmo cerrado con ranura `Visor` y cresta dorada), capa como malla subdividida en vertical pesada a `cape_1..4`, espada larga (guarda y pomo dorados, hoja `Blade_Glow`) pesada al hueso `sword`. Piezas rígidas → peso 1,0 a un único hueso; la capa con pesos degradados. Exporta `assets/models/knight/knight.glb` (`export_format='GLB'`, `export_animations=True`). Sin dependencias fuera de bpy.
- [ ] **Step 5:** `blender -b -P tools/blender/build_knight.py`, luego `$GODOT --headless --path . --import`, luego la prueba → PASS.
- [ ] **Step 6:** Capturas de frente, espalda y perfil (script temporal en el scratchpad, no versionado) y revisarlas: se lee como caballero blanco/dorado con capa roja, proporciones heroicas. Ajustar y repetir hasta que sí.
- [ ] **Step 7:** Commit `"Modelo del caballero generado con Blender"` (incluye el `.glb` y su `.import`).

### Task 3: Animaciones en Blender

**Files:**
- Modify: `tools/blender/build_knight.py`, `assets/models/knight/knight.glb`, `tests/test_knight_asset.gd`

**Interfaces:**
- Produces: animaciones con estos nombres y duraciones: `idle` (2,0 s, bucle), `walk` (1,0 s, bucle), `run` (0,7 s, bucle), `roll` (0,6 s), `jump_start` (0,2 s), `air` (0,6 s, bucle), `land` (0,25 s), `attack_1`, `attack_2`, `attack_3` (0,5 s cada una; el golpe en t = 0,2 s; `attack_3` es un tajo descendente más amplio). Ninguna anima `cape_*` (la capa la mueve la simulación) ni traslada `root` (sin root motion).

- [ ] **Step 1:** Añadir a `test_knight_asset.gd` `test_animations` (cada nombre existe, duración ±0,02 s, bucle donde corresponde) y `test_no_cape_or_root_tracks`.
- [ ] **Step 2:** Ejecutar → FAIL.
- [ ] **Step 3:** Añadir a `build_knight.py` funciones `make_<nombre>()` que crean `Action`s con fotogramas clave por hueso (rotaciones; `hips` puede trasladarse en vertical para el rebote al andar y el giro de la voltereta). Interpolación Bézier con solapamiento: brazos y cabeza retrasados 1–2 fotogramas respecto a cadera/torso. Cada acción en su propia pista NLA para que el exportador las saque por separado.
- [ ] **Step 4:** Regenerar, importar, prueba → PASS.
- [ ] **Step 5:** Capturas de varios fotogramas de `run`, `roll` y `attack_3`; revisar que no hay piezas que se separen ni se atraviesen de forma evidente.
- [ ] **Step 6:** Commit `"Animaciones del caballero"`.

### Task 4: Escena visual del caballero (`KnightVisual`)

**Files:**
- Create: `scenes/player/knight_visual.tscn`, `scripts/player/knight_visual.gd`, `tests/test_knight_visual.gd`

**Interfaces:**
- Consumes: `knight.glb` y sus animaciones (Task 3).
- Produces: `class_name KnightVisual extends Node3D` con:
  - `func set_locomotion(horizontal_speed: float, on_floor: bool) -> void` — mezcla `idle`/`walk`/`run` (umbrales 0,1 y 5,0 m/s) y `air` si no está en el suelo.
  - `func play_roll() -> void`, `func play_attack(index: int) -> void` (1–3), `func play_jump() -> void`, `func play_land() -> void`.
  - `func get_current_state() -> StringName` (nombre del estado activo del `AnimationTree`, para pruebas).
- `AnimationTree` con `AnimationNodeStateMachine`: `locomotion` (BlendSpace1D idle/walk/run), `air`, `jump_start`→`air`, `land`→`locomotion`, `roll`→`locomotion`, `attack_1..3`→`locomotion` (transiciones de fin automáticas, fundido 0,1 s).

- [ ] **Step 1:** Pruebas: `test_locomotion_states` (velocidad 0 → `locomotion`, `on_floor=false` → `air`), `test_roll_returns` (tras `play_roll()` y 0,7 s vuelve a `locomotion`), `test_attack_index` (`play_attack(2)` → estado `attack_2`).
- [ ] **Step 2:** Ejecutar → FAIL.
- [ ] **Step 3:** Crear la escena (instancia el `.glb` + `AnimationTree`) y el script.
- [ ] **Step 4:** Prueba → PASS.
- [ ] **Step 5:** Commit `"Escena visual del caballero con AnimationTree"`.

### Task 5: Controlador en tercera persona (movimiento y cámara)

**Files:**
- Modify: `scripts/player/player.gd` (reescritura), `scenes/player/player.tscn`
- Create: `tests/test_player_movement.gd`

**Interfaces:**
- Consumes: `KnightVisual` (Task 4).
- Produces: `class_name Player extends CharacterBody3D`; nodos `CollisionShape3D` (cápsula de Global Constraints, centrada en y=0,9), `Model` (instancia `knight_visual.tscn`), `CameraPivot` (y=1,6) → `SpringArm3D` (longitud 3,5, desplazamiento x=+0,5, máscara layer 1, margen 0,2) → `Camera3D`.
- Produces: `enum State { MOVE, ROLL, ATTACK }`, `var state: State`, `func get_camera_forward() -> Vector3` (horizontal, normalizado). Exports: `walk_speed=4.5`, `sprint_speed=7.5`, `jump_velocity=4.5`, `turn_speed=12.0`, `mouse_sensitivity=0.002`, pitch limitado a −60°…+30°.
- Movimiento relativo a la cámara; `Model` rota hacia la velocidad horizontal; llama a `Model.set_locomotion()` cada frame de física.

- [ ] **Step 1:** Pruebas en `test_arena`: `test_walk_speed` (W 1 s ≈ 4,5 m ±0,5), `test_sprint_speed` (W+Shift 1 s ≈ 7,5 m ±0,7), `test_moves_relative_to_camera` (girar `CameraPivot` 90° y pulsar W → desplazamiento en el eje esperado), `test_never_below_floor` (moverse 3 s en varias direcciones; `global_position.y ≥ −0,01` en cada frame), `test_blocked_by_crate` (W hacia la caja: posición z nunca < z_cara_caja + 0,35 − 0,02), `test_camera_not_in_wall` (pegado a la pared mirando hacia ella: distancia cámara–pared ≥ 0,1 por el lado del jugador), `test_recapture_click_no_attack` (soltar ratón, clic → `state == MOVE`).
- [ ] **Step 2:** Ejecutar → FAIL.
- [ ] **Step 3:** Implementar escena y script.
- [ ] **Step 4:** Pruebas → PASS (también `test_smoke`).
- [ ] **Step 5:** Commit `"Controlador en tercera persona"`.

### Task 6: Voltereta, salto y combo de espada

**Files:**
- Modify: `scripts/player/player.gd`
- Create: `tests/test_player_actions.gd`

**Interfaces:**
- Consumes: `State`, `get_camera_forward()` (Task 5), `play_roll/play_attack/play_jump/play_land` (Task 4).
- Produces: exports `roll_distance=4.5`, `roll_duration=0.6`, `roll_cooldown=0.8`, `attack_duration=0.5`, `attack_hit_time=0.2`, `combo_window=0.35` (tiempo tras terminar un golpe para encadenar el siguiente), `attack_step=0.6` (avance por golpe); `func is_invulnerable() -> bool` (true durante la voltereta); `var combo_index: int` (0–3); `signal attack_hit(index: int)` emitida en `attack_hit_time` (sin efecto aún).
- Reglas del spec: la voltereta cancela un ataque solo si `t > attack_hit_time`; sin ataques ni saltos durante voltereta/ataque; sin ataque en el aire; tras la voltereta se puede atacar ya (combo desde 1); caerse de un borde en ataque → estado `MOVE` en el aire.

- [ ] **Step 1:** Pruebas: `test_roll_distance` (≈4,5 m ±0,4 en 0,6 s), `test_roll_cooldown` (segunda pulsación a los 0,7 s no rueda; a 1,5 s sí), `test_roll_no_input_uses_facing`, `test_roll_into_crate_stops` (nunca dentro de la caja), `test_roll_off_ledge_falls` (desde la plataforma elevada: termina en el suelo, `is_on_floor()`, `state == MOVE`), `test_no_roll_in_air`, `test_attack_faces_camera` (cámara girada 90°, sin entrada, clic → el modelo mira hacia la cámara ±10°), `test_combo_chain` (3 clics dentro de la ventana → `combo_index` 1,2,3), `test_combo_resets` (esperar > ventana → vuelve a 1), `test_roll_cancels_after_hit_only`, `test_simultaneous_attack_and_roll` (ambas teclas el mismo frame, 20 repeticiones → nunca bloqueado: tras 2 s, `state == MOVE`), `test_no_jump_during_attack`, `test_jump_and_land` (sube > 0,7 m, vuelve al suelo).
- [ ] **Step 2:** Ejecutar → FAIL.
- [ ] **Step 3:** Implementar la máquina de estados en `player.gd` (temporizadores en `_physics_process`, velocidad de voltereta = `roll_distance/roll_duration`, gravedad siempre activa).
- [ ] **Step 4:** Todas las pruebas → PASS.
- [ ] **Step 5:** Commit `"Voltereta, salto y combo de espada"`.

### Task 7: Capa con físicas

**Files:**
- Create: `scripts/player/cape_simulator.gd`, `tests/test_cape.gd`
- Modify: `scenes/player/knight_visual.tscn`

**Interfaces:**
- Consumes: huesos `cape_1..cape_4`, `chest`, `thigh_*`, `shin_*` (Task 2).
- Produces: `class_name CapeSimulator extends Node` con exports `skeleton: Skeleton3D`, `bones: PackedStringArray`, `stiffness=0.35`, `damping=0.12`, `gravity=9.8`, `colliders: Array[Dictionary]` (`{bone: String, radius: float, offset: Vector3}`; por defecto torso r=0,22, muslos r=0,13, espinillas r=0,11). Simulación verlet de las puntas de cada hueso en espacio global, empujada fuera de las esferas, y aplicada con `set_bone_global_pose_override` (API de 4.3).

- [ ] **Step 1:** Pruebas: `test_cape_hangs_at_rest` (tras 1 s quieto, punta de `cape_4` por debajo de `chest` y detrás del torso), `test_cape_trails_when_running` (corriendo, la punta queda más atrás que en reposo), `test_cape_outside_body` (durante 2 s corriendo y rodando, ninguna punta de la capa dentro de un colisionador por más de 0,03 m).
- [ ] **Step 2:** Ejecutar → FAIL.
- [ ] **Step 3:** Implementar y añadir el nodo a `knight_visual.tscn`.
- [ ] **Step 4:** Pruebas → PASS.
- [ ] **Step 5:** Commit `"Capa con físicas"`.

### Task 8: Integración en el juego, brillo de la espada y documentación

**Files:**
- Modify: `scenes/main.tscn`, `scenes/player/knight_visual.tscn`, `README.md`
- Create: `tests/test_main_scene.gd`

**Interfaces:**
- Consumes: `player.tscn` (Tasks 5–7).

- [ ] **Step 1:** Prueba `test_main_runs`: carga `main.tscn`, 120 frames de física, el jugador está en el suelo y no hay errores de script.
- [ ] **Step 2:** `OmniLight3D` dorada débil (energía ≈0,4, rango 1,5) pegada a la hoja vía `BoneAttachment3D` del hueso `sword`; añadir a `main.tscn` una rampa y alguna pared para probar.
- [ ] **Step 3:** Ejecutar toda la batería → todo PASS, salida 0, y la importación sin avisos de script.
- [ ] **Step 4:** Capturas en el juego: frente, espalda, corriendo, voltereta, espadazo. Revisarlas y enviarlas al usuario.
- [ ] **Step 5:** README: controles nuevos (Ctrl = voltereta), cómo regenerar el modelo (`blender -b -P tools/blender/build_knight.py`) y cómo ejecutar las pruebas.
- [ ] **Step 6:** Commit `"Caballero integrado en la escena principal"` y push.
