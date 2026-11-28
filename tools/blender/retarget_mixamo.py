"""Traslada animaciones de Mixamo (captura de movimiento) al esqueleto del caballero.

Lo usa build_knight.py si existe tools/mixamo/ con los archivos descargados de Mixamo
(ver tools/mixamo/README.md). Cada animación de Mixamo se convierte en una acción de Blender
con el nombre que espera el juego, sustituyendo a la versión hecha por código.

Cómo se traslada cada hueso: se toma el giro que hace el hueso de Mixamo respecto a su postura de
reposo (en el espacio del mundo, ya orientado hacia delante) y se aplica al hueso equivalente del
caballero, corrigiendo antes la diferencia de dirección en reposo entre ambos huesos. En la mano
derecha se alinea la dirección de la hoja (la del puño de Mixamo, de meñique a índice) con la de
nuestra espada, para que apunte como en la animación original.
"""

import math
import os
import zipfile

import bpy
from mathutils import Matrix, Quaternion, Vector

PRE = "mixamorig:"
MAP = {
    "hips": "Hips", "spine": "Spine", "chest": "Spine2", "neck": "Neck", "head": "Head",
    "shoulder_L": "LeftShoulder", "upper_arm_L": "LeftArm", "forearm_L": "LeftForeArm", "hand_L": "LeftHand",
    "shoulder_R": "RightShoulder", "upper_arm_R": "RightArm", "forearm_R": "RightForeArm", "hand_R": "RightHand",
    "thigh_L": "LeftUpLeg", "shin_L": "LeftLeg", "foot_L": "LeftFoot",
    "thigh_R": "RightUpLeg", "shin_R": "RightLeg", "foot_R": "RightFoot",
}
# Hueso hijo que marca la dirección de cada hueso (en nuestra mano derecha, la espada).
CHILD_T = {"hips": "spine", "spine": "chest", "chest": "neck", "neck": "head", "head": None,
           "shoulder_L": "upper_arm_L", "upper_arm_L": "forearm_L", "forearm_L": "hand_L", "hand_L": None,
           "shoulder_R": "upper_arm_R", "upper_arm_R": "forearm_R", "forearm_R": "hand_R", "hand_R": "sword",
           "thigh_L": "shin_L", "shin_L": "foot_L", "foot_L": None,
           "thigh_R": "shin_R", "shin_R": "foot_R", "foot_R": None}
CHILD_S = {"Hips": "Spine", "Spine": "Spine1", "Spine2": "Neck", "Neck": "Head", "Head": None,
           "LeftShoulder": "LeftArm", "LeftArm": "LeftForeArm", "LeftForeArm": "LeftHand", "LeftHand": None,
           "RightShoulder": "RightArm", "RightArm": "RightForeArm", "RightForeArm": "RightHand", "RightHand": "BLADE",
           "LeftUpLeg": "LeftLeg", "LeftLeg": "LeftFoot", "LeftFoot": "LeftToeBase",
           "RightUpLeg": "RightLeg", "RightLeg": "RightFoot", "RightFoot": "RightToeBase"}
# Cuánto se inclina la hoja hacia la línea del antebrazo (0 = agarre de martillo; 1 ≈ 45°).
GRIP_TILT = float(os.environ.get("GRIP_TILT", "1.0"))
LEFT_ARM = ("shoulder_L", "upper_arm_L", "forearm_L", "hand_L")
UPPER = ("spine", "chest", "neck", "head", "shoulder_L", "upper_arm_L", "forearm_L", "hand_L",
         "shoulder_R", "upper_arm_R", "forearm_R", "hand_R")


