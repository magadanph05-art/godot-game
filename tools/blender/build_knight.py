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
        delay = 1 if (bone in SECONDARY and not anim.loop) else 0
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


def anim_idle():
    a = Anim("idle", 60, True)
    for f, k in ((0, 0.0), (30, 1.0)):
        a.r(f, chest=(-2 * k, 0, 0), head=(2 * k, 0, 0), spine=(0, 0, 0),
            hips=(0, 1.5 * k - 0.75, 0))  # leve cambio del peso de una pierna a otra
        a.rs(f, sides("upper_arm_R", (2 * k, 0, 0)))
        a.rs(f, {b: add(v, (2 * k, 0, 0)) if b == "forearm_R" else v for b, v in SWORD_REST.items()})
        a.l(f, "hips", (0.006 * (k - 0.5), 0, -0.008 * k))
    return a


def gait(name, frames, stride, knee, lean, bob, arm, twist):
    """Ciclo de paso con apoyo de talón, despegue de punta, balanceo de cadera,
    contrarrotación de hombros y la espada llevada baja hacia atrás."""
    a = Anim(name, frames, True)
    h = frames // 2
    for f, phase in ((0, 1), (h // 2, 0), (h, -1), (h + h // 2, 0)):
        # phase 1: pierna derecha delante; phase -1: izquierda delante; 0: paso intermedio
        lead_R = phase == 1
        lead_L = phase == -1
        a.r(f,
            thigh_R=(stride * phase, 0, 0), thigh_L=(-stride * phase, 0, 0),
            shin_R=(-knee * (1 if lead_L else 0.12), 0, 0), shin_L=(-knee * (1 if lead_R else 0.12), 0, 0),
            # talón al apoyar (punta arriba) y punta al despegar
            foot_R=(16 if lead_R else (-22 if lead_L else 0), 0, 0),
            foot_L=(16 if lead_L else (-22 if lead_R else 0), 0, 0),
            upper_arm_L=(arm * phase, 0, 0),
            forearm_L=(12 * max(phase, 0) + 4, 0, 0),
            upper_arm_R=add(SWORD_CARRY["upper_arm_R"], (-arm * 0.45 * phase, 0, 0)),
            forearm_R=add(SWORD_CARRY["forearm_R"], (6 * max(-phase, 0), 0, 0)),
            hand_R=add(SWORD_CARRY["hand_R"], (-6 * phase, 0, 0)),
            spine=(lean * 0.5, 0, twist * phase), chest=(lean * 0.5, 0, twist * phase),
            hips=(0, 0, -twist * phase * 0.8), head=(-lean, 0, -twist * phase))
        a.l(f, "hips", (0, 0, -bob if phase != 0 else 0.0))
    # paso intermedio: la pierna que avanza dobla la rodilla; la cadera cae del lado que vuela
    a.r(h // 2, shin_L=(-knee * 1.1, 0, 0), shin_R=(-knee * 0.08, 0, 0), hips=(0, 3, 0))
    a.r(h + h // 2, shin_R=(-knee * 1.1, 0, 0), shin_L=(-knee * 0.08, 0, 0), hips=(0, -3, 0))
    a.l(h // 2, "hips", (0.015, 0, 0.0))
    a.l(h + h // 2, "hips", (-0.015, 0, 0.0))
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


def attack(name, windup, strike, follow, legs=None, hips_step=0.12):
    """Espadazo de 15 fotogramas (0,5 s) con impacto en el fotograma 6 (0,2 s)."""
    a = Anim(name, 15, False)
    stance = legs or {"thigh_R": (25, 0, 0), "shin_R": (-20, 0, 0), "thigh_L": (-20, 0, 0), "shin_L": (-15, 0, 0)}
    a.rs(3, {**windup, **stance})
    a.rs(6, {**strike, **stance}).l(6, "hips", (0, hips_step, -0.05))
    a.rs(10, {**follow, **stance}).l(10, "hips", (0, hips_step, -0.04))
    return a


def anim_attacks():
    a1 = attack(  # tajo diagonal de derecha-arriba a izquierda-abajo
        "attack_1",
        windup={"chest": (5, 0, -35), "spine": (0, 0, -10), "upper_arm_R": (120, -20, -40),
                "forearm_R": (10, 0, 0), "hand_R": (40, 0, 0)},
        strike={"chest": (-15, 0, 30), "spine": (-5, 0, 10), "upper_arm_R": (60, 30, 50),
                "forearm_R": (-20, 0, 0), "hand_R": (30, 0, 0)},
        follow={"chest": (-10, 0, 40), "spine": (-5, 0, 12), "upper_arm_R": (25, 45, 55),
                "forearm_R": (0, 0, 0), "hand_R": (10, 0, 0)})
    a2 = attack(  # revés horizontal: se prepara junto al hombro izquierdo y barre hacia la derecha
        "attack_2",
        windup={"chest": (0, 0, 45), "spine": (0, 0, 12), "upper_arm_R": (75, 0, 95),
                "forearm_R": (60, 0, 0), "hand_R": (0, 0, 0)},
        strike={"chest": (-10, 0, -35), "spine": (0, 0, -10), "upper_arm_R": (85, 0, -50),
                "forearm_R": (5, 0, 0), "hand_R": (20, 90, 0)},
        follow={"chest": (-5, 0, -50), "spine": (0, 0, -12), "upper_arm_R": (70, 0, -75),
                "forearm_R": (10, 0, 0), "hand_R": (20, 90, 0)},
        legs={"thigh_L": (25, 0, 0), "shin_L": (-20, 0, 0), "thigh_R": (-20, 0, 0), "shin_R": (-15, 0, 0)})
    a3 = attack(  # tajo descendente amplio a dos manos
        "attack_3",
        windup={"chest": (15, 0, 0), "spine": (10, 0, 0), "head": (10, 0, 0),
                "upper_arm_R": (165, -10, 0), "forearm_R": (20, 0, 0), "hand_R": (60, 0, 0),
                "upper_arm_L": (160, 10, 0), "forearm_L": (30, 0, 0)},
        strike={"chest": (-35, 0, 0), "spine": (-15, 0, 0), "head": (-10, 0, 0),
                "upper_arm_R": (55, -10, 0), "forearm_R": (0, 0, 0), "hand_R": (20, 0, 0),
                "upper_arm_L": (50, 10, 0), "forearm_L": (10, 0, 0)},
        follow={"chest": (-30, 0, 0), "spine": (-12, 0, 0), "upper_arm_R": (35, -10, 0),
                "forearm_R": (0, 0, 0), "hand_R": (0, 0, 0), "upper_arm_L": (30, 10, 0)},
        legs={"thigh_R": (40, 0, 0), "shin_R": (-45, 0, 0), "thigh_L": (-30, 0, 0), "shin_L": (-20, 0, 0)},
        hips_step=0.2)
    a3.l(6, "hips", (0, 0.2, -0.15)).l(10, "hips", (0, 0.2, -0.14))
    return [a1, a2, a3]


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


def build_animations(armature):
    bpy.context.scene.render.fps = FPS
    armature.animation_data_create()
    anims = [anim_idle(),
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
