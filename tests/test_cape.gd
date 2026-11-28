extends "res://tests/player_helpers.gd"

const FREE_LANE := Vector3(12, 0, 20)


func _cape(p: Node):
	var c = p.get_node("Model").cape
	assert_true(c != null, "el modelo debe exponer su CapeSimulator en 'cape'")
	return c


func _tip_local(p: Node3D, cape) -> Vector3:
	var pts: PackedVector3Array = cape.get_points()
	return p.global_transform.affine_inverse() * pts[pts.size() - 1]


func test_cape_hangs_at_rest() -> void:
	var p := await setup_player(FREE_LANE)
	var cape = _cape(p)
	if cape == null:
		return
	await wait_physics(60)
	var tip := _tip_local(p, cape)
	assert_true(tip.y < 1.0, "la punta de la capa cuelga por debajo del pecho (y=%.2f)" % tip.y)
	assert_true(tip.y > 0.3, "la capa no cae hasta el suelo (y=%.2f)" % tip.y)
	assert_true(tip.z > 0.12, "la capa queda detrás del cuerpo (+Z local, z=%.2f)" % tip.z)


func test_cape_trails_when_running() -> void:
	var p := await setup_player(FREE_LANE)
	var cape = _cape(p)
	if cape == null:
		return
	await wait_physics(60)
	var rest := _tip_local(p, cape)
	press_key(KEY_W, true)
	press_key(KEY_SHIFT, true)
	await wait_physics(60)
	var running := _tip_local(p, cape)
	press_key(KEY_W, false)
	press_key(KEY_SHIFT, false)
	assert_true(running.z > rest.z + 0.1, "al correr la capa ondea hacia atrás (reposo z=%.2f, corriendo z=%.2f)" % [rest.z, running.z])


func test_cape_outside_body() -> void:
	var p := await setup_player(FREE_LANE)
	var cape = _cape(p)
	if cape == null:
		return
	var worst := 0.0
	press_key(KEY_W, true)
	press_key(KEY_SHIFT, true)
	for i in 120:
		if i == 40 or i == 90:
			await hold([KEY_CTRL], 1)
		await wait_physics(1)
		for pt in cape.get_points():
			for s in cape.get_collider_spheres():
				worst = maxf(worst, s.radius - pt.distance_to(s.center))
	press_key(KEY_W, false)
	press_key(KEY_SHIFT, false)
	assert_true(worst <= 0.03, "la capa no se mete en el cuerpo más de 3 cm (máx %.3f m)" % worst)


func test_cape_bones_follow_points() -> void:
	var p := await setup_player(FREE_LANE)
	var cape = _cape(p)
	if cape == null:
		return
	press_key(KEY_W, true)
	await wait_physics(40)
	press_key(KEY_W, false)
	await wait_physics(1)
	var sk: Skeleton3D = cape.get_skeleton()
	var pts: PackedVector3Array = cape.get_points()
	# la cabeza de cape_4 coincide con la punta de cape_3
	var head4 := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("cape_4")).origin
	assert_true(head4.distance_to(pts[2]) < 0.08, "los huesos de la capa siguen a la simulación (%.3f m)" % head4.distance_to(pts[2]))