class Source:
    """Una animación de Mixamo cargada en la escena."""

    def __init__(self, path, armature_name):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.fbx(filepath=path)
        new = [o for o in bpy.data.objects if o not in before]
        self.arm = [o for o in new if o.type == "ARMATURE"][0]
        self.arm.name = armature_name
        for o in new:
            if o.type != "ARMATURE":
                bpy.data.objects.remove(o)
        self.action = self.arm.animation_data.action
        self.f0, self.f1 = int(self.action.frame_range[0]), int(self.action.frame_range[1])

    def remove(self):
        bpy.data.objects.remove(self.arm)
        # el importador de FBX puede crear varias acciones por archivo: quitarlas todas
        for act in list(bpy.data.actions):
            if act.name.startswith("Armature|") or "mixamo" in act.name.lower():
                bpy.data.actions.remove(act)

    def rest(self, b):
        return self.arm.matrix_world @ self.arm.data.bones[PRE + b].matrix_local

    def pose(self, b):
        return self.arm.matrix_world @ self.arm.pose.bones[PRE + b].matrix

    def blade_dir(self, posed):
        """Dirección de la hoja de una espada empuñada.

        Agarre de "apretón de manos" (el recomendado para espadas a una mano): el eje del puño va
        de la base del meñique a la del índice, y la hoja se inclina desde ahí hacia la línea de la
        mano/antebrazo (GRIP_TILT), de modo que apunta hacia delante prolongando el brazo en vez de
        salir perpendicular como en un agarre de martillo."""
        get = self.pose if posed else self.rest
        grip = (get("RightHandIndex1").translation - get("RightHandPinky1").translation).normalized()
        hand = (get("RightHandMiddle1").translation - get("RightHand").translation).normalized()
        return (grip + hand * GRIP_TILT).normalized()

    def dir(self, b, posed):
        get = self.pose if posed else self.rest
        child = CHILD_S.get(b)
        if child == "BLADE":
            return self.blade_dir(posed)
        m = get(b)
        if child:
            d = get(child).translation - m.translation
            if d.length > 1e-5:
                return d.normalized()
        return (m.to_3x3() @ Vector((0, 1, 0))).normalized()


def _target_dir(tgt, b):
    m = tgt.matrix_world @ tgt.data.bones[b].matrix_local
    child = CHILD_T.get(b)
    if child:
        d = (tgt.matrix_world @ tgt.data.bones[child].matrix_local).translation - m.translation
        if d.length > 1e-5:
            return d.normalized()
    return (m.to_3x3() @ Vector((0, 1, 0))).normalized()


def _facing(src):
    d = src.rest("LeftToeBase").translation - src.rest("LeftFoot").translation
    d.z = 0.0
    d.normalize()
    # giro solo sobre Z que lleva el "delante" de Mixamo a +Y (el delante del caballero)
    return Matrix.Rotation(math.atan2(1.0, 0.0) - math.atan2(d.y, d.x), 3, "Z")


def time_warp(n_out, src_frames, hit_src=None, hit_out=None):
    """Para cada fotograma de salida, el fotograma (decimal) de origen que le corresponde.
    Si se dan los impactos, se estira/comprime por tramos para que el impacto caiga en hit_out."""
    out = []
    for i in range(n_out + 1):
        if hit_src is None:
            out.append(src_frames * i / n_out)
        elif i <= hit_out:
            out.append(hit_src * i / max(hit_out, 1))
        else:
            out.append(hit_src + (src_frames - hit_src) * (i - hit_out) / max(n_out - hit_out, 1))
    return out


