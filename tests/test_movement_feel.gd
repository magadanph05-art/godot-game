extends "res://tests/player_helpers.gd"

const LANE := Vector3(12, 0, 20)


func _flat_speed(p: CharacterBody3D) -> float:
	return Vector2(p.velocity.x, p.velocity.z).length()


func test_quick_start() -> void:
	var p := await setup_player(LANE)
	press_key(KEY_W, true)
	await wait_physics(9)  # 0,15 s
	var s := _flat_speed(p)
	press_key(KEY_W, false)
	assert_true(s >= 0.9 * 4.5, "arranca rápido: ≥90 %% de la velocidad en 0,15 s (%.2f m/s)" % s)


func test_quick_stop_no_slide() -> void:
	var p := await setup_player(LANE)
	press_key(KEY_W, true)
	await wait_physics(40)
	press_key(KEY_W, false)
	var a := p.global_position
	await wait_physics(12)  # 0,2 s
	assert_true(_flat_speed(p) < 0.2, "se detiene en 0,2 s (%.2f m/s)" % _flat_speed(p))
	assert_true(flat_distance(a, p.global_position) < 0.5, "sin patinar al frenar (%.2f m)" % flat_distance(a, p.global_position))


func test_quick_reverse() -> void:
	var p := await setup_player(LANE)
	press_key(KEY_W, true)
	await wait_physics(40)
	press_key(KEY_W, false)
	press_key(KEY_S, true)
	await wait_physics(12)  # 0,2 s
	press_key(KEY_S, false)
	assert_true(p.velocity.z > 0.7 * 4.5, "cambia de sentido en 0,2 s (vz=%.2f)" % p.velocity.z)
	var f: Vector3 = -p.get_node("Model").global_basis.z
	assert_true(f.z > 0.9, "y el caballero ya mira hacia atrás (%s)" % f)


func test_lean_into_turns() -> void:
	var p := await setup_player(LANE)
	press_key(KEY_W, true)
	press_key(KEY_SHIFT, true)
	await wait_physics(30)
	var pivot: Node3D = p.get_node("CameraPivot")
	var max_lean := 0.0
	for i in 30:
		pivot.rotation.y += 0.05  # girar la cámara mientras corre
		await wait_physics(1)
		max_lean = maxf(max_lean, absf(p.get_node("Model").rotation.z))
	press_key(KEY_W, false)
	press_key(KEY_SHIFT, false)
	assert_true(max_lean > deg_to_rad(4), "se inclina al girar corriendo (%.1f°)" % rad_to_deg(max_lean))
	await wait_physics(40)
	assert_true(absf(p.get_node("Model").rotation.z) < deg_to_rad(1), "y se endereza al parar")


func test_camera_follows_smoothly() -> void:
	var p := await setup_player(LANE)
	var pivot: Node3D = p.get_node("CameraPivot")
	press_key(KEY_W, true)
	press_key(KEY_SHIFT, true)
	await wait_physics(30)
	var lag := flat_distance(pivot.global_position, p.global_position)
	press_key(KEY_W, false)
	press_key(KEY_SHIFT, false)
	assert_true(lag > 0.05 and lag < 0.8, "la cámara sigue con un ligero retardo (%.2f m)" % lag)
	await wait_physics(45)
	assert_true(flat_distance(pivot.global_position, p.global_position) < 0.05, "y se recoloca al parar")


func test_camera_fov_widens_when_sprinting() -> void:
	var p := await setup_player(LANE)
	var cam: Camera3D = p.get_node("CameraPivot/Camera3D")
	var base := cam.fov
	press_key(KEY_W, true)
	press_key(KEY_SHIFT, true)
	await wait_physics(45)
	var sprint_fov := cam.fov
	press_key(KEY_W, false)
	press_key(KEY_SHIFT, false)
	assert_true(sprint_fov > base + 4, "al correr la cámara se abre (%.1f → %.1f)" % [base, sprint_fov])


