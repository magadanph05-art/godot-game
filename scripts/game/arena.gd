extends Node3D
## Arena circular de combate: suelo, muro perimetral y columnas para cubrirse.

@export var radius: float = 20.0
@export var wall_segments: int = 28
@export var wall_height: float = 3.0
@export var pillar_positions: PackedVector3Array = [
	Vector3(8, 0, 6), Vector3(-9, 0, 5), Vector3(4, 0, -9), Vector3(-6, 0, -8)]


func _ready() -> void:
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.42, 0.4, 0.36)
	stone.roughness = 0.95
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.27, 0.36, 0.22)
	floor_mat.roughness = 1.0

	_add_static("Floor", BoxMesh.new(), BoxShape3D.new(), Vector3(radius * 2.6, 1, radius * 2.6),
		Transform3D(Basis(), Vector3(0, -0.5, 0)), floor_mat)

	var seg_len := 2.0 * radius * tan(PI / wall_segments) * 1.08
	for i in wall_segments:
		var a := TAU * i / wall_segments
		var pos := Vector3(cos(a) * (radius + 0.5), wall_height * 0.5, sin(a) * (radius + 0.5))
		var basis := Basis(Vector3.UP, -a + PI / 2)
		_add_static("Wall%d" % i, BoxMesh.new(), BoxShape3D.new(), Vector3(seg_len, wall_height, 1.0),
			Transform3D(basis, pos), stone)

	for i in pillar_positions.size():
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.7
		mesh.bottom_radius = 0.8
		mesh.height = 4.0
		var shape := CylinderShape3D.new()
		shape.radius = 0.8
		shape.height = 4.0
		_add_static("Pillar%d" % i, mesh, shape, Vector3.ONE,
			Transform3D(Basis(), pillar_positions[i] + Vector3(0, 2.0, 0)), stone, false)


func _add_static(node_name: String, mesh: Mesh, shape: Shape3D, size: Vector3, xf: Transform3D,
		material: Material, sized: bool = true) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.transform = xf
	add_child(body)
	if sized:
		mesh.size = size
		shape.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	body.add_child(mi)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
