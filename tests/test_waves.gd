extends "res://tests/game_helpers.gd"


func test_wave_table() -> void:
	var table: Array = load("res://scripts/game/wave_manager.gd").WAVES
	assert_true(table.size() == 10, "hay 10 oleadas")
	assert_true(table[0] == {"esbirro": 5}, "oleada 1: 5 esbirros (es %s)" % [table[0]])
	assert_true(table[4] == {"esbirro": 8, "corredor": 4, "bruto": 1}, "oleada 5 según el diseño")
	assert_true(table[9].get("jefe", 0) == 1, "la oleada 10 tiene al jefe")


func test_wave1_spawns_five_esbirros_away_from_player() -> void:
	var main = await start_game()
	await wait_physics(300)
	var enemies := alive_enemies()
	assert_true(enemies.size() == 5, "la oleada 1 trae 5 enemigos (hay %d)" % enemies.size())
	var player: Node3D = main.get_node("Player")
	for e in enemies:
		assert_true(e.stats.display_name == "Esbirro", "todos son esbirros")
	assert_true(waves(main).current_wave == 1, "estamos en la oleada 1")


func test_spawn_points_far_from_player() -> void:
	var main = await start_game()
	var player: Node3D = main.get_node("Player")
	var wm = waves(main)
	for i in 30:
		var p: Vector3 = wm.pick_spawn_point()
		assert_true(Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length() >= 8.0, "aparecen lejos del jugador")
		assert_true(Vector2(p.x, p.z).length() <= wm.arena_radius + 0.01, "aparecen dentro de la arena")


func test_wave_cleared_advances() -> void:
	var main = await start_game()
	var cleared := []
	waves(main).wave_cleared.connect(func(n): cleared.append(n))
	await clear_current_wave(main)
	assert_true(cleared == [1], "se emite wave_cleared(1) (obtenido %s)" % [cleared])
	await wait_physics(int(60 * (waves(main).break_time + 0.5)))
	assert_true(waves(main).current_wave == 2, "tras el respiro empieza la oleada 2")


func test_health_scales_per_wave() -> void:
	var main = await start_game()
	kill_all()
	waves(main).start_wave(5)
	await wait_physics(30)
	var e = alive_enemies()[0]
	var base: float = {"Esbirro": 40.0, "Corredor": 25.0, "Bruto": 150.0}[e.stats.display_name]
	assert_near(e.health.max_health, base * 1.24, 0.01, "en la oleada 5 la vida sube un 24 %")


func test_max_alive_cap() -> void:
	var main = await start_game()
	waves(main).start_wave(9)
	var most := 0
	for i in 1200:
		await wait_physics(1)
		most = maxi(most, alive_enemies().size())
	assert_true(most <= 25, "nunca hay más de 25 enemigos vivos (máximo %d)" % most)
	assert_true(most >= 20, "pero sí llegan a ser muchos (máximo %d)" % most)


func test_victory_after_wave_10() -> void:
	var main = await start_game()
	waves(main).start_wave(10)
	await clear_current_wave(main, 3000)
	await wait_physics(10)
	assert_true(game(main).state == game(main).State.VICTORY, "tras la oleada 10 se gana la partida")
	assert_true(main.get_node("EndScreen").visible, "se muestra la pantalla final")
