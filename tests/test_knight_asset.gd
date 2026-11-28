extends "res://tests/test_case.gd"

const KNIGHT := "res://assets/models/knight/knight.glb"
const BONES := ["root", "hips", "spine", "chest", "neck", "head",
	"shoulder_L", "upper_arm_L", "forearm_L", "hand_L",
	"shoulder_R", "upper_arm_R", "forearm_R", "hand_R",
	"thigh_L", "shin_L", "foot_L", "thigh_R", "shin_R", "foot_R",
	"cape_1", "cape_2", "cape_3", "cape_4", "sword"]
const MATERIALS := ["Armor_White", "Armor_Gold", "Cape_Red", "Leather", "Visor", "Blade_Glow"]


func _knight() -> Node3D:
	assert_true(ResourceLoader.exists(KNIGHT), "debe existir " + KNIGHT)
	if not ResourceLoader.exists(KNIGHT):
		return null
	return spawn(KNIGHT)


func _meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for c in n.find_children("*", "MeshInstance3D", true, false):
		out.append(c)
	return out


func test_bones_present() -> void:
	var k := _knight()
	if k == null:
		return
	var skels := k.find_children("*", "Skeleton3D", true, false)
	assert_true(skels.size() == 1, "debe haber exactamente un Skeleton3D")
	if skels.is_empty():
		return
	var sk: Skeleton3D = skels[0]
	for b in BONES:
		assert_true(sk.find_bone(b) != -1, "falta el hueso " + b)
	assert_true(sk.get_bone_name(sk.get_bone_parent(sk.find_bone("cape_1"))) == "chest", "cape_1 debe colgar de chest")
	assert_true(sk.get_bone_name(sk.get_bone_parent(sk.find_bone("sword"))) == "hand_R", "sword debe colgar de hand_R")


func test_materials_present() -> void:
	var k := _knight()
	if k == null:
		return
	var found := {}
	for mi in _meshes(k):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m:
				found[m.resource_name] = true
	for name in MATERIALS:
		assert_true(found.has(name), "falta el material " + name)


func test_height() -> void:
	var k := _knight()
	if k == null:
		return
	await wait_physics(1)
	var box := AABB()
	var first := true
	for mi in _meshes(k):
		var a := mi.global_transform * mi.get_aabb()
		box = a if first else box.merge(a)
		first = false
	assert_near(box.size.y, 1.85, 0.07, "altura del caballero")
	assert_near(box.position.y, 0.0, 0.02, "los pies deben estar en y=0")


func test_faces_minus_z() -> void:
	var k := _knight()
	if k == null:
		return
	await wait_physics(1)
	var visor_z := INF
	for mi in _meshes(k):
		var arrays_mesh := mi.mesh
		for i in arrays_mesh.get_surface_count():
			var m := arrays_mesh.surface_get_material(i)
			if m and m.resource_name == "Visor":
				var verts: PackedVector3Array = arrays_mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
				var sum := Vector3.ZERO
				for v in verts:
					sum += v
				visor_z = (mi.global_transform * (sum / verts.size())).z
	assert_true(visor_z < -0.05, "la visera debe estar en la cara frontal (−Z); z=%s" % visor_z)
