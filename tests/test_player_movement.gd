extends "res://tests/player_helpers.gd"


func _steady_speed(keys: Array) -> float:
	var p := await setup_player(Vector3(12, 0, 20))  # carril libre hacia −Z
	for k in keys:
		press_key(k, true)
	await wait_physics(30)  # acelerar
	var a := p.global_position
	await wait_physics(60)  # 1 s a velocidad constante
	var b := p.global_position
	for k in keys:
		press_key(k, false)
	return flat_distance(a, b)


func test_walk_speed() -> void:
	assert_near(await _steady_speed([KEY_W]), 4.5, 0.5, "metros recorridos caminando en 1 s")


func test_sprint_speed() -> void:
	assert_near(await _steady_speed([KEY_W, KEY_SHIFT]), 7.5, 0.7, "metros recorridos corriendo en 1 s")


func test_moves_relative_to_camera() -> void:
	var p := await setup_player()
	p.get_node("CameraPivot").rotation.y = PI / 2  # la cámara mira hacia −X
	var a := p.global_position
	await hold([KEY_W], 30)
	var d := p.global_position - a
	assert_true(d.x < -1.0 and absf(d.z) < 0.3, "W con la cámara girada 90° debe ir hacia −X (d=%s)" % d)


func test_model_turns_to_movement() -> void:
	var p := await setup_player()
	await hold([KEY_D], 40)
	var fwd: Vector3 = -p.get_node("Model").global_basis.z
	assert_true(fwd.x > 0.9, "tras moverse a la derecha el caballero debe mirar a +X (mira %s)" % fwd)


func test_never_below_floor() -> void:
	var p := await setup_player()
	var lowest := INF
	for k in [KEY_W, KEY_A, KEY_S, KEY_D]:
		press_key(k, true)
		press_key(KEY_SHIFT, true)
		for i in 45:
			await wait_physics(1)
			lowest = minf(lowest, p.global_position.y)
		press_key(k, false)
		press_key(KEY_SHIFT, false)
	assert_true(lowest >= -0.01, "el jugador nunca debe quedar bajo el suelo (mínimo y=%.3f)" % lowest)


func test_blocked_by_crate() -> void:
	var p := await setup_player()  # la caja ocupa z ∈ [−4,5, −3,5] delante del jugador
	var min_z := INF
	press_key(KEY_W, true)
	press_key(KEY_SHIFT, true)
	for i in 120:
		await wait_physics(1)
		min_z = minf(min_z, p.global_position.z)
	press_key(KEY_W, false)
	press_key(KEY_SHIFT, false)
	assert_true(min_z > -3.5 + 0.35 - 0.02, "no debe entrar en la caja (z mínima %.3f)" % min_z)


func test_walks_up_ramp() -> void:
	var p := await setup_player(Vector3(3, 0, 0))
	p.get_node("CameraPivot").rotation.y = -PI / 2  # la cámara mira hacia +X, donde sube la rampa
	await hold([KEY_W], 90)
	assert_true(p.global_position.y > 0.5, "debe subir por la rampa de 20° (y=%.2f)" % p.global_position.y)


func test_camera_not_in_wall() -> void:
	var p := await setup_player(Vector3(0, 0, 7.0))  # la pared ocupa z ∈ [7,75, 8,25], detrás de la cámara
	await wait_physics(20)
	var cam: Camera3D = p.get_node("CameraPivot/SpringArm3D/Camera3D")
	assert_true(cam.global_position.z <= 7.65, "la cámara no debe atravesar la pared (z=%.2f)" % cam.global_position.z)


func test_camera_rotates_with_mouse_when_captured() -> void:
	var p := await setup_player()
	var pivot: Node3D = p.get_node("CameraPivot")
	var before := pivot.rotation.y
	mouse_motion(Vector2(200, 0))
	await wait_physics(2)
	assert_true(absf(pivot.rotation.y - before) > 0.1, "con el ratón capturado, moverlo gira la cámara")


func test_released_mouse_does_not_rotate() -> void:
	var p := await setup_player()
	var pivot: Node3D = p.get_node("CameraPivot")
	await hold([KEY_ESCAPE], 2)
	assert_true(not p.mouse_captured, "Esc debe liberar el ratón")
	var before := pivot.rotation.y
	mouse_motion(Vector2(200, 0))
	await wait_physics(2)
	assert_near(pivot.rotation.y, before, 0.001, "con el ratón liberado la cámara no gira")


func test_recapture_click_no_attack() -> void:
	var p := await setup_player()
	await hold([KEY_ESCAPE], 2)
	click(MOUSE_BUTTON_LEFT)
	await wait_physics(3)
	assert_true(p.mouse_captured, "el clic debe recapturar el ratón")
	assert_true(p.state == p.State.MOVE, "el clic de recaptura no debe atacar")


func test_camera_wall_on_right_shoulder() -> void:
	var p := await setup_player(Vector3(0, 0, 7.4))  # pegado a la pared (z ∈ [7,75, 8,25]) por su derecha
	var cam: Camera3D = p.get_node("CameraPivot/SpringArm3D/Camera3D")
	for yaw in [-PI / 2, -PI / 2 + 0.3]:
		p.get_node("CameraPivot").rotation.y = yaw  # la cámara mira a +X; su derecha es la pared
		await wait_physics(10)
		assert_true(cam.global_position.z <= 7.65, "con la pared a la derecha la cámara no entra en ella (yaw %.2f, z=%.2f)" % [yaw, cam.global_position.z])
