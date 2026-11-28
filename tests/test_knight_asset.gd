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


const ANIMS := {
	# nombre: [duración en s, en bucle]
	"idle": [2.0, true], "walk": [0.7, true], "run": [0.7, true], "roll": [0.6, false],
	"jump_start": [0.2, false], "air": [0.6, true], "land": [0.25, false],
	"attack_1": [0.7, false], "attack_2": [0.8, false], "attack_3": [0.9333, false],
	"block": [1.0, true],
	"block_walk_f": [0.8, true], "block_walk_b": [0.8, true],
	"block_strafe_l": [0.8, true], "block_strafe_r": [0.8, true],
	"idle_u": [2.0, true], "walk_u": [0.7, true], "run_u": [0.7, true],
	"draw": [0.4, false], "sheathe": [0.8, false],
	"hit": [0.5, false], "block_hit": [0.4667, false], "death": [1.5, false],
	"attack_2_chain": [0.7667, false], "attack_3_chain": [0.8667, false],
}


func _player(k: Node) -> AnimationPlayer:
	var aps := k.find_children("*", "AnimationPlayer", true, false)
	assert_true(aps.size() == 1, "debe haber un AnimationPlayer en el modelo")
	return aps[0] if aps.size() > 0 else null


func test_animations() -> void:
	var k := _knight()
	if k == null:
		return
	var ap := _player(k)
	if ap == null:
		return
	for name in ANIMS:
		assert_true(ap.has_animation(name), "falta la animación " + name)
		if not ap.has_animation(name):
			continue
		var a := ap.get_animation(name)
		assert_near(a.length, ANIMS[name][0], 0.02, "duración de " + name)
		var loops: bool = a.loop_mode != Animation.LOOP_NONE
		assert_true(loops == ANIMS[name][1], "%s: bucle=%s, esperado %s" % [name, loops, ANIMS[name][1]])


func test_no_cape_or_root_tracks() -> void:
	var k := _knight()
	if k == null:
		return
	var ap := _player(k)
	if ap == null:
		return
	for name in ap.get_animation_list():
		var a := ap.get_animation(name)
		for t in a.get_track_count():
			var sub := str(a.track_get_path(t).get_concatenated_subnames())
			assert_true(not sub.begins_with("cape_"), "%s anima la capa (%s)" % [name, sub])
			assert_true(sub != "root", "%s anima el hueso root" % name)


## Postura (relativa a la cadera) de varios huesos y la punta de la espada en el instante t.
func _pose(k: Node, anim: String, t: float) -> PackedVector3Array:
	var ap: AnimationPlayer = k.find_children("*", "AnimationPlayer", true, false)[0]
	var sk: Skeleton3D = k.find_children("*", "Skeleton3D", true, false)[0]
	ap.play(anim)
	ap.seek(t, true)
	ap.pause()
	sk.force_update_all_bone_transforms()
	var hips := sk.get_bone_global_pose(sk.find_bone("hips")).origin
	var out := PackedVector3Array()
	for b in ["hand_R", "hand_L", "forearm_R", "head", "chest", "foot_L", "foot_R"]:
		out.append(sk.get_bone_global_pose(sk.find_bone(b)).origin - hips)
	var s := sk.get_bone_global_pose(sk.find_bone("sword"))
	out.append(s.origin + s.basis.y.normalized() * 0.8 - hips)
	return out


func test_chain_animations_start_where_previous_attack_leaves_off() -> void:
	var k := _knight()
	if k == null:
		return
	await wait_physics(1)
	# el combo enlaza 0,167 s después del impacto del golpe anterior
	for case in [["attack_1", 0.30 + 0.1667, "attack_2_chain"], ["attack_2", 0.3667 + 0.1667, "attack_3_chain"]]:
		var a := _pose(k, case[0], case[1])
		var b := _pose(k, case[2], 0.0)
		var worst := 0.0
		for i in a.size():
			worst = maxf(worst, a[i].distance_to(b[i]))
		assert_true(worst < 0.05, "%s empieza en la postura en que termina %s (máx. %.3f m)" % [case[2], case[0], worst])
