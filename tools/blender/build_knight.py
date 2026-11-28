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
# Espada envainada: empuñadura junto a la cadera izquierda, hoja hacia abajo y atrás.
# (Godot usa los mismos valores en knight_visual.gd, convertidos a sus ejes: (x, z, −y).)
SHEATH_GRIP = (-0.24, 0.05, 0.98)
SHEATH_DIR = (0.0, -0.6, -0.8)
SHEATH_ANGLE = math.degrees(math.atan2(SHEATH_DIR[2], SHEATH_DIR[1]))  # giro en X que lleva +Y a SHEATH_DIR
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

    # --- Vaina en la cadera izquierda (la espada es un objeto aparte: build_sword) ---
    sheath_rot = rot_x(SHEATH_ANGLE)
    d = Vector(SHEATH_DIR)
    throat = Vector(SHEATH_GRIP) + d * 0.12
    mb.box((0.03, 0.9, 0.075), tuple(throat + d * 0.45), L, "hips", rot=sheath_rot)
    mb.box((0.036, 0.06, 0.085), tuple(throat + d * 0.03), G, "hips", rot=sheath_rot)   # boca dorada
    mb.box((0.036, 0.08, 0.08), tuple(throat + d * 0.87), G, "hips", rot=sheath_rot)    # contera
    mb.box((0.05, 0.03, 0.1), (SHEATH_GRIP[0] + 0.05, SHEATH_GRIP[1], SHEATH_GRIP[2] + 0.06), L, "hips")  # tahalí


def build_sword():
    """Espada divina como objeto propio con origen en la empuñadura (la hoja a lo largo de +Y).
    En Godot va en la mano (hueso `sword`) o envainada (cadera)."""
    mb = MeshBuilder()
    G, L = "Armor_Gold", "Leather"
    mb.frustum((0, -0.09, 0), (0, 0.09, 0), 0.019, 0.019, L, None, segs=8)          # empuñadura
    mb.box((0.035, 0.035, 0.22), (0, 0.105, 0), G, None)                            # guarda
    mb.ellipsoid((0.022, 0.022, 0.022), (0, 0.105, 0.115), G, None, segs=8, rings=5)
    mb.ellipsoid((0.022, 0.022, 0.022), (0, 0.105, -0.115), G, None, segs=8, rings=5)
    mb.ellipsoid((0.032, 0.032, 0.032), (0, -0.115, 0), G, None, segs=10, rings=6)  # pomo
    mb.blade((0, 0.12, 0), 0.88, 0.06, 0.016, "Blade_Glow", None)
    mesh = bpy.data.meshes.new("SwordMesh")
    mb.bm.to_mesh(mesh)
    mb.bm.free()
    for name in MAT_ORDER:
        mesh.materials.append(bpy.data.materials[name])
    obj = bpy.data.objects.new("Sword", mesh)
    obj.location = GRIP
    bpy.context.collection.objects.link(obj)
    return obj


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
# Animaciones
#
# Las rotaciones se escriben en grados como (x, y, z) en ejes "del personaje" alineados con el
# padre: +X levanta hacia delante un miembro que cuelga (y echa hacia atrás el torso), +Z gira
# hacia la izquierda del personaje, +Y inclina hacia su derecha. Para el lado izquierdo se usan
# los mismos valores: mirror() invierte Y y Z.
# Las piernas, brazos y la cabeza se animan; root y cape_* nunca (la capa la simula Godot).
# ---------------------------------------------------------------------------

FPS = 30
ANIM_BONES = [b for b in BONE_ORDER if b != "root" and not b.startswith("cape_")]
SECONDARY = {"head", "forearm_L", "forearm_R", "hand_L", "hand_R"}  # se retrasan 1 fotograma (solapamiento)

# Pose de guardia: se suma a todas las animaciones.
BASE = {
    "chest": (0, 0, 0),
    "upper_arm_R": (10, 14, 0), "forearm_R": (40, 0, 0), "hand_R": (-75, 0, 0),
    "upper_arm_L": (6, 14, 0), "forearm_L": (25, 0, 0), "hand_L": (0, 0, 0),
    "thigh_R": (0, 0, 0), "thigh_L": (0, 0, 0), "shin_R": (0, 0, 0), "shin_L": (0, 0, 0),
}


def mirror(v):
    return (v[0], -v[1], -v[2])


def sides(name_r, v):
    """Devuelve {bone_R: v, bone_L: mirror(v)}."""
    return {name_r: v, name_r.replace("_R", "_L"): mirror(v)}


def euler_q(rest3, rot_deg, prev=None):
    from mathutils import Euler
    rw = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix()
    q = (rest3.inverted() @ rw @ rest3).to_quaternion()
    if prev is not None and prev.dot(q) < 0:
        q.negate()
    return q


