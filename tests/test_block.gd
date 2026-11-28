extends "res://tests/combat_helpers.gd"

const LANE := Vector3(12, 0, 20)


func _block(on: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT
	e.pressed = on
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _front(p: Node3D) -> Vector3:
	return p.global_position + Vector3(0, 0, -1.5)  # la cámara (y el bloqueo) miran a −Z


func _back(p: Node3D) -> Vector3:
	return p.global_position + Vector3(0, 0, 1.5)


func test_block_state_and_animation() -> void:
	var p := await setup_player(LANE)
	_block(true)
	await wait_physics(5)
	assert_true(p.state == p.State.BLOCK, "mantener clic derecho pone en guardia")
	assert_true(p.get_node("Model").get_current_state() == &"block", "con su animación de guardia")
	_block(false)
	await wait_physics(15)
	assert_true(p.state == p.State.MOVE, "al soltar vuelve al estado normal")


func test_block_reduces_front_damage() -> void:
	var p := await setup_player(LANE)
	_block(true)
	await wait_physics(20)  # pasada la ventana de parada perfecta
	p.take_damage(20.0, _front(p))
	assert_near(player_health(p), 100 - 6, 0.01, "bloquear de frente reduce el daño un 70 %")


func test_block_does_not_cover_back() -> void:
	var p := await setup_player(LANE)
	_block(true)
	await wait_physics(20)
	p.take_damage(20.0, _back(p))
	assert_near(player_health(p), 80, 0.01, "por la espalda el bloqueo no protege")


func test_perfect_parry() -> void:
	var p := await setup_player(LANE)
	_block(true)
	await wait_physics(4)
	var result = p.take_damage(20.0, _front(p))
	assert_near(player_health(p), 100, 0.01, "la parada perfecta anula el daño")
	assert_true(result == "parried", "y lo indica (resultado %s)" % result)


func test_parry_staggers_enemy() -> void:
	var p := await setup_player(LANE)
	var e := spawn_enemy("esbirro", LANE + Vector3(0, 0, -1.2))
	for i in 120:
		await wait_physics(1)
		if e.state == e.State.WINDUP and e._state_time >= e.stats.windup - 0.1:
			break
	_block(true)
	await wait_physics(12)
	assert_near(player_health(p), 100, 0.01, "parar el golpe real del enemigo no hace daño")
	assert_true(e.state == e.State.STAGGER, "el enemigo queda aturdido (estado %s)" % e.state)


func test_block_slows_and_prevents_attack_and_jump() -> void:
	var p := await setup_player(LANE)
	_block(true)
	await wait_physics(5)
	press_key(KEY_W, true)
	press_key(KEY_SHIFT, true)
	await wait_physics(20)
	var a := p.global_position
	await wait_physics(60)
	var d := flat_distance(a, p.global_position)
	press_key(KEY_W, false)
	press_key(KEY_SHIFT, false)
	assert_near(d, 1.8, 0.3, "en guardia se mueve al 40 % de caminar aunque corra")
	click()
	await hold([KEY_SPACE], 2)
	await wait_physics(5)
	assert_true(p.state == p.State.BLOCK and p.global_position.y < 0.05, "en guardia no ataca ni salta")


func test_block_faces_camera() -> void:
	var p := await setup_player(LANE)
	p.get_node("CameraPivot").rotation.y = PI / 2  # la cámara mira a −X
	_block(true)
	await wait_physics(20)
	var f: Vector3 = -p.get_node("Model").global_basis.z
	assert_true(f.angle_to(Vector3(-1, 0, 0)) < deg_to_rad(10), "en guardia mira hacia la cámara (%s)" % f)


func test_roll_out_of_block() -> void:
	var p := await setup_player(LANE)
	_block(true)
	await wait_physics(5)
	await hold([KEY_CTRL], 2)
	assert_true(p.state == p.State.ROLL, "se puede rodar desde la guardia")


func test_armadura_reduces_all_damage() -> void:
	var p := await setup_player(LANE)
	var c = p.get_node("Combat")
	for lvl in 3:
		c.apply_upgrade("armadura")
	p.take_damage(20.0, _back(p))
	assert_near(player_health(p), 100 - 14, 0.01, "Armadura III: −30 % (20 → 14)")
	await wait_physics(40)
	_block(true)
	await wait_physics(20)
	p.take_damage(20.0, _front(p))
	assert_near(player_health(p), 86 - 4.2, 0.01, "con bloqueo: 20 × 0,3 × 0,7 = 4,2")


func test_armadura_in_catalog() -> void:
	assert_true("armadura" in UpgradeCatalog.IDS, "Armadura es una mejora")
	var info := UpgradeCatalog.info("armadura")
	assert_true(info.kind == "stat" and info.levels.size() == 3, "estadística con 3 niveles")


func test_block_moving_steps_instead_of_sliding() -> void:
	var p := await setup_player(LANE)
	_block(true)
	await wait_physics(5)
	press_key(KEY_D, true)
	await wait_physics(30)
	var v = p.get_node("Model")
	var bp: Vector2 = v.get_block_blend_position()
	press_key(KEY_D, false)
	assert_true(bp.x > 0.7, "al moverse a la derecha en guardia da pasos laterales (%s)" % bp)
	assert_near(v.get_block_time_scale(), 1.0, 0.35, "al ritmo de su velocidad")
