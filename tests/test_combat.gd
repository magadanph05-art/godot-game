extends "res://tests/combat_helpers.gd"

const LANE := Vector3(12, 0, 20)


func test_sword_hits_enemy_in_front_only() -> void:
	var p := await setup_player(LANE)  # el caballero y la cámara miran a −Z
	draw_now(p)
	var front := spawn_enemy("bruto", LANE + Vector3(0, 0, -1.3))
	var back := spawn_enemy("bruto", LANE + Vector3(0, 0, 1.5))
	front.set_physics_process(false)
	back.set_physics_process(false)
	click()
	await wait_physics(24)
	assert_near(front.health.current, 150 - 20, 0.01, "el primer golpe hace 20 al enemigo de delante")
	assert_near(back.health.current, 150, 0.01, "no daña al de detrás")


func test_combo_damage_values() -> void:
	var p := await setup_player(LANE)
	draw_now(p)
	var e := spawn_enemy("jefe", LANE + Vector3(0, 0, -1.6))
	e.set_physics_process(false)
	for f in 160:
		if f in [0, 15, 30]:
			click()
		await wait_physics(1)
	assert_near(e.health.current, 1200 - 20 - 20 - 35, 0.01, "combo completo: 20 + 20 + 35")


func test_sword_knockback() -> void:
	var p := await setup_player(LANE)
	draw_now(p)
	var e := spawn_enemy("esbirro", LANE + Vector3(0, 0, -1.3))
	var before := e.global_position.z
	click()
	await wait_physics(30)
	assert_true(e.global_position.z < before - 0.3, "el golpe empuja al enemigo (de %.2f a %.2f)" % [before, e.global_position.z])


func test_player_takes_damage_and_dies() -> void:
	var p := await setup_player(LANE)
	var combat = p.get_node("Combat")
	var died := [false]
	combat.died.connect(func(): died[0] = true)
	p.take_damage(30)
	assert_near(player_health(p), 70, 0.01, "el jugador recibe daño")
	await wait_physics(40)
	p.take_damage(500)
	assert_true(died[0] and combat.is_dead(), "el jugador muere al llegar a 0")


func test_no_damage_while_rolling() -> void:
	var p := await setup_player(LANE)
	await hold([KEY_CTRL], 2)
	p.take_damage(30)
	assert_near(player_health(p), 100, 0.01, "rodando no recibe daño")


func test_hit_reaction_and_death_animation() -> void:
	var p := await setup_player(LANE)
	var v = p.get_node("Model")
	p.take_damage(10)
	await wait_physics(2)
	assert_true(v.animation_tree.get("parameters/upper/active"), "al recibir un golpe el caballero reacciona")
	await wait_physics(40)
	p.take_damage(500)
	await wait_physics(10)
	assert_true(p.state == p.State.DEAD and v.get_current_state() == &"death", "al morir cae (estado %s)" % v.get_current_state())
	var a := p.global_position
	await hold([KEY_W], 30)
	assert_true(flat_distance(a, p.global_position) < 0.1, "muerto no se mueve")
