extends "res://tests/combat_helpers.gd"

const LANE := Vector3(12, 0, 20)


func test_first_attack_draws_and_still_hits_on_time() -> void:
	var p := await setup_player(LANE)
	var v = p.get_node("Model")
	assert_true(not v.is_sword_drawn(), "empieza con la espada envainada")
	var e := spawn_enemy("bruto", LANE + Vector3(0, 0, -1.3))
	e.set_physics_process(false)
	click()
	await wait_physics(3)
	assert_true(v.get_current_state() == &"attack_draw", "el primer clic desenvaina de un tajo")
	await wait_physics(13)
	assert_near(e.health.current, 130, 0.01, "y golpea a tiempo (20 de daño)")
	assert_true(v.is_sword_drawn(), "la espada queda en la mano")


func test_combo_continues_after_draw() -> void:
	var p := await setup_player(LANE)
	var v = p.get_node("Model")
	click()
	await wait_physics(15)
	click()
	await wait_physics(25)
	assert_true(v.get_current_state() == &"attack_2" and p.combo_index == 2, "tras desenvainar sigue el combo (%s)" % v.get_current_state())


func test_attack_when_drawn_uses_normal_swing() -> void:
	var p := await setup_player(LANE)
	var v = p.get_node("Model")
	click()
	await wait_physics(80)  # termina el golpe y se pasa la ventana del combo
	click()
	await wait_physics(3)
	assert_true(v.get_current_state() == &"attack_1", "con la espada ya en la mano el golpe es normal (%s)" % v.get_current_state())


func test_sheathes_after_calm() -> void:
	var p := await setup_player(LANE)
	var v = p.get_node("Model")
	click()
	await wait_physics(60 * 4)
	assert_true(v.is_sword_drawn(), "a los 4 s aún la lleva en la mano")
	await wait_physics(60 * 2 + 40)
	assert_true(not v.is_sword_drawn(), "tras 5 s sin combatir la envaina")


func test_block_draws_sword() -> void:
	var p := await setup_player(LANE)
	var v = p.get_node("Model")
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT
	e.pressed = true
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await wait_physics(25)
	assert_true(p.state == p.State.BLOCK and v.is_sword_drawn(), "bloquear con la espada envainada la desenvaina")