class Anim:
    def __init__(self, name, frames, loop):
        self.name, self.frames, self.loop = name, frames, loop
        self.rot = {}   # bone -> {frame: (x,y,z)}
        self.loc = {}   # bone -> {frame: (x,y,z)} desplazamiento en ejes del personaje

    def r(self, frame, **bones):
        for b, v in bones.items():
            self.rot.setdefault(b, {})[frame] = v
        return self

    def rs(self, frame, poses):
        for b, v in poses.items():
            self.rot.setdefault(b, {})[frame] = v
        return self

    def l(self, frame, bone, v):
        self.loc.setdefault(bone, {})[frame] = v
        return self


def add(a, b):
    return tuple(x + y for x, y in zip(a, b))


def bake(armature, anim):
    action = bpy.data.actions.new(anim.name)
    action.use_fake_user = True
    armature.animation_data.action = action
    pb = armature.pose.bones
    for bone in ANIM_BONES:
        p = pb[bone]
        p.rotation_mode = "QUATERNION"
        rest3 = p.bone.matrix_local.to_3x3()
        keys = dict(anim.rot.get(bone, {}))
        if not keys:
            keys = {0: (0, 0, 0)}
        if 0 not in keys:
            keys[0] = (0, 0, 0)
        if anim.frames not in keys:
            keys[anim.frames] = keys[0] if anim.loop else (0, 0, 0)
        prev = None
        # En los espadazos solo se retrasa la cabeza: si la muñeca va con retraso, en el
        # impacto la hoja apunta hacia arriba en lugar de hacia el corte.
        secondary = {"head"} if anim.name.startswith("attack") else SECONDARY
        delay = 1 if (bone in secondary and not anim.loop) else 0
        for f in sorted(keys):
            ff = f if f in (0, anim.frames) else min(f + delay, anim.frames - 1)
            p.rotation_quaternion = euler_q(rest3, add(BASE.get(bone, (0, 0, 0)), keys[f]), prev)
            prev = p.rotation_quaternion.copy()
            p.keyframe_insert("rotation_quaternion", frame=ff)
        locs = anim.loc.get(bone)
        if locs:
            if 0 not in locs:
                locs[0] = (0, 0, 0)
            if anim.frames not in locs:
                locs[anim.frames] = locs[0] if anim.loop else (0, 0, 0)
            for f in sorted(locs):
                p.location = rest3.inverted() @ Vector(locs[f])
                p.keyframe_insert("location", frame=f)
    track = armature.animation_data.nla_tracks.new()
    track.name = anim.name
    track.strips.new(anim.name, 0, action)
    armature.animation_data.action = None


# Cómo se lleva la espada al moverse: baja y hacia atrás, con el codo casi estirado
# (se suma a BASE). En reposo descansa baja, apuntando al suelo por delante.
SWORD_CARRY = {"upper_arm_R": (0, -8, 0), "forearm_R": (-22, 0, 0), "hand_R": (-70, 0, 0)}
SWORD_REST = {"forearm_R": (-12, 0, 0), "hand_R": (-35, 0, 0)}
# Mano derecha vacía (espada envainada): igual que la izquierda.
UNARMED_R = {"forearm_R": (-15, 0, 0), "hand_R": (75, 0, 0)}
# Mano derecha sobre la empuñadura envainada (cadera izquierda); la izquierda sujeta la vaina.
# (Ángulos buscados numéricamente: la mano queda a ~6 cm de la empuñadura envainada y la hoja
#  alineada con la vaina con <2° de error, para que el cambio vaina→mano no se note.)
GRAB_SHEATH = {"chest": (5, 0, 22), "spine": (2, 0, 8), "hips": (0, 0, 8),
               "upper_arm_R": (10, 20, 40), "forearm_R": (0, 0, 0), "hand_R": (-75, -45, -30),
               "upper_arm_L": (10, 0, -15), "forearm_L": (55, 0, 0)}


def anim_idle(name="idle", armed=True):
    a = Anim(name, 60, True)
    for f, k in ((0, 0.0), (30, 1.0)):
        a.r(f, chest=(-2 * k, 0, 0), head=(2 * k, 0, 0), spine=(0, 0, 0),
            hips=(0, 1.5 * k - 0.75, 0))  # leve cambio del peso de una pierna a otra
        a.rs(f, sides("upper_arm_R", (2 * k, 0, 0)))
        hand = SWORD_REST if armed else UNARMED_R
        a.rs(f, {b: add(v, (2 * k, 0, 0)) if b == "forearm_R" else v for b, v in hand.items()})
        a.l(f, "hips", (0.006 * (k - 0.5), 0, -0.008 * k))
    return a


