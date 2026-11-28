# Godot Game

Juego de supervivencia en 3D para PC, desarrollado con **Godot 4.3** y GDScript.

## Requisitos

- [Godot 4.3 (stable)](https://godotengine.org/download/archive/4.3-stable/) — versión estándar (no .NET).

## Cómo abrir el proyecto

1. Clona el repositorio.
2. Abre Godot → **Importar** → selecciona `project.godot`.
3. Pulsa **F5** para ejecutar la escena principal (`scenes/main.tscn`).

## Controles

| Acción              | Tecla                         |
|---------------------|-------------------------------|
| Mover la cámara     | Ratón                         |
| Moverse             | W A S D (relativo a la cámara)|
| Correr              | Shift izquierdo               |
| Saltar              | Espacio                       |
| Voltereta           | Ctrl izquierdo                |
| Espadazo (combo x3) | Clic izquierdo                |
| Interactuar         | E (reservado)                 |
| Inventario          | Tab (reservado)               |
| Bloquear (guardia)  | Mantener clic derecho         |
| Elegir mejora       | Clic o teclas 1 / 2 / 3       |
| Reiniciar (al final)| R                             |
| Soltar ratón        | Esc (clic para recapturar)    |

## La partida

Sobrevive a **10 oleadas** de sombras (esbirros, corredores, brutos y, en la última, el
Señor de las Sombras). El caballero lleva la espada envainada: el primer ataque la desenvaina de un tajo y, tras unos
segundos sin combatir, la vuelve a envainar. Los enemigos se encienden en rojo antes de golpear: rueda para esquivar o bloquea con clic derecho
(bloquea el 70 % de lo que viene de frente; si bloqueas justo a tiempo, parada perfecta y el enemigo queda aturdido).
Cada enemigo da experiencia; al subir de nivel eliges 1 de 3 mejoras (cada una con 3 niveles):

- Estadísticas: Vida y curación, Daño de espada, Velocidad, Voltereta rápida, Armadura.
- Habilidades: Onda de luz, Voltereta sagrada, Aura de juicio, Robo de vida.

Diseño completo: `docs/superpowers/specs/2026-11-28-oleadas-mejoras-design.md`.

## El caballero

- Modelo y esqueleto se generan con `tools/blender/build_knight.py`; las animaciones son capturas de
  movimiento de Mixamo (`tools/mixamo/`) trasladadas al caballero
  (ver `tools/blender/README.md`):
  ```bash
  blender -b -P tools/blender/build_knight.py
  ```
- `scripts/player/player.gd`: controlador en tercera persona (movimiento, voltereta, combo).
- `scripts/player/knight_visual.gd`: animaciones, brillo de la espada y capa; es la única
  parte que conoce el modelo, así que se puede sustituir por otro.
- `scripts/player/cape_simulator.gd`: física de la capa.

## Pruebas

Las pruebas automáticas están en `tests/` y se ejecutan con Godot 4.3 sin interfaz:

```bash
godot --headless --path . --import
godot --headless --path . --script res://tests/test_runner.gd
```

Para ejecutar solo un archivo: `... --script res://tests/test_runner.gd -- --only=test_cape.gd`.
Un `SCRIPT ERROR` en la salida también cuenta como fallo.

## Estructura

```
assets/        Recursos importados (modelos, texturas, materiales, audio, fuentes)
scenes/        Escenas (.tscn); main.tscn es la escena de inicio
scripts/       Código GDScript organizado por sistema
ui/            Escenas e interfaz de usuario
addons/        Plugins del editor
tests/         Pruebas automáticas
tools/         Scripts de generación (Blender)
docs/          Diseños y planes
```

## Capas de física

| Capa | Nombre         |
|------|----------------|
| 1    | world          |
| 2    | player         |
| 3    | enemies        |
| 4    | items          |
| 5    | interactables  |

## Convenciones

- Archivos y carpetas en `snake_case`; clases (`class_name`) en `PascalCase`.
- La carpeta `.godot/` es caché local y no se sube al repositorio.
