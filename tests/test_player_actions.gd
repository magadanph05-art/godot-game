extends "res://tests/player_helpers.gd"

const FREE_LANE := Vector3(12, 0, 20)


func _forward(p: Node) -> Vector3:
	return -p.get_node("Model").global_basis.z


func _armed(pos: Vector3) -> CharacterBody3D:
	var p := await setup_player(pos)
	draw_now(p)
	return p


func _roll() -> void:
	await hold([KEY_CTRL], 2)


func test_roll_distance() -> void:
	var p := await setup_player(FREE_LANE)
	var a := p.global_position
	press_key(KEY_CTRL, true)
	await wait_physics(36)  # 0,6 s
	press_key(KEY_CTRL, false)
	assert_near(flat_distance(a, p.global_position), 4.5, 0.4, "distancia de la voltereta")


func test_roll_sets_state_and_invulnerability() -> void:
	var p := await setup_player(FREE_LANE)
	await _roll()
	assert_true(p.state == p.State.ROLL, "Ctrl debe iniciar la voltereta")
	assert_true(p.is_invulnerable(), "invulnerable durante la voltereta")
	await wait_physics(40)
	assert_true(p.state == p.State.MOVE and not p.is_invulnerable(), "tras 0,6 s vuelve a MOVE y deja de ser invulnerable")


func test_roll_cooldown() -> void:
	var p := await setup_player(FREE_LANE)
	await _roll()
	await wait_physics(40)  # ≈0,7 s desde el inicio
	await _roll()
	assert_true(p.state == p.State.MOVE, "a los 0,7 s la voltereta sigue en recarga")
	await wait_physics(48)  # ≈1,5 s desde el inicio
	await _roll()
	assert_true(p.state == p.State.ROLL, "a los 1,5 s se puede volver a rodar")


func test_roll_no_input_uses_facing() -> void:
	var p := await setup_player(FREE_LANE)
	p.get_node("Model").rotation.y = -PI / 2  # mira a +X
	var a := p.global_position
	await _roll()
	await wait_physics(34)
	var d := p.global_position - a
	assert_true(d.x > 3.5 and absf(d.z) < 0.3, "sin teclas rueda hacia donde mira (d=%s)" % d)


func test_roll_uses_input_direction() -> void:
	var p := await setup_player(FREE_LANE)
	var a := p.global_position
	press_key(KEY_D, true)
	await _roll()
	press_key(KEY_D, false)
	await wait_physics(30)
	var d := p.global_position - a
	assert_true(d.x > 3.0, "con D pulsada rueda hacia la derecha de la cámara (d=%s)" % d)


func test_roll_into_crate_stops() -> void:
	var p := await setup_player(Vector3(0, 0, -2))  # la caja ocupa z ∈ [−4,5, −3,5]
	var min_z := INF
	await _roll()
	for i in 40:
		await wait_physics(1)
		min_z = minf(min_z, p.global_position.z)
	assert_true(min_z > -3.5 + 0.35 - 0.02, "la voltereta no atraviesa la caja (z mínima %.3f)" % min_z)


func test_roll_into_wall_stops() -> void:
	var p := await setup_player(Vector3(0, 0, 6))  # la pared ocupa z ∈ [7,75, 8,25]
	p.get_node("Model").rotation.y = PI  # mira a +Z
	var max_z := -INF
	await _roll()
	for i in 40:
		await wait_physics(1)
		max_z = maxf(max_z, p.global_position.z)
	assert_true(max_z < 7.75 - 0.35 + 0.02, "la voltereta no atraviesa la pared (z máxima %.3f)" % max_z)


func test_roll_off_ledge_falls() -> void:
	var p := await setup_player(Vector3(-5, 1, 0))  # plataforma: x ∈ [−8, −4], techo en y=1
	p.get_node("Model").rotation.y = -PI / 2  # mira a +X, hacia el borde
	await _roll()
	await wait_physics(120)
	assert_true(p.is_on_floor(), "tras caer debe estar en el suelo")
	assert_near(p.global_position.y, 0.0, 0.05, "aterriza en el suelo de la arena")
	assert_true(p.state == p.State.MOVE, "vuelve al estado normal")


func test_no_roll_in_air() -> void:
	var p := await setup_player(FREE_LANE)
	await hold([KEY_SPACE], 2)
	await wait_physics(8)
	await _roll()
	assert_true(p.state != p.State.ROLL, "no se puede rodar en el aire")


func test_attack_faces_camera() -> void:
	var p := await setup_player(FREE_LANE)
	p.get_node("CameraPivot").rotation.y = PI / 2  # la cámara mira a −X
	click()
	await wait_physics(10)
	var f := _forward(p)
	assert_true(p.state == p.State.ATTACK, "el clic inicia un espadazo")
	assert_true(f.angle_to(Vector3(-1, 0, 0)) < deg_to_rad(10), "el espadazo va hacia la cámara (mira %s)" % f)


func test_combo_chain() -> void:
	var p := await _armed(FREE_LANE)
	var seen: Array[int] = []
	for wait in [40, 46, 0]:
		click()
		await wait_physics(3)
		seen.append(p.combo_index)
		await wait_physics(wait)  # termina el golpe; dentro de la ventana para encadenar
	assert_true(seen == [1, 2, 3], "tres clics encadenan 1, 2, 3 (obtenido %s)" % [seen])