func test_camera_eases_back_after_obstruction() -> void:
	var p := await setup_player(Vector3(0, 0, 7.0))  # pared detrás de la cámara
	await wait_physics(20)
	var arm: SpringArm3D = p.get_node("CameraPivot/SpringArm3D")
	var cam: Camera3D = p.get_node("CameraPivot/Camera3D")
	var near := cam.position.z
	p.get_node("CameraPivot").rotation.y = PI  # la cámara pasa al lado libre
	await wait_physics(3)
	var after := cam.position.z
	await wait_physics(60)
	assert_true(after < arm.spring_length - 0.3, "vuelve a su distancia poco a poco, no de golpe (%.2f)" % after)
	assert_near(cam.position.z, arm.spring_length, 0.1, "y acaba en su distancia normal")
	assert_true(near < arm.spring_length, "(la pared la había acercado: %.2f)" % near)


func test_locomotion_anim_speed_matches_movement() -> void:
	var p := await setup_player(LANE)
	var v = p.get_node("Model")
	press_key(KEY_W, true)
	await wait_physics(40)
	var walk_scale: float = v.get_locomotion_time_scale()
	press_key(KEY_SHIFT, true)
	await wait_physics(40)
	var run_scale: float = v.get_locomotion_time_scale()
	press_key(KEY_W, false)
	press_key(KEY_SHIFT, false)
	assert_true(walk_scale > 0.8 and walk_scale < 1.6, "al caminar la animación va a velocidad natural (%.2f)" % walk_scale)
	assert_true(run_scale > 0.8 and run_scale < 1.6, "al correr también (%.2f)" % run_scale)


func test_chained_attacks_skip_idle_pose() -> void:
	var p := await setup_player(LANE)
	var v = p.get_node("Model")
	var states := []
	for f in 100:
		if f in [0, 15, 30]:
			click()
		await wait_physics(1)
		var s: StringName = v.get_current_state()
		if states.is_empty() or states[-1] != s:
			states.append(s)
	var i1 := states.find(&"attack_draw") if states.has(&"attack_draw") else states.find(&"attack_1")
	var i3 := states.find(&"attack_3")
	assert_true(i1 != -1 and i3 != -1, "se ven los tres golpes (%s)" % [states])
	assert_true(not states.slice(i1, i3).has(&"locomotion"), "sin volver a reposo entre golpes (%s)" % [states])


func test_attack_buffered_from_roll_end() -> void:
	var p := await setup_player(LANE)
	await hold([KEY_CTRL], 2)
	await wait_physics(26)  # quedan ≈0,1 s de voltereta
	click()
	await wait_physics(12)
	assert_true(p.state == p.State.ATTACK, "un clic al final de la voltereta ataca al terminarla")


func test_move_cancels_attack_recovery() -> void:
	var p := await setup_player(LANE)
	click()
	await wait_physics(23)  # 0,38 s: pasado el impacto, en la recuperación
	press_key(KEY_D, true)
	await wait_physics(2)
	assert_true(p.state == p.State.MOVE, "moverse corta la recuperación del espadazo")
	press_key(KEY_D, false)


func test_move_does_not_cancel_before_hit() -> void:
	var p := await setup_player(LANE)
	press_key(KEY_D, true)
	await wait_physics(10)
	click()
	await wait_physics(6)
	assert_true(p.state == p.State.ATTACK, "moverse no corta el golpe antes del impacto")
	press_key(KEY_D, false)


func test_coyote_jump() -> void:
	var p := await setup_player(Vector3(-4.5, 1, 0))  # borde de la plataforma
	p.get_node("CameraPivot").rotation.y = -PI / 2  # hacia +X
	press_key(KEY_W, true)
	for i in 60:
		await wait_physics(1)
		if not p.is_on_floor():
			break
	await wait_physics(4)  # ≈0,07 s en el aire
	press_key(KEY_W, false)
	var y := p.global_position.y
	await hold([KEY_SPACE], 2)
	await wait_physics(10)
	assert_true(p.global_position.y > y + 0.2, "se puede saltar justo después de salir del borde (y %.2f → %.2f)" % [y, p.global_position.y])


func test_jump_buffer_before_landing() -> void:
	var p := await setup_player(LANE)
	await hold([KEY_SPACE], 2)
	for i in 120:
		await wait_physics(1)
		if p.velocity.y < 0 and p.global_position.y < 0.25:
			break
	await hold([KEY_SPACE], 1)  # pulsado justo antes de tocar el suelo
	var max_y := 0.0
	for i in 40:
		await wait_physics(1)
		max_y = maxf(max_y, p.global_position.y)
	assert_true(max_y > 0.6, "el salto pulsado justo antes de aterrizar se ejecuta al tocar suelo (%.2f)" % max_y)
