"""Genera el caballero jugador (malla, materiales, esqueleto y animaciones) y lo exporta a glTF.

Uso (desde la raíz del proyecto):
    blender -b -P tools/blender/build_knight.py

Convenciones (coordenadas de Blender, Z arriba):
- El caballero mira hacia +Y de Blender, que tras exportar a glTF/Godot es −Z (el "delante" de Godot).
- Su derecha es +X. Los huesos del lado izquierdo terminan en _L y los del derecho en _R.
- Todas las piezas de armadura son rígidas (peso 1.0 a un único hueso); la capa usa pesos repartidos.
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

OUT_PATH = os.path.join(os.getcwd(), "assets", "models", "knight", "knight.glb")

# ---------------------------------------------------------------------------
# Materiales
# ---------------------------------------------------------------------------

MATERIALS = {
    # nombre: (color sRGB hex, metallic, roughness, emisión)
    "Armor_White": ("EDE8DC", 0.6, 0.35, None),
    "Armor_Gold": ("D4A72C", 1.0, 0.25, None),
    "Cape_Red": ("A3141C", 0.0, 0.9, None),
    "Leather": ("3A3430", 0.0, 0.8, None),
    "Visor": ("111111", 0.2, 0.6, None),
    "Blade_Glow": ("FFE7A0", 0.3, 0.2, 3.0),
}
MAT_ORDER = list(MATERIALS.keys())


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_color(h):
    return tuple(srgb_to_linear(int(h[i:i + 2], 16) / 255.0) for i in (0, 2, 4)) + (1.0,)


def make_material(name, hexcol, metallic, roughness, emission):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = name != "Cape_Red"  # la capa se ve por ambas caras
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    col = hex_color(hexcol)
    bsdf.inputs["Base Color"].default_value = col
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission:
        bsdf.inputs["Emission Color"].default_value = col
        bsdf.inputs["Emission Strength"].default_value = emission
    return mat


# ---------------------------------------------------------------------------
# Esqueleto
# ---------------------------------------------------------------------------

# nombre: (cabeza, cola, padre)
BONES = {
    "root": ((0, 0, 0), (0, 0, 0.25), None),
    "hips": ((0, 0, 0.95), (0, 0, 1.08), "root"),
    "spine": ((0, 0, 1.08), (0, 0, 1.25), "hips"),
    "chest": ((0, 0, 1.25), (0, 0, 1.50), "spine"),
    "neck": ((0, 0, 1.50), (0, 0, 1.60), "chest"),
    "head": ((0, 0, 1.60), (0, 0, 1.86), "neck"),
    "cape_1": ((0, -0.17, 1.46), (0, -0.19, 1.23), "chest"),
    "cape_2": ((0, -0.19, 1.23), (0, -0.21, 1.00), "cape_1"),
    "cape_3": ((0, -0.21, 1.00), (0, -0.22, 0.78), "cape_2"),
    "cape_4": ((0, -0.22, 0.78), (0, -0.23, 0.55), "cape_3"),
}
for side, s in (("R", 1), ("L", -1)):
    BONES.update({
        f"shoulder_{side}": ((0.04 * s, 0, 1.45), (0.20 * s, 0, 1.47), "chest"),
        f"upper_arm_{side}": ((0.20 * s, 0, 1.47), (0.29 * s, 0, 1.19), f"shoulder_{side}"),
        f"forearm_{side}": ((0.29 * s, 0, 1.19), (0.35 * s, 0.03, 0.95), f"upper_arm_{side}"),
        f"hand_{side}": ((0.35 * s, 0.03, 0.95), (0.37 * s, 0.04, 0.85), f"forearm_{side}"),
        f"thigh_{side}": ((0.10 * s, 0, 0.94), (0.11 * s, 0, 0.50), "hips"),
        f"shin_{side}": ((0.11 * s, 0, 0.50), (0.11 * s, 0, 0.09), f"thigh_{side}"),
        f"foot_{side}": ((0.11 * s, 0, 0.09), (0.11 * s, 0.15, 0.02), f"shin_{side}"),
    })
# La espada sale del puño derecho hacia delante (+Y); su eje local Y es el de la hoja.
GRIP = Vector((0.36, 0.05, 0.89))
BONES["sword"] = (tuple(GRIP), tuple(GRIP + Vector((0, 0.3, 0))), "hand_R")
BONE_ORDER = list(BONES.keys())


def build_armature():
    arm = bpy.data.armatures.new("KnightRig")
    obj = bpy.data.objects.new("Knight", arm)
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    for name in BONE_ORDER:
        head, tail, parent = BONES[name]
        eb = arm.edit_bones.new(name)
        eb.head, eb.tail = Vector(head), Vector(tail)
        eb.roll = 0.0
        if parent:
            eb.parent = arm.edit_bones[parent]
            eb.use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    return obj


# ---------------------------------------------------------------------------
# Construcción de la malla (un único bmesh con grupos de vértices)
# ---------------------------------------------------------------------------

class MeshBuilder:
    def __init__(self):
        self.bm = bmesh.new()
        self.deform = self.bm.verts.layers.deform.verify()

    def _finish(self, verts, mat, bone, smooth):
        mi = MAT_ORDER.index(mat)
        faces = {f for v in verts for f in v.link_faces}
        for f in faces:
            f.material_index = mi
            f.smooth = smooth
        if bone is not None:
            gi = BONE_ORDER.index(bone)
            for v in verts:
                v[self.deform][gi] = 1.0
        return verts

    def box(self, size, loc, mat, bone, rot=None, smooth=False):
        m = Matrix.Translation(Vector(loc))
        if rot:
            m = m @ rot
        m = m @ Matrix.Diagonal(Vector(size)).to_4x4()
        verts = bmesh.ops.create_cube(self.bm, size=1.0, matrix=m)["verts"]
        return self._finish(verts, mat, bone, smooth)

    def ellipsoid(self, radii, loc, mat, bone, segs=12, rings=8, rot=None, smooth=True):
        m = Matrix.Translation(Vector(loc))
        if rot:
            m = m @ rot
        m = m @ Matrix.Diagonal(Vector(radii)).to_4x4()
        verts = bmesh.ops.create_uvsphere(self.bm, u_segments=segs, v_segments=rings, radius=1.0, matrix=m)["verts"]
        return self._finish(verts, mat, bone, smooth)

    def frustum(self, p0, p1, r0, r1, mat, bone, segs=10, squash=1.0, smooth=True):
        """Tronco de cono de p0 (radio r0) a p1 (radio r1). squash aplana en Y local (profundidad)."""
        p0, p1 = Vector(p0), Vector(p1)
        d = p1 - p0
        rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        m = Matrix.Translation((p0 + p1) / 2) @ rot @ Matrix.Diagonal(Vector((1, squash, 1))).to_4x4()
        verts = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=segs,
                                      radius1=r0, radius2=r1, depth=d.length, matrix=m)["verts"]
        return self._finish(verts, mat, bone, smooth)

    def ring(self, center, radius, height, mat, bone, segs=16, squash=1.0, axis=(0, 0, 1)):
        c = Vector(center)
        a = Vector(axis).normalized()
        return self.frustum(c - a * height / 2, c + a * height / 2, radius, radius, mat, bone, segs, squash)

    def blade(self, base, length, width, thickness, mat, bone):
        """Hoja con sección de rombo que se estrecha hasta la punta, a lo largo de +Y (filos arriba y abajo)."""
        bx, by, bz = base
        sections = [(0.0, width), (length * 0.85, width * 0.8)]
        rings = []
        for y, w in sections:
            rings.append([self.bm.verts.new((bx + dx, by + y, bz + dz)) for dx, dz in
                          ((0, w / 2), (thickness / 2, 0), (0, -w / 2), (-thickness / 2, 0))])
        tip = self.bm.verts.new((bx, by + length, bz))
        a, b = rings
        for i in range(4):
            j = (i + 1) % 4
            self.bm.faces.new((a[i], a[j], b[j], b[i]))
            self.bm.faces.new((b[i], b[j], tip))
        self.bm.faces.new(list(reversed(a)))
        return self._finish(a + b + [tip], mat, bone, smooth=False)

    def cape(self, top_z, bottom_z, top_w, bottom_w, y_top, y_bottom, cols=8, rows=12):
        """Capa: rejilla curvada alrededor de la espalda con pesos repartidos entre cape_1..cape_4."""
        grid = []
        cape_bones = ["cape_1", "cape_2", "cape_3", "cape_4"]
        for r in range(rows + 1):
            t = r / rows
            z = top_z + (bottom_z - top_z) * t
            w = top_w + (bottom_w - top_w) * t
            yb = y_top + (y_bottom - y_top) * t
            row = []
            for c in range(cols + 1):
                u = c / cols - 0.5
                x = u * w
                y = yb + 1.4 * x * x  # los laterales se curvan hacia delante, rodeando el cuerpo
                v = self.bm.verts.new((x, y, z))
                # pesos en "tienda" a lo largo de la cadena
                pos = t * 4.0
                for i, bn in enumerate(cape_bones):
                    wgt = max(0.0, 1.0 - abs(pos - (i + 0.5)))
                    if wgt > 0:
                        v[self.deform][BONE_ORDER.index(bn)] = wgt
                if t < 0.02:
                    v[self.deform][BONE_ORDER.index("cape_1")] = 1.0
                row.append(v)
            grid.append(row)
        verts = []
        for r in range(rows):
            for c in range(cols):
                f = self.bm.faces.new((grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]))
                f.material_index = MAT_ORDER.index("Cape_Red")
                f.smooth = True
        for row in grid:
            verts.extend(row)
        # normalizar pesos
        for v in verts:
            dv = v[self.deform]
            total = sum(dv.values())
            for k in list(dv.keys()):
                dv[k] = dv[k] / total
        return verts


def rot_x(deg):
    return Matrix.Rotation(math.radians(deg), 4, "X")


def rot_y(deg):
    return Matrix.Rotation(math.radians(deg), 4, "Y")


def rot_z(deg):
    return Matrix.Rotation(math.radians(deg), 4, "Z")


def build_body(mb):
    W, G, L = "Armor_White", "Armor_Gold", "Leather"

    # --- Cabeza: yelmo cerrado ---
    mb.frustum((0, 0, 1.585), (0, 0, 1.775), 0.108, 0.118, W, "head", segs=14, squash=1.08)
    mb.ellipsoid((0.118, 0.127, 0.09), (0, 0, 1.775), W, "head", segs=14, rings=7)
    mb.ring((0, 0, 1.6), 0.121, 0.025, G, "head", squash=1.08)               # aro inferior dorado
    mb.box((0.17, 0.03, 0.022), (0, 0.118, 1.705), "Visor", "head")         # ranura de la visera
    mb.box((0.022, 0.03, 0.09), (0, 0.120, 1.645), "Visor", "head")         # respiradero vertical
    mb.box((0.018, 0.022, 0.20), (0, 0.127, 1.69), G, "head")               # nervio frontal
    mb.box((0.022, 0.24, 0.035), (0, -0.005, 1.86), G, "head", smooth=False)  # cresta

    # --- Cuello y gorjal ---
    mb.frustum((0, 0, 1.49), (0, 0, 1.6), 0.06, 0.055, L, "neck", segs=8)
    mb.frustum((0, 0, 1.47), (0, 0, 1.56), 0.15, 0.085, W, "chest", segs=12, squash=0.85)
    mb.ring((0, 0, 1.475), 0.152, 0.02, G, "chest", squash=0.85)

    # --- Torso: peto con emblema solar ---
    mb.frustum((0, 0, 1.17), (0, 0, 1.47), 0.15, 0.20, W, "chest", segs=12, squash=0.72)
    mb.ellipsoid((0.175, 0.1, 0.16), (0, 0.045, 1.33), W, "chest", segs=12, rings=8)
    mb.frustum((0, 0.143, 1.355), (0, 0.153, 1.355), 0.045, 0.04, G, "chest", segs=12)  # disco del sol
    for i in range(8):
        a = math.radians(i * 45)
        mb.box((0.012, 0.01, 0.035), (math.sin(a) * 0.065, 0.142, 1.355 + math.cos(a) * 0.065),
               G, "chest", rot=rot_y(-i * 45))
    mb.box((0.02, 0.012, 0.22), (0, 0.13, 1.25), G, "chest")  # filo central dorado

    # --- Abdomen, cinturón ---
    mb.frustum((0, 0, 1.03), (0, 0, 1.19), 0.15, 0.155, W, "spine", segs=12, squash=0.75)
    mb.ring((0, 0, 1.045), 0.16, 0.05, L, "spine", squash=0.78)
    mb.box((0.06, 0.03, 0.05), (0, 0.125, 1.045), G, "spine")  # hebilla

    # --- Faldar (caderas) ---
    mb.frustum((0, 0, 0.86), (0, 0, 1.03), 0.205, 0.155, W, "hips", segs=12, squash=0.8)
    mb.ring((0, 0, 0.865), 0.208, 0.022, G, "hips", squash=0.8)

    # --- Capa y broches ---
    for s in (1, -1):
        mb.ellipsoid((0.028, 0.02, 0.028), (0.15 * s, 0.07, 1.46), G, "chest", segs=8, rings=5)
    mb.cape(top_z=1.47, bottom_z=0.55, top_w=0.36, bottom_w=0.56, y_top=-0.165, y_bottom=-0.25)

    for side, s in (("R", 1), ("L", -1)):
        # --- Hombreras grandes con ribete dorado ---
        mb.ellipsoid((0.135, 0.125, 0.10), (0.22 * s, 0, 1.475), W, f"shoulder_{side}", segs=12, rings=8,
                     rot=rot_y(-18 * s))
        mb.ellipsoid((0.14, 0.13, 0.03), (0.225 * s, 0, 1.415), G, f"shoulder_{side}", segs=12, rings=4,
                     rot=rot_y(-18 * s))
        # --- Brazo ---
        mb.frustum((0.20 * s, 0, 1.45), (0.29 * s, 0, 1.2), 0.062, 0.055, W, f"upper_arm_{side}", segs=8)
        mb.ellipsoid((0.058, 0.058, 0.058), (0.29 * s, 0, 1.19), W, f"forearm_{side}", segs=10, rings=6)  # codera
        mb.ellipsoid((0.02, 0.03, 0.02), (0.295 * s, -0.05, 1.19), G, f"forearm_{side}", segs=6, rings=4)
        mb.frustum((0.295 * s, 0.005, 1.17), (0.345 * s, 0.03, 0.97), 0.05, 0.062, W, f"forearm_{side}", segs=8)
        mb.ring((0.345 * s, 0.03, 0.975), 0.064, 0.025, G, f"forearm_{side}",
                axis=(0.05 * s, 0.025, -0.2))
        # --- Guantelete ---
        mb.box((0.075, 0.085, 0.10), (0.36 * s, 0.045, 0.9), W, f"hand_{side}")
        mb.box((0.078, 0.02, 0.03), (0.36 * s, 0.09, 0.915), G, f"hand_{side}")  # nudillos
        # --- Pierna ---
        mb.frustum((0.10 * s, 0, 0.92), (0.11 * s, 0, 0.52), 0.098, 0.078, W, f"thigh_{side}", segs=10)
        mb.ellipsoid((0.07, 0.065, 0.07), (0.11 * s, 0.02, 0.5), W, f"shin_{side}", segs=10, rings=6)  # rodillera
        mb.ellipsoid((0.035, 0.02, 0.035), (0.11 * s, 0.085, 0.5), G, f"shin_{side}", segs=8, rings=5)
        mb.frustum((0.11 * s, 0, 0.48), (0.11 * s, 0, 0.1), 0.078, 0.06, W, f"shin_{side}", segs=10)
        mb.ring((0.11 * s, 0, 0.11), 0.064, 0.025, G, f"shin_{side}")
        # --- Escarpe ---
        mb.box((0.10, 0.25, 0.08), (0.11 * s, 0.045, 0.04), W, f"foot_{side}")
        mb.box((0.104, 0.05, 0.05), (0.11 * s, 0.155, 0.03), G, f"foot_{side}")

    # --- Espada divina (en el puño derecho, a lo largo de +Y) ---
    gx, gy, gz = GRIP
    mb.frustum((gx, gy - 0.09, gz), (gx, gy + 0.09, gz), 0.019, 0.019, L, "sword", segs=8)          # empuñadura
    mb.box((0.035, 0.035, 0.22), (gx, gy + 0.105, gz), G, "sword")                                  # guarda
    mb.ellipsoid((0.022, 0.022, 0.022), (gx, gy + 0.105, gz + 0.115), G, "sword", segs=8, rings=5)
    mb.ellipsoid((0.022, 0.022, 0.022), (gx, gy + 0.105, gz - 0.115), G, "sword", segs=8, rings=5)
    mb.ellipsoid((0.032, 0.032, 0.032), (gx, gy - 0.115, gz), G, "sword", segs=10, rings=6)         # pomo
    mb.blade((gx, gy + 0.12, gz), 0.88, 0.06, 0.016, "Blade_Glow", "sword")


def build_mesh(armature):
    mb = MeshBuilder()
    build_body(mb)
    mesh = bpy.data.meshes.new("KnightMesh")
    mb.bm.to_mesh(mesh)
    mb.bm.free()
    for name in MAT_ORDER:
        mesh.materials.append(bpy.data.materials[name])
    obj = bpy.data.objects.new("KnightMesh", mesh)
    bpy.context.collection.objects.link(obj)
    for name in BONE_ORDER:
        obj.vertex_groups.new(name=name)
    obj.parent = armature
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = armature
    return obj


# ---------------------------------------------------------------------------
# Animaciones (se añaden en build_animations; ver Task 3)
# ---------------------------------------------------------------------------

def build_animations(armature):
    pass


# ---------------------------------------------------------------------------

def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name, (hexcol, metallic, roughness, emission) in MATERIALS.items():
        make_material(name, hexcol, metallic, roughness, emission)
    armature = build_armature()
    build_mesh(armature)
    build_animations(armature)
    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=OUT_PATH,
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_skins=True,
        export_animations=True,
        export_materials="EXPORT",
    )
    print("Caballero exportado a", OUT_PATH)


if __name__ == "__main__":
    try:
        main()
    except Exception:
        import traceback
        traceback.print_exc()
        sys.exit(1)
