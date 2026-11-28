# Godot Game

Juego de supervivencia en 3D para PC, desarrollado con **Godot 4.3** y GDScript.

## Requisitos

- [Godot 4.3 (stable)](https://godotengine.org/download/archive/4.3-stable/) — versión estándar (no .NET).

## Cómo abrir el proyecto

1. Clona el repositorio.
2. Abre Godot → **Importar** → selecciona `project.godot`.
3. Pulsa **F5** para ejecutar la escena principal (`scenes/main.tscn`).

## Controles

| Acción       | Tecla              |
|--------------|--------------------|
| Moverse      | W A S D            |
| Saltar       | Espacio            |
| Correr       | Shift izquierdo    |
| Agacharse    | Ctrl izquierdo     |
| Interactuar  | E                  |
| Inventario   | Tab                |
| Atacar       | Clic izquierdo     |
| Apuntar      | Clic derecho       |
| Soltar ratón | Esc (clic para recapturar) |

## Estructura

```
assets/        Recursos importados (modelos, texturas, materiales, audio, fuentes)
scenes/        Escenas (.tscn); main.tscn es la escena de inicio
scripts/       Código GDScript organizado por sistema
ui/            Escenas e interfaz de usuario
addons/        Plugins del editor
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