def bake(tgt, path, name, frames, *, src_range=None, hit=None, loop=False, upper_from=None,
         relax_left=0.0, relax_both=0.0, keep_height=True, base_rest=None, reverse=False,
         hand_pitch=0.0):
    """Crea la acción `name` en el esqueleto `tgt` a partir del archivo de Mixamo `path`.

    frames: duración de salida en fotogramas (30 por segundo).
    src_range: (inicio, fin) del tramo de origen a usar, en fotogramas relativos al inicio.
    hit: (fotograma de origen, fotograma de salida) para alinear el impacto.
    upper_from: otro archivo cuya parte superior (torso, brazos, cabeza) sustituye a la de `path`.
    reverse: reproducir el tramo hacia atrás (p. ej. desenvainar = envainar al revés).
    hand_pitch: grados que se baja la muñeca derecha hacia delante (para llevar la espada baja y
        por delante en reposo y al correr, como en los juegos de acción).
    relax_left / relax_both: cuánto se acercan los brazos a una postura relajada (0–1).
    base_rest: postura relajada de referencia {hueso: Quaternion en espacio local} para relajar.
    """
    src = Source(path, "MixamoSource")
    up = Source(upper_from, "MixamoUpper") if upper_from else None
    W = _facing(src)
    s0 = src.f0 + (src_range[0] if src_range else 0)
    s1 = src.f0 + (src_range[1] if src_range else src.f1 - src.f0)
    hit_src, hit_out = (hit[0] - (src_range[0] if src_range else 0), hit[1]) if hit else (None, None)
    warp = time_warp(frames, s1 - s0, hit_src, hit_out)

    # escala de la cadera según la altura de la pierna
    h_src = src.rest("Hips").translation.z - src.rest("LeftFoot").translation.z
    tb = tgt.data.bones
    h_tgt = (tgt.matrix_world @ tb["hips"].matrix_local).translation.z - (tgt.matrix_world @ tb["foot_L"].matrix_local).translation.z
    scale = h_tgt / h_src
    hips_rest_src = src.rest("Hips").translation.copy()
    hips_rest_tgt = (tgt.matrix_world @ tb["hips"].matrix_local).translation.copy()

    C = {}
    for t, s in MAP.items():
        C[t] = _target_dir(tgt, t).rotation_difference(W @ src.dir(s, False)).to_matrix()

    order = [b.name for b in tgt.data.bones if b.name in MAP]
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    tgt.animation_data.action = act
    pbs = tgt.pose.bones
    for p in pbs:
        p.rotation_mode = "QUATERNION"
    prev_q = {}
    for i, sf in enumerate(warp):
        frame = (s1 - sf) if reverse else (s0 + sf)
        bpy.context.scene.frame_set(int(math.floor(frame)), subframe=frame - math.floor(frame))
        for p in pbs:
            p.rotation_quaternion = (1, 0, 0, 0)
            p.location = (0, 0, 0)
        bpy.context.view_layer.update()
        for t in order:
            s = MAP[t]
            source = up if (up and t in UPPER) else src
            Rs = (source.pose(s).to_3x3().normalized() @ source.rest(s).to_3x3().normalized().inverted())
            D = W @ Rs @ W.inverted()
            Rt_rest = (tgt.matrix_world @ tb[t].matrix_local).to_3x3().normalized()
            R = D @ C[t] @ Rt_rest
            if t == "hand_R" and hand_pitch:
                # girar sobre el eje derecha-izquierda del personaje (+X) con centro en la muñeca
                R = Matrix.Rotation(math.radians(-hand_pitch), 3, "X") @ R
            pb = pbs[t]
            pos = (tgt.matrix_world @ pb.matrix).translation
            if t == "hips":
                delta = W @ (src.pose("Hips").translation - hips_rest_src)
                delta.x = delta.y = 0.0  # sin desplazamiento horizontal: el movimiento lo hace el juego
                pos = hips_rest_tgt + delta * scale if keep_height else hips_rest_tgt
            pb.matrix = tgt.matrix_world.inverted() @ (Matrix.Translation(pos) @ R.to_4x4())
            bpy.context.view_layer.update()
        for t in order:
            pb = pbs[t]
            relax = relax_both if t in LEFT_ARM or t in ("shoulder_R", "upper_arm_R", "forearm_R", "hand_R") else 0.0
            if t in LEFT_ARM:
                relax = max(relax, relax_left)
            q = pb.rotation_quaternion.copy()
            if relax > 0.0 and base_rest is not None:
                q = q.slerp(base_rest[t], relax)
            if t in prev_q and prev_q[t].dot(q) < 0:
                q.negate()
            prev_q[t] = q
            pb.rotation_quaternion = q
            pb.keyframe_insert("rotation_quaternion", frame=i)
            if t == "hips":
                pb.keyframe_insert("location", frame=i)
    if loop:  # cerrar el bucle: el último fotograma igual al primero
        for fc in act.fcurves:
            kps = fc.keyframe_points
            if len(kps) > 1:
                kps[-1].co.y = kps[0].co.y
    track = tgt.animation_data.nla_tracks.new()
    track.name = name
    track.strips.new(name, 0, act)
    tgt.animation_data.action = None
    src.remove()
    if up:
        up.remove()
    return act


def extract_pack(mixamo_dir, out_dir):
    """Descomprime el paquete de Mixamo (si está en .zip) y devuelve la carpeta con los .fbx."""
    os.makedirs(out_dir, exist_ok=True)
    for f in os.listdir(mixamo_dir):
        if f.lower().endswith(".zip"):
            with zipfile.ZipFile(os.path.join(mixamo_dir, f)) as z:
                z.extractall(out_dir)
    return out_dir
