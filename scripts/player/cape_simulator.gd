class_name CapeSimulator
extends SkeletonModifier3D
## Simula la capa como una cadena de partículas (integración de Verlet) en espacio global.
## Se ejecuta después de las animaciones, empuja la capa fuera del cuerpo con esferas de
## colisión y orienta los huesos cape_* hacia las partículas.

@export var bones: PackedStringArray = ["cape_1", "cape_2", "cape_3", "cape_4"]
## Cuánto vuelve la capa a su forma de reposo en cada paso (0–1).
@export var stiffness: float = 0.35
## Pérdida de velocidad por paso (0–1).
@export var damping: float = 0.12
@export var gravity: float = 9.8
@export var solver_iterations: int = 4
## Esferas de colisión: hueso, radio y desplazamiento en espacio del modelo
## (+Y arriba, +Z hacia la espalda) respecto al origen del hueso.
@export var colliders: Array[Dictionary] = [
	{"bone": "chest", "radius": 0.2, "offset": Vector3(0, 0.05, -0.03)},
	{"bone": "spine", "radius": 0.17, "offset": Vector3(0, 0.0, -0.02)},
	{"bone": "hips", "radius": 0.2, "offset": Vector3(0, -0.02, -0.02)},
	{"bone": "thigh_L", "radius": 0.12, "offset": Vector3(0, -0.2, 0)},
	{"bone": "thigh_R", "radius": 0.12, "offset": Vector3(0, -0.2, 0)},
	{"bone": "shin_L", "radius": 0.1, "offset": Vector3(0, -0.2, 0)},
	{"bone": "shin_R", "radius": 0.1, "offset": Vector3(0, -0.2, 0)},
]

var _idx: PackedInt32Array = []
var _lengths: PackedFloat32Array = []
var _points: PackedVector3Array = []
var _prev: PackedVector3Array = []
var _spheres: Array = []
var _initialized := false


func _ready() -> void:
	var sk := get_skeleton()
	if sk:
		sk.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS


## Posiciones globales de las puntas de cada hueso de la capa.
func get_points() -> PackedVector3Array:
	return _points


## Esferas de colisión actuales en espacio global: [{center: Vector3, radius: float}, ...].
func get_collider_spheres() -> Array:
	return _spheres


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _idx.is_empty():
		_setup(sk)
	var xf := sk.global_transform
	var dt := get_physics_process_delta_time()

	# Cadena "de reposo" (sin simular) colgando del pecho animado.
	var parent_pose := sk.get_bone_global_pose(sk.get_bone_parent(_idx[0]))
	var rest_chain: Array[Transform3D] = []
	var targets := PackedVector3Array()
	var t := parent_pose
	for i in _idx.size():
		t = t * sk.get_bone_rest(_idx[i])
		rest_chain.append(xf * t)
		targets.append(xf * (t * Vector3(0, _lengths[i], 0)))
	var anchor := rest_chain[0].origin

	if not _initialized:
		_points = targets.duplicate()
		_prev = targets.duplicate()
		_initialized = true

	_update_spheres(sk, xf)

	var g := Vector3.DOWN * gravity * dt * dt
	for i in _points.size():
		var p := _points[i]
		var v := (p - _prev[i]) * (1.0 - damping)
		_prev[i] = p
		p += v + g
		p = p.lerp(targets[i], stiffness)
		_points[i] = p

	for _it in solver_iterations:
		for i in _points.size():
			var head := anchor if i == 0 else _points[i - 1]
			var p := _points[i]
			for s in _spheres:
				var d: Vector3 = p - s.center
				if d.length() < s.radius:
					p = s.center + (d.normalized() if d.length() > 0.0001 else Vector3.BACK) * s.radius
			var seg := p - head
			_points[i] = head + (seg.normalized() if seg.length() > 0.0001 else Vector3.DOWN) * _lengths[i]

	# Orientar los huesos hacia las partículas.
	var inv := xf.affine_inverse()
	for i in _idx.size():
		var head := anchor if i == 0 else _points[i - 1]
		var rest_basis := rest_chain[i].basis.orthonormalized()
		var dir := (_points[i] - head).normalized()
		var basis := Basis(Quaternion(rest_basis.y.normalized(), dir)) * rest_basis
		sk.set_bone_global_pose(_idx[i], inv * Transform3D(basis, head))


func _setup(sk: Skeleton3D) -> void:
	for b in bones:
		var i := sk.find_bone(b)
		assert(i != -1, "CapeSimulator: no existe el hueso " + b)
		_idx.append(i)
	for k in _idx.size():
		if k + 1 < _idx.size():
			_lengths.append(sk.get_bone_rest(_idx[k + 1]).origin.length())
		else:
			_lengths.append(_lengths[k - 1] if k > 0 else 0.2)


func _update_spheres(sk: Skeleton3D, xf: Transform3D) -> void:
	_spheres.clear()
	for c in colliders:
		var bi := sk.find_bone(c.bone)
		if bi == -1:
			continue
		var pose := sk.get_bone_global_pose(bi)
		var rest := sk.get_bone_global_rest(bi)
		# El desplazamiento se define en espacio del modelo en reposo y gira con el hueso.
		var rot := pose.basis.orthonormalized() * rest.basis.orthonormalized().inverse()
		var center := xf * (pose.origin + rot * (c.offset as Vector3))
		_spheres.append({"center": center, "radius": float(c.radius)})
