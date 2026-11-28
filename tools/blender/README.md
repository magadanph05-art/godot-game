# Herramientas de Blender

`build_knight.py` genera el caballero jugador completo (malla, materiales, esqueleto y animaciones)
y lo exporta a `assets/models/knight/knight.glb`.

```bash
# requiere Blender 4.0+ (y numpy para el exportador glTF)
blender -b -P tools/blender/build_knight.py
```

Después abre (o reimporta) el proyecto en Godot para que se actualice `knight.glb.import`.

- El caballero mira hacia +Y en Blender, que es −Z en Godot.
- Los nombres de huesos, materiales y animaciones forman parte de la interfaz con el juego
  (`tests/test_knight_asset.gd` los comprueba): no los cambies sin actualizar las pruebas.
