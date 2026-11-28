class_name LightWave
extends Node3D
## Onda dorada que avanza en línea recta y daña una vez a cada enemigo que atraviesa.

var damage: float = 30.0
var width: float = 1.6
var max_distance: float = 8.0
var speed: float = 18.0
var direction: Vector3 = Vector3.FORWARD

var _travelled := 0.0
var _hit: Array = []
var _shape := BoxShape3D.new()


func setup(origin: Vector3, dir: Vector3, dmg: float, wave_width: float) -> void:
	direction = Vector3(dir.x, 0.0, dir.z).normalized()
	damage = dmg
	width = wave_width
	global_position = origin
	look_at(origin + direction, Vector3.UP)


func _ready() -> void:
	_shape.size = Vector3(width, 1.8, 0.9)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, 1.0, 0.12)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.4, 0.7)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.8, 0.35)
	mat.emission_energy_multiplier = 4.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position.y = 0.8
	add_child(mi)


func _physics_process(delta: float) -> void:
	var step := speed * delta
	global_position += direction * step
	_travelled += step
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _shape
	params.collision_mask = 4
	params.transform = Transform3D(global_basis, global_position + Vector3.UP * 0.9)
	for hit in get_world_3d().direct_space_state.intersect_shape(params, 64):
		var e := hit.collider as Enemy
		if e and not _hit.has(e) and e.state != Enemy.State.DEAD:
			_hit.append(e)
			e.take_damage(damage, direction * 3.0)
	if _travelled >= max_distance:
		queue_free()
