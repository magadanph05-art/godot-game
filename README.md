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
| Apuntar             | Clic derecho (reservado)      |
| Soltar ratón        | Esc (clic para recapturar)    |

## El caballero

- Modelo, esqueleto y animaciones se generan con `tools/blender/build_knight.py`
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
