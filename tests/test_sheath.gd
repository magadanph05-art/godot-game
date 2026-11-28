extends "res://tests/combat_helpers.gd"

const LANE := Vector3(12, 0, 20)


func test_first_attack_draws_then_hits() -> void:
	var p := await setup_player(LANE)
	var v = p.get_node("Model")
	assert_true(not v.is_sword_drawn(), "empieza con la espada envainada")
	var e := spawn_enemy("bruto", LANE + Vector3(0, 0, -1.3))
	e.set_physics_process(false)
	click()
	await wait_physics(12)
	assert_true(v.is_sword_drawn(), "el primer clic desenvaina")
	await wait_physics(10)
	assert_true(v.get_current_state() == &"attack_1", "y después golpea (%s)" % v.get_current_state())
	await wait_physics(20)
	assert_near(e.health.current, 130, 0.01, "el golpe llega tras desenvainar (0,3 s + 0,3 s)")


func test_combo_continues_after_draw() -> void:
	var p := await setup_player(LANE)
	var v = p.get_node("Model")
	click()
	await wait_physics(15)
	click()
	await wait_physics(70)
	assert_true(String(v.get_current_state()).begins_with("attack_2") and p.combo_index == 2, "tras desenvainar sigue el combo (%s)" % v.get_current_state())


func test_attack_when_drawn_starts_at_once() -> void:
	var p := await setup_player(LANE)
	var v = p.get_node("Model")
	click()
	await wait_physics(110)  # desenvaina, golpea, termina y se pasa la ventana del combo
	click()
	await wait_physics(3)
	assert_true(v.get_current_state() == &"attack_1", "con la espada en la mano el golpe empieza sin esperar (%s)" % v.get_current_state())


func test_sheathes_after_calm() -> void:
	var p := await setup_player(LANE)
	var v = p.get_node("Model")
	click()
	await wait_physics(60 * 4)
	assert_true(v.is_sword_drawn(), "a los 4 s aún la lleva en la mano")
	await wait_physics(60 * 3)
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