func test_combo_buffered_click_chains() -> void:
	var p := await _armed(FREE_LANE)
	click()
	await wait_physics(24)  # 0,4 s: después del impacto, aún en el golpe 1
	click()
	await wait_physics(30)
	assert_true(p.combo_index == 2 and p.state == p.State.ATTACK, "un clic durante el golpe encadena el siguiente (combo %d)" % p.combo_index)


func test_combo_resets() -> void:
	var p := await _armed(FREE_LANE)
	click()
	await wait_physics(42 + 30)  # termina el golpe (0,7 s) y se pasa la ventana (0,35 s)
	click()
	await wait_physics(3)
	assert_true(p.combo_index == 1, "pasada la ventana el combo vuelve a 1 (es %d)" % p.combo_index)


func test_attack_hit_signal() -> void:
	var p := await _armed(FREE_LANE)
	var hits: Array = []
	p.attack_hit.connect(func(i): hits.append(i))
	click()
	await wait_physics(15)
	assert_true(hits.is_empty(), "el impacto no llega antes de 0,3 s")
	await wait_physics(8)
	assert_true(hits == [1], "attack_hit(1) se emite una vez en el impacto (obtenido %s)" % [hits])


func test_roll_cancels_after_hit_only() -> void:
	var p := await _armed(FREE_LANE)
	click()
	await wait_physics(4)  # antes del impacto
	await _roll()
	assert_true(p.state == p.State.ATTACK, "la voltereta no cancela el golpe antes del impacto")
	await wait_physics(20)  # ya pasado el impacto
	await _roll()
	assert_true(p.state == p.State.ROLL, "la voltereta cancela la recuperación del golpe")
	assert_true(p.combo_index == 0, "rodar reinicia el combo")


func test_attack_right_after_roll() -> void:
	var p := await setup_player(FREE_LANE)
	await _roll()
	await wait_physics(36)
	click()
	await wait_physics(2)
	assert_true(p.state == p.State.ATTACK and p.combo_index == 1, "tras la voltereta se puede atacar ya, desde el golpe 1")


func test_simultaneous_attack_and_roll() -> void:
	var p := await setup_player(FREE_LANE)
	for i in 20:
		press_key(KEY_CTRL, true)
		click()
		await wait_physics(1)
		press_key(KEY_CTRL, false)
		await wait_physics(4)
	await wait_physics(120)
	assert_true(p.state == p.State.MOVE, "tras machacar botones vuelve a MOVE (estado %s)" % p.state)
	var a := p.global_position
	await hold([KEY_W], 30)
	assert_true(flat_distance(a, p.global_position) > 1.0, "y se puede mover con normalidad")


func test_no_jump_during_attack() -> void:
	var p := await setup_player(FREE_LANE)
	click()
	await wait_physics(3)
	await hold([KEY_SPACE], 2)
	var max_y := 0.0
	for i in 20:
		await wait_physics(1)
		max_y = maxf(max_y, p.global_position.y)
	assert_true(max_y < 0.05, "no se salta durante un espadazo (y máx %.2f)" % max_y)


func test_no_attack_in_air() -> void:
	var p := await setup_player(FREE_LANE)
	await hold([KEY_SPACE], 2)
	await wait_physics(6)
	click()
	await wait_physics(2)
	assert_true(p.state == p.State.MOVE, "no se ataca en el aire")


func test_jump_and_land() -> void:
	var p := await setup_player(FREE_LANE)
	await hold([KEY_SPACE], 2)
	var max_y := 0.0
	for i in 90:
		await wait_physics(1)
		max_y = maxf(max_y, p.global_position.y)
	assert_true(max_y > 0.7, "el salto sube más de 0,7 m (%.2f)" % max_y)
	assert_true(p.is_on_floor(), "vuelve al suelo")


func test_falling_interrupts_attack() -> void:
	var p := await _armed(Vector3(-4.3, 1, 0))  # al borde de la plataforma
	p.get_node("CameraPivot").rotation.y = -PI / 2  # cámara hacia +X: el avance del golpe lo saca del borde
	click()
	await wait_physics(30)
	assert_true(p.state == p.State.MOVE, "caerse durante el golpe lo interrumpe (estado %s)" % p.state)
	assert_true(p.global_position.y < 0.9, "está cayendo o en el suelo (y=%.2f)" % p.global_position.y)


func test_mashing_attack_reaches_third_hit() -> void:
	var p := await _armed(FREE_LANE)
	var best := 0
	for f in 130:
		if f in [0, 15, 30]:
			click()
		await wait_physics(1)
		best = maxi(best, p.combo_index)
	assert_true(best == 3, "machacar el clic (0; 0,25; 0,5 s) llega al tercer golpe (llegó a %d)" % best)


func test_roll_pressed_just_before_hit_is_buffered() -> void:
	var p := await _armed(FREE_LANE)
	click()
	await wait_physics(12)  # 0,2 s: antes del impacto (0,3 s)
	await _roll()
	assert_true(p.state == p.State.ATTACK, "antes del impacto el golpe no se cancela")
	await wait_physics(10)
	assert_true(p.state == p.State.ROLL, "la voltereta pulsada poco antes del impacto se ejecuta al llegar al impacto")




func test_combo_chains_soon_after_hit() -> void:
	var p := await _armed(FREE_LANE)
	click()
	await wait_physics(5)
	click()  # en cola durante el golpe 1
	await wait_physics(25)  # 0,5 s: impacto (0,3 s) + 0,15 s ya pasados, aún sin terminar la animación (0,7 s)
	assert_true(p.combo_index == 2, "el siguiente golpe empieza 0,167 s después del impacto, sin esperar al final (combo %d)" % p.combo_index)