def gait(name, frames, stride, knee, lean, bob, arm, twist, armed=True):
    """Ciclo de paso con apoyo de talón, despegue de punta, balanceo de cadera,
    contrarrotación de hombros; con la espada baja hacia atrás o con los brazos libres."""
    a = Anim(name, frames, True)
    h = frames // 2
    for f, phase in ((0, 1), (h // 2, 0), (h, -1), (h + h // 2, 0)):
        # phase 1: pierna derecha delante; phase -1: izquierda delante; 0: paso intermedio
        lead_R = phase == 1
        lead_L = phase == -1
        if armed:
            right_arm = {"upper_arm_R": add(SWORD_CARRY["upper_arm_R"], (-arm * 0.45 * phase, 0, 0)),
                         "forearm_R": add(SWORD_CARRY["forearm_R"], (6 * max(-phase, 0), 0, 0)),
                         "hand_R": add(SWORD_CARRY["hand_R"], (-6 * phase, 0, 0))}
        else:
            right_arm = {"upper_arm_R": (-arm * phase, 0, 0),
                         "forearm_R": add(UNARMED_R["forearm_R"], (12 * max(-phase, 0) + 4, 0, 0)),
                         "hand_R": UNARMED_R["hand_R"]}
        a.rs(f, right_arm)
        a.r(f,
            thigh_R=(stride * phase, 0, 0), thigh_L=(-stride * phase, 0, 0),
            shin_R=(-knee * (1 if lead_L else 0.12), 0, 0), shin_L=(-knee * (1 if lead_R else 0.12), 0, 0),
            # talón al apoyar (punta arriba) y punta al despegar
            foot_R=(16 if lead_R else (-22 if lead_L else 0), 0, 0),
            foot_L=(16 if lead_L else (-22 if lead_R else 0), 0, 0),
            upper_arm_L=(arm * phase, 0, 0),
            forearm_L=(12 * max(phase, 0) + 4, 0, 0),
            spine=(lean * 0.5, 0, twist * phase), chest=(lean * 0.5, 0, twist * phase),
            hips=(0, 0, -twist * phase * 0.8), head=(-lean, 0, -twist * phase))
        a.l(f, "hips", (0, 0, -bob if phase != 0 else 0.0))
    # paso intermedio: la pierna que avanza dobla la rodilla; la cadera cae del lado que vuela
    a.r(h // 2, shin_L=(-knee * 1.1, 0, 0), shin_R=(-knee * 0.08, 0, 0), hips=(0, 3, 0))
    a.r(h + h // 2, shin_R=(-knee * 1.1, 0, 0), shin_L=(-knee * 0.08, 0, 0), hips=(0, -3, 0))
    a.l(h // 2, "hips", (0.015, 0, 0.0))
    a.l(h + h // 2, "hips", (-0.015, 0, 0.0))
    return a


def anim_draw():
    """Desenvainar (solo parte superior; 0,4 s): la mano cruza a la cadera izquierda, agarra
    (Godot pasa la espada a la mano a los 0,13 s) y la saca hacia arriba y adelante."""
    a = Anim("draw", 12, False)
    a.rs(0, UNARMED_R)
    a.rs(3, GRAB_SHEATH)
    a.rs(4, GRAB_SHEATH)
    a.r(8, chest=(0, 0, 4), upper_arm_R=(105, 0, 10), forearm_R=(25, 0, 0), hand_R=(25, 0, 0))
    a.rs(12, SWORD_REST)
    return a


def anim_sheathe():
    """Envainar (solo parte superior; 0,6 s): levanta la espada, la lleva a la vaina
    (Godot la pasa a la cadera a los 0,4 s) y suelta la mano."""
    a = Anim("sheathe", 18, False)
    a.rs(0, SWORD_REST)
    a.r(5, chest=(0, 0, 10), upper_arm_R=(70, 0, 30), forearm_R=(60, 0, 0), hand_R=(0, 0, 0))
    a.rs(10, GRAB_SHEATH)
    a.rs(14, GRAB_SHEATH)
    a.rs(18, UNARMED_R)
    return a


def anim_roll():
    a = Anim("roll", 18, False)
    tuck = {**sides("thigh_R", (95, 0, 0)), **sides("shin_R", (-120, 0, 0)), **sides("upper_arm_R", (55, 0, 0))}
    a.rs(3, {**sides("thigh_R", (50, 0, 0)), **sides("shin_R", (-70, 0, 0))})
    a.r(3, hips=(-45, 0, 0), chest=(-25, 0, 0), head=(-15, 0, 0)).l(3, "hips", (0, 0.15, -0.35))
    a.rs(6, tuck).r(6, hips=(-150, 0, 0), chest=(-30, 0, 0), head=(-25, 0, 0)).l(6, "hips", (0, 0.05, -0.5))
    a.rs(9, tuck).r(9, hips=(-240, 0, 0), chest=(-30, 0, 0), head=(-25, 0, 0)).l(9, "hips", (0, -0.05, -0.45))
    a.rs(12, {**sides("thigh_R", (80, 0, 0)), **sides("shin_R", (-100, 0, 0)), **sides("upper_arm_R", (30, 0, 0))})
    a.r(12, hips=(-320, 0, 0), chest=(-20, 0, 0), head=(-10, 0, 0)).l(12, "hips", (0, -0.05, -0.32))
    a.rs(15, {**sides("thigh_R", (35, 0, 0)), **sides("shin_R", (-45, 0, 0))})
    a.r(15, hips=(-355, 0, 0), chest=(-10, 0, 0)).l(15, "hips", (0, 0, -0.12))
    a.r(18, hips=(-360, 0, 0))
    return a


def anim_jump_start():
    a = Anim("jump_start", 6, False)
    a.rs(3, {**sides("thigh_R", (35, 0, 0)), **sides("shin_R", (-60, 0, 0)), **sides("foot_R", (25, 0, 0))})
    a.r(3, chest=(-15, 0, 0)).l(3, "hips", (0, 0, -0.14))
    a.rs(6, {**sides("thigh_R", (-5, 0, 0)), **sides("upper_arm_R", (25, 0, 0))}).l(6, "hips", (0, 0, 0.02))
    return a


def anim_air():
    a = Anim("air", 18, True)
    for f, k in ((0, 0.0), (9, 1.0)):
        a.r(f, thigh_R=(30 + 5 * k, 0, 0), shin_R=(-45, 0, 0), thigh_L=(5, 0, 0), shin_L=(-25 - 5 * k, 0, 0),
            upper_arm_R=(20, 10 + 4 * k, 0), upper_arm_L=(15, 25 + 4 * k, 0), chest=(-5, 0, 0))
    return a


def anim_land():
    a = Anim("land", 8, False)
    a.rs(2, {**sides("thigh_R", (45, 0, 0)), **sides("shin_R", (-75, 0, 0)), **sides("foot_R", (30, 0, 0))})
    a.r(2, chest=(-15, 0, 0), head=(5, 0, 0)).l(2, "hips", (0, 0, -0.18))
    a.rs(5, {**sides("thigh_R", (15, 0, 0)), **sides("shin_R", (-25, 0, 0))}).l(5, "hips", (0, 0, -0.05))
    return a


def attack(name, poses, legs, step=(0.0, 0.15), start=None):
    """Espadazo de 15 fotogramas (0,5 s) con impacto en el fotograma 6 (0,2 s).

    poses: {fotograma: {hueso: rotación}} para la preparación (2), el punto álgido (4), el
    impacto (6), el seguimiento que se pasa de largo (8) y el asentamiento (11); al final (15)
    vuelve a la guardia. La cadera va un fotograma por delante del torso y el brazo/muñeca uno
    por detrás (ver SECONDARY), así el golpe nace de las piernas y termina en la hoja.
    legs: pose de piernas del paso adelante (fotogramas 4–11). step: avance (y) de la cadera.
    """
    a = Anim(name, 15, False)
    if start:
        a.rs(0, start)
    for f, pose in poses.items():
        a.rs(f, pose)
    for f in (4, 6, 8, 11):
        a.rs(f, legs)
    a.rs(2, {k: tuple(x * 0.3 for x in v) for k, v in legs.items()})
    a.l(4, "hips", (0, step[0], -0.03)).l(6, "hips", (0, step[1], -0.07))
    a.l(8, "hips", (0, step[1] * 1.15, -0.08)).l(11, "hips", (0, step[1], -0.05))
    return a


def anim_attacks():
    # Brazo derecho de los fotogramas 4/6/8/11 resuelto numéricamente para que la mano y la hoja
    # pasen por posiciones de un espadazo real (en el impacto, delante del cuerpo).
    step_left = {"thigh_L": (30, 0, 0), "shin_L": (-28, 0, 0), "foot_L": (10, 0, 0),
                 "thigh_R": (-20, 0, 0), "shin_R": (-14, 0, 0), "foot_R": (-15, 0, 0)}
    step_right = {"thigh_R": (28, 0, 0), "shin_R": (-25, 0, 0), "foot_R": (10, 0, 0),
                  "thigh_L": (-20, 0, 0), "shin_L": (-14, 0, 0), "foot_L": (-15, 0, 0)}
    lunge = {"thigh_R": (48, 0, 0), "shin_R": (-55, 0, 0), "foot_R": (15, 0, 0),
             "thigh_L": (-32, 0, 0), "shin_L": (-22, 0, 0), "foot_L": (-20, 0, 0)}

    a1 = attack(  # tajo diagonal: de arriba a la derecha hacia abajo a la izquierda
        "attack_1", {
            2: {"chest": (5, 0, -15), "hips": (0, 0, -8), "upper_arm_R": (60, -10, -20),
                "forearm_R": (30, 0, 0), "hand_R": (20, 0, 0)},
            4: {"chest": (10, 0, -40), "spine": (5, 0, -12), "hips": (0, 0, 5),
                "upper_arm_R": (90, 15, 53), "forearm_R": (75, 0, 0), "hand_R": (0, 8, -27),
                "upper_arm_L": (40, 0, -30), "head": (0, 0, 10)},
            6: {"chest": (-15, 0, 30), "spine": (-5, 0, 10), "hips": (0, 0, 28),
                "upper_arm_R": (231, 97, 113), "forearm_R": (30, 0, 0), "hand_R": (-90, 25, 3),
                "upper_arm_L": (20, 0, 20), "head": (0, 0, -8)},
            8: {"chest": (-20, 0, 45), "spine": (-6, 0, 12), "hips": (0, 0, 30),
                "upper_arm_R": (193, 99, 113), "forearm_R": (0, 0, 0), "hand_R": (-60, 16, 3),
                "upper_arm_L": (15, 0, 25), "head": (0, 0, -12)},
            11: {"chest": (-8, 0, 25), "hips": (0, 0, 15), "upper_arm_R": (193, 127, 173),
                 "forearm_R": (22, 0, 0), "hand_R": (-52, -4, 43)},
        }, step_left)
    a2 = attack(  # revés horizontal: desde el hombro izquierdo barre hacia la derecha
        "attack_2", {
            2: {"chest": (0, 0, 18), "hips": (0, 0, 8), "upper_arm_R": (45, -20, 60),
                "forearm_R": (40, 0, 0), "hand_R": (-30, 10, 0)},
            4: {"chest": (0, 0, 45), "spine": (0, 0, 12), "hips": (0, 0, 5),
                "upper_arm_R": (45, -33, 64), "forearm_R": (30, 0, 0), "hand_R": (-45, 14, -8),
                "upper_arm_L": (20, 0, 35), "head": (0, 0, -10)},
            6: {"chest": (-10, 0, -10), "spine": (0, 0, -4), "hips": (0, 0, -10),
                "upper_arm_R": (47, 38, 40), "forearm_R": (30, 0, 0), "hand_R": (-7, -18, -3),
                "upper_arm_L": (25, 0, -25), "head": (0, 0, 4)},
            8: {"chest": (-6, 0, -25), "spine": (0, 0, -8), "hips": (0, 0, -20),
                "upper_arm_R": (77, 68, 40), "forearm_R": (43, 0, 0), "hand_R": (10, 14, -26),
                "head": (0, 0, 10)},
            11: {"chest": (0, 0, -12), "hips": (0, 0, -8), "upper_arm_R": (132, 100, 70),
                 "forearm_R": (-4, 0, 0), "hand_R": (-15, 6, -103)},
        }, step_right)
    a3 = attack(  # tajo vertical a dos manos, con zancada
        "attack_3", {
            2: {"chest": (14, 0, 0), "spine": (6, 0, 0), "upper_arm_R": (140, -10, 0), "upper_arm_L": (135, 10, 0),
                "forearm_R": (35, 0, 0), "forearm_L": (40, 0, 0), "hand_R": (25, 0, 0)},
            4: {"chest": (18, 0, 0), "spine": (10, 0, 0), "head": (10, 0, 0), "hips": (-5, 0, 0),
                "upper_arm_R": (175, -10, 0), "forearm_R": (30, 0, 0), "hand_R": (40, 0, 0),
                "upper_arm_L": (165, 10, 0), "forearm_L": (35, 0, 0)},
            6: {"chest": (-26, 0, 0), "spine": (-10, 0, 0), "head": (-4, 0, 0), "hips": (-8, 0, 0),
                "upper_arm_R": (60, -10, 0), "forearm_R": (0, 0, 0), "hand_R": (5, 0, 0),
                "upper_arm_L": (55, 10, 0), "forearm_L": (10, 0, 0)},
            8: {"chest": (-30, 0, 0), "spine": (-12, 0, 0), "hips": (-9, 0, 0),
                "upper_arm_R": (25, -10, 0), "hand_R": (20, 0, 0), "upper_arm_L": (20, 10, 0)},
            11: {"chest": (-15, 0, 0), "spine": (-6, 0, 0), "upper_arm_R": (35, -5, 0),
                 "hand_R": (10, 0, 0), "upper_arm_L": (20, 5, 0)},
        }, lunge, step=(-0.03, 0.25))
    a3.l(6, "hips", (0, 0.25, -0.16)).l(8, "hips", (0, 0.28, -0.17)).l(11, "hips", (0, 0.24, -0.1))
    ad = attack(  # tajo al desenvainar: agarra en la cadera izquierda y corta en horizontal
        "attack_draw", {
            2: GRAB_SHEATH,
            3: GRAB_SHEATH,
            4: {"chest": (0, 0, 12), "spine": (0, 0, 4), "hips": (0, 0, -5),
                "upper_arm_R": (28, 26, 30), "forearm_R": (0, 0, 0), "hand_R": (-45, 105, 30),
                "upper_arm_L": (15, 0, -20), "forearm_L": (45, 0, 0)},
            6: {"chest": (-10, 0, -10), "spine": (0, 0, -4), "hips": (0, 0, -8),
                "upper_arm_R": (49, -34, 45), "forearm_R": (-4, 0, 0), "hand_R": (-71, -30, 60),
                "upper_arm_L": (20, 0, 20), "head": (0, 0, 4)},
            8: {"chest": (-6, 0, -25), "spine": (0, 0, -8), "hips": (0, 0, -18),
                "upper_arm_R": (21, -60, 45), "forearm_R": (-4, 0, 0), "hand_R": (-97, -160, 45)},
            11: {"chest": (0, 0, -10), "hips": (0, 0, -6), "upper_arm_R": (-22, -38, 67),
                 "forearm_R": (34, 0, 0), "hand_R": (-89, 9, 45)},
        }, step_right, start=UNARMED_R)
    return [a1, a2, a3, ad]


# Guardia: espada cruzada delante del cuerpo (se suma a BASE).
GUARD = {"chest": (-8, 0, -12), "spine": (-4, 0, -4), "head": (5, 0, 8),
         "upper_arm_R": (70, 0, 45), "forearm_R": (35, 0, 0), "hand_R": (10, 90, 0),
         "upper_arm_L": (65, 0, -40), "forearm_L": (55, 0, 0)}


def anim_block():
    """Guardia quieta: piernas firmes (bucle)."""
    a = Anim("block", 30, True)
    for f, k in ((0, 0.0), (15, 1.0)):
        a.rs(f, GUARD)
        a.r(f, chest=add(GUARD["chest"], (-2 * k, 0, 0)),
            thigh_R=(-12, 0, 0), shin_R=(-15, 0, 0), thigh_L=(22, 0, 0), shin_L=(-25, 0, 0))
        a.l(f, "hips", (0, 0, -0.06 - 0.01 * k))
    return a


def block_step(name, direction):
    """Pasos cortos en guardia (0,8 s, ≈1,8 m/s): 'f' delante, 'b' atrás, 'l'/'r' de lado."""
    a = Anim(name, 24, True)
    if direction in ("f", "b"):
        stride, knee = 25, 35
        sign = 1 if direction == "f" else -1
        for f, phase in ((0, 1), (6, 0), (12, -1), (18, 0)):
            ph = phase * sign
            a.rs(f, GUARD)
            a.r(f, thigh_R=(stride * ph, 0, 0), thigh_L=(-stride * ph, 0, 0),
                shin_R=(-knee * (1 if ph == -1 else 0.2), 0, 0), shin_L=(-knee * (1 if ph == 1 else 0.2), 0, 0),
                foot_R=(10 * ph, 0, 0), foot_L=(-10 * ph, 0, 0))
            a.l(f, "hips", (0, 0, -0.07 if phase != 0 else -0.05))
        a.r(6, shin_L=(-knee * 1.2, 0, 0))
        a.r(18, shin_R=(-knee * 1.2, 0, 0))
        return a
    # De lado: abre la pierna del lado al que va (levantándola) y luego junta la otra.
    s = 1 if direction == "r" else -1
    lead, trail = ("R", "L") if s == 1 else ("L", "R")
    # +Y en un muslo que cuelga lleva el pie hacia la izquierda del personaje (−X).
    out = -22 * s
    keys = {
        0: {lead: (0, 0, 0, 0), trail: (0, 0, 0, 0)},
        6: {lead: (12, out * 0.8, -30, 0), trail: (0, -out * 0.3, -8, 0)},
        12: {lead: (0, out * 0.5, -10, 0), trail: (0, -out * 0.5, -10, 0)},
        18: {lead: (0, out * 0.1, -8, 0), trail: (12, out * 0.2, -30, 0)},
    }
    for f, legs in keys.items():
        a.rs(f, GUARD)
        for side, (tx, ty, shin, _) in legs.items():
            a.r(f, **{f"thigh_{side}": (tx, ty, 0), f"shin_{side}": (shin, 0, 0)})
        a.r(f, hips=(0, -3 * s if f in (6, 12) else 0, 0))
        a.l(f, "hips", (0, 0, -0.06 if f in (0, 12) else -0.05))
    return a


MIXAMO_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "mixamo")


def apply_mixamo(armature):
    """Sustituye las animaciones hechas por código por capturas de movimiento de Mixamo
    (si están en tools/mixamo/). Devuelve los tiempos medidos para sincronizar el juego."""
    import tempfile
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import retarget_mixamo as rm
    pack = rm.extract_pack(MIXAMO_DIR, tempfile.mkdtemp())
    P = lambda n: os.path.join(pack, n + ".fbx")
    M = lambda n: os.path.join(MIXAMO_DIR, n + ".fbx")
    pb = armature.pose.bones
    # Postura relajada de referencia para los brazos (el paquete lleva el brazo izquierdo como
    # si sujetara un escudo, y con la espada envainada el derecho va libre).
    relaxed = dict(BASE)
    relaxed.update(UNARMED_R)
    base = {b: euler_q(pb[b].bone.matrix_local.to_3x3(), relaxed.get(b, (0, 0, 0))) for b in rm.MAP}
    # Espada baja y por delante en reposo y al correr (muñeca bajada 90°, como en los juegos de acción).
    run = dict(frames=21, loop=True, relax_left=0.5, hand_pitch=90)
    run_u = dict(frames=21, loop=True, relax_both=0.6)
    jobs = [
        ("idle", P("sword and shield idle"), dict(frames=60, src_range=(0, 60), loop=True, relax_left=0.5, hand_pitch=90)),
        ("idle_u", P("sword and shield idle"), dict(frames=60, src_range=(0, 60), loop=True, relax_both=0.7)),
        ("walk", P("sword and shield run"), run), ("run", P("sword and shield run"), run),
        ("walk_u", P("sword and shield run"), run_u), ("run_u", P("sword and shield run"), run_u),
        ("roll", M("Sprinting Forward Roll"), dict(frames=18, src_range=(2, 32))),
        # Combo a una mano, sin escudo (Mixamo "Standing Melee Attack ..."): se usa solo el tramo
        # del golpe (sin el gesto previo ni la vuelta a reposo); impacto a 0,30 / 0,37 / 0,40 s.
        ("attack_1", M("Standing Melee Attack Horizontal"), dict(frames=21, src_range=(14, 50), hit=(28, 9))),
        ("attack_2", M("Standing Melee Attack Backhand"), dict(frames=24, src_range=(16, 60), hit=(31, 11))),
        ("attack_3", M("Standing Melee Attack Downward"), dict(frames=28, src_range=(10, 50), hit=(25, 12))),
        # Salto de Mixamo troceado en impulso, en el aire (bucle corto) y aterrizaje.
        ("jump_start", M("Jump"), dict(frames=6, src_range=(0, 8))),
        ("air", M("Jump"), dict(frames=18, src_range=(12, 16), loop=True, keep_height=False)),
        ("land", M("Jump"), dict(frames=8, src_range=(20, 30))),
        ("block", P("sword and shield block idle"), dict(frames=30, src_range=(0, 40), loop=True)),
        ("block_walk_f", P("sword and shield walk"), dict(frames=24, loop=True, upper_from=P("sword and shield block idle"))),
        ("block_walk_b", P("sword and shield walk (2)"), dict(frames=24, loop=True, upper_from=P("sword and shield block idle"))),
        ("block_strafe_l", P("sword and shield strafe (2)"), dict(frames=24, loop=True, upper_from=P("sword and shield block idle"))),
        ("block_strafe_r", P("sword and shield strafe"), dict(frames=24, loop=True, upper_from=P("sword and shield block idle"))),
        ("block_hit", P("sword and shield block"), dict(frames=14)),
        ("hit", P("sword and shield impact"), dict(frames=15, relax_left=0.3)),
        ("death", P("sword and shield death"), dict(frames=45)),
        # Desenvainar = envainar al revés (Draw Sword 1 de Mixamo no saca la espada de la cadera).
        ("draw", M("Sheath Sword 1"), dict(frames=12, src_range=(5, 36), reverse=True)),
        ("sheathe", M("Sheath Sword 1"), dict(frames=24)),
    ]
    for name, path, kw in jobs:
        old = bpy.data.actions.get(name)
        if old:
            for tr in list(armature.animation_data.nla_tracks):
                if tr.name == name:
                    armature.animation_data.nla_tracks.remove(tr)
            bpy.data.actions.remove(old)
        rm.bake(armature, path, name, base_rest=base, **kw)
        print("Mixamo:", name)
    # Momento en que la mano pasa más cerca de la empuñadura envainada (para cambiar la espada).
    timings = {}
    grip = Vector(SHEATH_GRIP)
    for name in ("draw", "sheathe"):
        armature.animation_data.action = bpy.data.actions[name]
        best = None
        n = int(bpy.data.actions[name].frame_range[1])
        for f in range(n + 1):
            bpy.context.scene.frame_set(f)
            bpy.context.view_layer.update()
            d = ((armature.matrix_world @ pb["sword"].matrix).translation - grip).length
            if best is None or d < best[0]:
                best = (d, f)
        timings[name] = best[1] / FPS
        print("Mixamo: %s agarra la vaina en %.3f s (a %.2f m)" % (name, best[1] / FPS, best[0]))
    armature.animation_data.action = None
    return timings


def _sample(action, frame):
    """Valores (rotación y posición) de cada hueso de una acción en un fotograma (con decimales)."""
    out = {}
    for fc in action.fcurves:
        if not fc.data_path.startswith("pose.bones["):
            continue
        bone = fc.data_path.split('"')[1]
        prop = fc.data_path.rsplit(".", 1)[1]
        out.setdefault((bone, prop), {})[fc.array_index] = fc.evaluate(frame)
    return out


def _ease(t):
    return t * t * (3.0 - 2.0 * t)  # suave al salir y al llegar


def make_chain(armature, prev_name, exit_frame, next_name, next_hit, name, blend=6, lead=4):
    """Golpe encadenado: empieza en la postura de `prev_name` en `exit_frame`, pasa en `blend`
    fotogramas (con aceleración suave) a la postura de `next_name` `lead` fotogramas antes de su
    impacto, y desde ahí sigue esa animación. El impacto queda en blend + lead fotogramas."""
    from mathutils import Quaternion
    prev = bpy.data.actions[prev_name]
    nxt = bpy.data.actions[next_name]
    entry = next_hit - lead
    end = int(nxt.frame_range[1])
    start_pose = _sample(prev, exit_frame)
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    armature.animation_data.action = act
    pbs = armature.pose.bones
    n_frames = blend + (end - entry)
    prev_q = {}
    for f in range(n_frames + 1):
        if f <= blend:
            target = _sample(nxt, entry)
            w = _ease(f / blend)
        else:
            target = _sample(nxt, entry + (f - blend))
            w = 1.0
        for (bone, prop), vals in target.items():
            pb = pbs[bone]
            a0 = start_pose.get((bone, prop), vals)
            if prop == "rotation_quaternion":
                q0 = Quaternion([a0[i] for i in range(4)])
                q1 = Quaternion([vals[i] for i in range(4)])
                if q0.dot(q1) < 0:
                    q1.negate()
                q = q0.slerp(q1, w)
                if bone in prev_q and prev_q[bone].dot(q) < 0:
                    q.negate()
                prev_q[bone] = q
                pb.rotation_mode = "QUATERNION"
                pb.rotation_quaternion = q
                pb.keyframe_insert("rotation_quaternion", frame=f)
            elif prop == "location":
                pb.location = [a0[i] + (vals[i] - a0[i]) * w for i in range(3)]
                pb.keyframe_insert("location", frame=f)
    track = armature.animation_data.nla_tracks.new()
    track.name = name
    track.strips.new(name, 0, act)
    armature.animation_data.action = None
    print("Enlace %s: impacto en %.3f s, duración %.3f s" % (name, (blend + lead) / FPS, n_frames / FPS))


def build_animations(armature):
    bpy.context.scene.render.fps = FPS
    armature.animation_data_create()
    anims = [anim_idle(), anim_idle("idle_u", armed=False),
             gait("walk_u", 20, stride=35, knee=50, lean=-6, bob=0.03, arm=22, twist=7, armed=False),
             gait("run_u", 16, stride=50, knee=95, lean=-15, bob=0.05, arm=38, twist=10, armed=False),
             anim_draw(), anim_sheathe(),
             # Pasos más cortos y frecuentes (más humanos); velocidad natural ≈ 4 · 0,85 m ·
             # sen(zancada) / duración: ≈2,9 m/s (walk) y ≈4,9 m/s (run). El resto lo cubre la
             # escala de tiempo en Godot.
             gait("walk", 20, stride=35, knee=50, lean=-6, bob=0.03, arm=22, twist=7),
             gait("run", 16, stride=50, knee=95, lean=-15, bob=0.05, arm=38, twist=10),
             anim_roll(), anim_jump_start(), anim_air(), anim_land(), *anim_attacks(), anim_block(),
             block_step("block_walk_f", "f"), block_step("block_walk_b", "b"),
             block_step("block_strafe_l", "l"), block_step("block_strafe_r", "r")]
    for a in anims:
        bake(armature, a)
    if os.path.isdir(MIXAMO_DIR):
        apply_mixamo(armature)
        # Versiones de enlace del combo: el golpe encadenado arranca donde lo deja el anterior.
        # (Salida 5 fotogramas = 0,167 s después del impacto, en fotogramas exactos para que Blender y
        #  Godot coincidan; los impactos están en los fotogramas 9 / 11 / 12.)
        make_chain(armature, "attack_1", 9 + 5, "attack_2", 11, "attack_2_chain")
        make_chain(armature, "attack_2", 11 + 5, "attack_3", 12, "attack_3_chain")
    # dejar el esqueleto en reposo
    for p in armature.pose.bones:
        p.rotation_quaternion = (1, 0, 0, 0)
        p.location = (0, 0, 0)


# ---------------------------------------------------------------------------

def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name, (hexcol, metallic, roughness, emission) in MATERIALS.items():
        make_material(name, hexcol, metallic, roughness, emission)
    armature = build_armature()
    build_mesh(armature)
    build_sword()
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
