# Diseño: 10 oleadas y mejoras

Fecha: 2026-11-28 · Parte de la rama `caballero-jugador` (el caballero ya existe).

## Intención

Convertir la demo del caballero en una partida completa del juego de oleadas: sobrevivir a 10 oleadas
de enemigos, ganar experiencia, subir de nivel y elegir mejoras que cambian la forma de luchar.

El usuario delegó todo salvo las mejoras, que decidió él (ver "Mejoras").

## Objetivos
1. Vida y daño: el caballero tiene vida, los espadazos dañan a los enemigos, la voltereta da
   invulnerabilidad (ya expuesta por `Player.is_invulnerable()`).
2. Tres enemigos y un jefe, con ataque telegrafiado (esquivable rodando).
3. 10 oleadas con dificultad creciente; victoria al derrotar al jefe de la oleada 10.
4. Experiencia y niveles; al subir de nivel se pausa y se elige 1 de 3 mejoras.
5. 8 mejoras (4 de estadísticas, 4 habilidades), cada una con 3 niveles.
6. HUD y pantallas de victoria/derrota con reinicio.

## No-objetivos
Mapas distintos, guardado, mejoras permanentes entre partidas, sonido, menús de opciones.

## Anti-objetivos
- Que un enemigo golpee sin aviso visible (la voltereta debe servir para esquivar).
- Que la partida se quede bloqueada (oleada que no termina, pausa que no se quita).
- Que una mejora no haga nada perceptible.

## Decisiones (de Claude salvo las mejoras)

### Combate
- Caballero: 100 de vida. Daño de los golpes del combo: 20 / 20 / 35, con un pequeño empuje.
- El golpe daña en el instante `attack_hit` a todos los enemigos dentro de una caja delante del
  caballero (≈1,8 m de ancho, 1,6 m de alcance) — consulta de física, sin hitbox persistente.
- Al recibir daño: 0,5 s de invulnerabilidad para no recibir varios golpes a la vez.
- Muerte → pantalla "Has caído" con reinicio (R o botón).

### Enemigos (sombras corruptas, formas simples hechas en Godot)
| Tipo | Vida | Velocidad | Daño | Exp. | Notas |
|---|---|---|---|---|---|
| Esbirro | 40 | 3,2 m/s | 10 | 10 | base |
| Corredor | 25 | 5,5 m/s | 6 | 8 | pequeño |
| Bruto | 150 | 2,0 m/s | 25 | 30 | grande, más alcance |
| Señor de las Sombras (jefe) | 1200 | 2,6 m/s | 30 | 200 | oleada 10, el doble de grande |

- Persiguen al jugador en línea recta (arena abierta) y se empujan entre sí por colisión.
- Ataque: al entrar en alcance, preparación de 0,45 s (se iluminan en rojo y se encogen), y golpe si
  el jugador sigue en alcance y no es invulnerable. Recarga entre ataques.
- La vida de los enemigos sube un 6 % por oleada.
- La experiencia se gana al matar (sin objetos que recoger).

### Oleadas
| Oleada | Esbirros | Corredores | Brutos | Jefe |
|---|---|---|---|---|
| 1 | 5 | – | – | – |
| 2 | 8 | – | – | – |
| 3 | 6 | 4 | – | – |
| 4 | 10 | 4 | – | – |
| 5 | 8 | 4 | 1 | – |
| 6 | 10 | 6 | 2 | – |
| 7 | 12 | 8 | 2 | – |
| 8 | 14 | 8 | 3 | – |
| 9 | 16 | 10 | 4 | – |
| 10 | 8 | 4 | – | 1 |

- Aparecen escalonados (uno cada 0,5 s) en puntos al borde de la arena, lejos del jugador.
- Como máximo 25 enemigos vivos a la vez; el resto espera turno.
- Oleada terminada cuando no queda ninguno → aviso → 3 s de respiro → siguiente.

### Experiencia y niveles
- Experiencia para el siguiente nivel: 40 + 20 × (nivel − 1). Con estas oleadas se llega a ~nivel 12.
- Subir de nivel pausa el juego y muestra 3 mejoras al azar entre las que no están al máximo.
  Se elige con el ratón o con 1/2/3. Si se suben varios niveles a la vez, se encadenan las elecciones.

### Mejoras (decididas por el usuario: mezcla, 3 niveles acumulables)
| Mejora | Nivel I | Nivel II | Nivel III |
|---|---|---|---|
| Vida y curación | +20 % vida máx. y cura esa cantidad | igual (acumulado +40 %) | igual (+60 %) |
| Daño de espada | +15 % daño | +30 % | +45 % |
| Velocidad | +10 % caminar y correr | +20 % | +30 % |
| Voltereta rápida | −25 % recarga | −44 % (×0,75²) | −58 % (×0,75³) |
| Onda de luz | el 3.er golpe lanza una onda dorada (30 daño, 8 m) | 45 daño, más ancha | 60 daño, también en el 2.º golpe |
| Voltereta sagrada | al terminar la voltereta, pulso de luz (r 3 m, 20 daño, empuje) | r 3,5 m, 30 daño | r 4 m, 40 daño |
| Aura de juicio | aura dorada (r 2,5 m, 8 daño/s) | r 3 m, 13/s | r 3,5 m, 18/s |
| Robo de vida | cura el 5 % del daño de espada | 8 % | 12 % |

(Los valores numéricos son de Claude y se ajustan probando.)

### Arquitectura
- `scripts/combat/health.gd` — `Health` (vida, daño, curación, muerte, invulnerabilidad).
- `scripts/player/player_combat.gd` — en el jugador: vida, daño de espada, estadísticas y efectos de
  las mejoras. `player.gd` solo gana una señal `roll_finished` y multiplicadores de velocidad/recarga.
- `scripts/enemies/` — `EnemyStats` (Resource) y `Enemy` (CharacterBody3D); `scenes/enemies/enemy.tscn`.
- `scripts/game/wave_manager.gd` — composición y aparición de oleadas.
- `scripts/game/game.gd` — experiencia, niveles, elección de mejoras, victoria/derrota, pausa.
- `scripts/upgrades/upgrade_catalog.gd` — definiciones de las 8 mejoras.
- `scenes/ui/hud.tscn`, `scenes/ui/level_up.tscn`, `scenes/ui/end_screen.tscn`.
- `scenes/main.tscn` pasa a ser la arena de combate (suelo amplio cerrado por muros).

## Ampliación: protección (decidida por el usuario: bloqueo + mejora de armadura)

- **Bloqueo** (mantener clic derecho, acción `block`, antes `aim`): estado `BLOCK` del jugador.
  - Solo en el suelo y desde el estado normal; se sale soltando el botón o rodando.
  - El caballero mira hacia la cámara; se mueve al 40 % de la velocidad de caminar; no ataca ni salta.
  - Golpes que vienen de delante (±60°) se reducen un 70 %; por la espalda no protege.
  - **Parada perfecta**: si el bloqueo empezó hace ≤ 0,2 s, el golpe no hace daño y el enemigo
    queda aturdido 1 s (y es empujado).
  - Animación nueva `block` (pose de guardia en bucle) generada por el script de Blender.
- **Armadura** (9.ª mejora, estadística): −10 % / −20 % / −30 % a todo el daño recibido; se aplica
  después del bloqueo.
