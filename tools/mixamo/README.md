# Animaciones de Mixamo

Capturas de movimiento descargadas de [Mixamo](https://www.mixamo.com) (Adobe) para el caballero:

- `Sword and Shield Pack.zip`: paquete "Sword And Shield" (FBX, sin piel, 30 fps): reposo, carrera, guardia,
  pasos en guardia, golpe recibido y muerte.
- `Sheath Sword 1.fbx`: envainar (al revés se usa también para desenvainar).
- `Sprinting Forward Roll.fbx`: voltereta.
- `Standing Melee Attack Horizontal/Backhand/Downward.fbx`: el combo de 3 golpes a una mano (sin escudo).
- `Jump.fbx`: salto (troceado en impulso, en el aire y aterrizaje).
- `Draw Sword 1.fbx`: no se usa (no saca la espada de la cadera).
- `Y Bot.fbx`: esqueleto de referencia de Mixamo.

`tools/blender/build_knight.py` las traslada al esqueleto del caballero (con
`tools/blender/retarget_mixamo.py`) al generar `assets/models/knight/knight.glb`. Si esta carpeta
no existe, se usan las animaciones hechas por código.

Licencia: las animaciones de Mixamo se pueden usar en juegos y proyectos (también comerciales),
pero no redistribuir como archivos sueltos. Por eso este repositorio debe seguir siendo privado.
