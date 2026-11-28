extends "res://tests/game_helpers.gd"


func test_xp_curve() -> void:
	var main = await start_game()
	assert_true(game(main).xp_to_next(1) == 40 and game(main).xp_to_next(2) == 60, "40 exp para el nivel 2, 60 para el 3")


func test_kill_gives_xp() -> void:
	var main = await start_game()
	await wait_physics(120)
	var e = alive_enemies()[0]
	e.take_damage(1000.0, Vector3.ZERO)
	await wait_physics(2)
	assert_true(game(main).xp == 10, "matar un esbirro da 10 de exp (hay %d)" % game(main).xp)


func test_level_up_pauses_and_offers_three() -> void:
	var main = await start_game()
	game(main).add_xp(40)
	await wait_physics(2)
	assert_true(game(main).level == 2, "sube a nivel 2")
	assert_true(tree.paused, "el juego se pausa para elegir mejora")
	var ui = main.get_node("LevelUp")
	assert_true(ui.visible, "se muestra la elección de mejora")
	var opts: Array = ui.options
	assert_true(opts.size() == 3, "se ofrecen 3 mejoras")
	assert_true(opts[0] != opts[1] and opts[1] != opts[2] and opts[0] != opts[2], "las 3 son distintas")


func test_level_up_ignores_immediate_clicks() -> void:
	var main = await start_game()
	game(main).add_xp(40)
	await wait_physics(2)
	var ui = main.get_node("LevelUp")
	ui.choose(1)  # un clic que venía del combo
	await wait_physics(2)
	assert_true(tree.paused and ui.visible, "un clic justo al abrir no elige ninguna mejora")
	await wait_physics(30)
	ui.choose(1)
	await wait_physics(2)
	assert_true(not tree.paused, "pasado un momento ya se puede elegir")


func test_choose_upgrade_applies_and_unpauses() -> void:
	var main = await start_game()
	game(main).add_xp(40)
	await wait_physics(30)
	var ui = main.get_node("LevelUp")
	var chosen: String = ui.options[0]
	ui.choose(0)
	await wait_physics(2)
	var combat = main.get_node("Player/Combat")
	assert_true(combat.upgrade_level(chosen) == 1, "la mejora elegida queda en nivel I")
	assert_true(not tree.paused and not ui.visible, "se reanuda el juego")


func test_keys_choose_upgrade() -> void:
	var main = await start_game()
	game(main).add_xp(40)
	await wait_physics(30)
	var chosen: String = main.get_node("LevelUp").options[1]
	press_key(KEY_2, true)
	press_key(KEY_2, false)
	await wait_physics(2)
	assert_true(main.get_node("Player/Combat").upgrade_level(chosen) == 1, "la tecla 2 elige la segunda mejora")


func test_multiple_level_ups_chain() -> void:
	var main = await start_game()
	game(main).add_xp(100)
	await wait_physics(2)
	assert_true(game(main).level == 3, "100 exp sube dos niveles")
	var ui = main.get_node("LevelUp")
	await wait_physics(30)
	ui.choose(0)
	await wait_physics(2)
	assert_true(tree.paused and ui.visible, "queda una segunda elección pendiente")
	await wait_physics(30)
	ui.choose(0)
	await wait_physics(2)
	assert_true(not tree.paused, "tras elegir las dos se reanuda")


func test_maxed_upgrades_not_offered() -> void:
	var levels := {}
	for id in UpgradeCatalog.IDS:
		levels[id] = 3
	levels["dano"] = 2
	levels["aura"] = 0
	var opts := UpgradeCatalog.random_choices(levels, 3)
	opts.sort()
	assert_true(opts == ["aura", "dano"], "solo se ofrecen mejoras sin completar (obtenido %s)" % [opts])
	for id in UpgradeCatalog.IDS:
		var info := UpgradeCatalog.info(id)
		assert_true(info.name != "" and info.levels.size() == 3, "la mejora %s tiene nombre y 3 niveles" % id)


func test_no_level_up_when_all_maxed() -> void:
	var main = await start_game()
	var combat = main.get_node("Player/Combat")
	for id in UpgradeCatalog.IDS:
		for i in 3:
			combat.apply_upgrade(id)
	game(main).add_xp(40)
	await wait_physics(2)
	assert_true(not tree.paused, "con todo al máximo, subir de nivel no pausa el juego")


func test_player_death_shows_defeat() -> void:
	var main = await start_game()
	main.get_node("Player").take_damage(1000)
	await wait_physics(5)
	assert_true(game(main).state == game(main).State.DEFEAT, "al morir se pierde la partida")
	assert_true(tree.paused and main.get_node("EndScreen").visible, "se pausa y se muestra la derrota")


func test_hud_shows_wave_health_and_level() -> void:
	var main = await start_game()
	await wait_physics(120)
	var hud = main.get_node("HUD")
	assert_true(hud.wave_text().contains("1/10"), "el HUD muestra la oleada 1/10 (%s)" % hud.wave_text())
	main.get_node("Player").take_damage(25)
	await wait_physics(2)
	assert_near(hud.health_ratio(), 0.75, 0.01, "la barra de vida refleja el daño")
	game(main).add_xp(10)
	await wait_physics(2)
	assert_near(hud.xp_ratio(), 10.0 / 40.0, 0.01, "la barra de experiencia refleja la exp")
