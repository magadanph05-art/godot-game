extends "res://tests/combat_helpers.gd"

const LANE := Vector3(12, 0, 20)


func test_presets_exist() -> void:
	for kind in ["esbirro", "corredor", "bruto", "jefe"]:
		var s = EnemyStats.preset(kind)
		assert_true(s != null and s.max_health > 0 and s.xp > 0, "existe el enemigo " + kind)


func test_enemy_chases_player() -> void:
	var p := await setup_player(LANE)
	var e := spawn_enemy("esbirro", LANE + Vector3(0, 0, -8))
	await wait_physics(60)
	var d := flat_distance(e.global_position, p.global_position)
	assert_true(d < 6.0, "el enemigo se acerca al jugador (distancia %.2f)" % d)
	assert_true(e.global_position.y > -0.05, "el enemigo no atraviesa el suelo")


func test_enemy_telegraphs_then_hits() -> void:
	var p := await setup_player(LANE)
	var e := spawn_enemy("esbirro", LANE + Vector3(0, 0, -1.2))
	var start := player_health(p)
	var saw_windup := false
	for i in 20:  # 0,33 s: dentro de la preparación (0,45 s) todavía no hay daño
		await wait_physics(1)
		saw_windup = saw_windup or e.state == e.State.WINDUP
	assert_true(saw_windup, "el enemigo prepara el ataque (aviso visible)")
	assert_near(player_health(p), start, 0.001, "no golpea durante la preparación")
	await wait_physics(30)
	assert_near(player_health(p), start - 10, 0.001, "tras la preparación golpea (10 de daño)")


func test_roll_dodges_attack() -> void:
	var p := await setup_player(LANE)
	var e := spawn_enemy("esbirro", LANE + Vector3(0, 0, -1.2))
	for i in 60:
		await wait_physics(1)
		if e.state == e.State.WINDUP:
			break
	var start := player_health(p)
	await hold([KEY_CTRL], 2)
	await wait_physics(30)
	assert_near(player_health(p), start, 0.001, "rodar durante la preparación esquiva el golpe")


func test_enemy_dies_and_reports_xp() -> void:
	await setup_player(LANE)
	var e := spawn_enemy("esbirro", LANE + Vector3(0, 0, -6))
	var got := []
	e.died.connect(func(enemy): got.append(enemy.stats.xp))
	e.take_damage(1000.0, Vector3.ZERO)
	await wait_physics(40)
	assert_true(got == [10], "al morir emite died con su experiencia (obtenido %s)" % [got])
	assert_true(not is_instance_valid(e) or e.is_queued_for_deletion(), "el enemigo muerto desaparece")


func test_health_multiplier() -> void:
	await setup_player(LANE)
	var e := spawn_enemy("esbirro", LANE + Vector3(0, 0, -6))
	e.set_health_multiplier(1.5)
	assert_near(e.health.max_health, 60, 0.01, "la vida escala con el multiplicador de oleada")


func test_corredor_warning_long_enough() -> void:
	for kind in ["esbirro", "corredor", "bruto", "jefe"]:
		assert_true(EnemyStats.preset(kind).windup >= 0.45, "%s avisa al menos 0,45 s antes de golpear" % kind)


func test_enemy_gets_around_pillar() -> void:
	var main := spawn("res://scenes/main.tscn")
	await wait_physics(2)
	main.get_node("Game/WaveManager").set_physics_process(false)
	var p: CharacterBody3D = main.get_node("Player")
	p.global_position = Vector3(8, 0, 7.6)  # detrás de la columna (8, 0, 6)
	var e := spawn_enemy("esbirro", Vector3(8.05, 0, 0))  # la línea recta choca con la columna
	var reached := false
	for i in 420:
		await wait_physics(1)
		if e.state == e.State.WINDUP or flat_distance(e.global_position, p.global_position) < e.stats.attack_range:
			reached = true
			break
	assert_true(reached, "el enemigo rodea la columna y llega al jugador (está en %s)" % e.global_position)


func test_aura_does_not_hide_warning() -> void:
	var p := await setup_player(LANE)
	p.get_node("Combat").apply_upgrade("aura")
	var e := spawn_enemy("bruto", LANE + Vector3(0, 0, -1.8))
	var whitened := 0
	for i in 60:
		await wait_physics(1)
		if e._body_material.albedo_color != e.stats.color:
			whitened += 1
	assert_true(whitened == 0, "el daño del aura no hace parpadear al enemigo (%d fotogramas)" % whitened)
