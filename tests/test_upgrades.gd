extends "res://tests/combat_helpers.gd"

const LANE := Vector3(12, 0, 20)


func _combat(p: Node) -> Node:
	return p.get_node("Combat")


func _still_enemy(kind: String, pos: Vector3) -> CharacterBody3D:
	for pl in tree.get_nodes_in_group("player"):
		draw_now(pl)
	var e := spawn_enemy(kind, pos)
	e.set_physics_process(false)
	return e


func test_vida_raises_and_heals() -> void:
	var p := await setup_player(LANE)
	p.take_damage(30)
	_combat(p).apply_upgrade("vida")
	assert_near(_combat(p).health.max_health, 120, 0.01, "Vida I: 120 de vida máxima")
	assert_near(player_health(p), 90, 0.01, "y cura 20")


func test_dano_multiplies_sword() -> void:
	var p := await setup_player(LANE)
	_combat(p).apply_upgrade("dano")
	var e := _still_enemy("bruto", LANE + Vector3(0, 0, -1.3))
	click()
	await wait_physics(24)
	assert_near(e.health.current, 150 - 23, 0.01, "Daño I: el primer golpe hace 23")


func test_velocidad_speeds_up() -> void:
	var p := await setup_player(LANE)
	_combat(p).apply_upgrade("velocidad")
	press_key(KEY_W, true)
	await wait_physics(30)
	var a := p.global_position
	await wait_physics(60)
	var d := flat_distance(a, p.global_position)
	press_key(KEY_W, false)
	assert_near(d, 4.95, 0.3, "Velocidad I: camina a 4,95 m/s")


func test_voltereta_rapida_shortens_cooldown() -> void:
	var p := await setup_player(LANE)
	_combat(p).apply_upgrade("voltereta_rapida")
	await hold([KEY_CTRL], 2)
	await wait_physics(36 + 40)  # 0,67 s después de terminar: con 0,8 s seguiría en recarga
	await hold([KEY_CTRL], 2)
	assert_true(p.state == p.State.ROLL, "Voltereta rápida I: recarga de 0,6 s")


func test_robo_vida_heals_on_hit() -> void:
	var p := await setup_player(LANE)
	_combat(p).apply_upgrade("robo_vida")
	p.take_damage(50)
	_still_enemy("bruto", LANE + Vector3(0, 0, -1.3))
	click()
	await wait_physics(24)
	assert_near(player_health(p), 51, 0.01, "Robo de vida I: cura el 5 % de 20")


func test_onda_luz_on_third_hit() -> void:
	var p := await setup_player(LANE)
	_combat(p).apply_upgrade("onda_luz")
	var far := _still_enemy("bruto", LANE + Vector3(0, 0, -6.5))
	for f in 200:
		if f in [0, 15, 30]:
			click()
		await wait_physics(1)
	assert_near(far.health.current, 150 - 30, 0.01, "Onda de luz I: la onda del 3.er golpe hace 30 a 6,5 m")


func test_onda_luz_level3_also_second_hit() -> void:
	var p := await setup_player(LANE)
	for i in 3:
		_combat(p).apply_upgrade("onda_luz")
	var far := _still_enemy("jefe", LANE + Vector3(0, 0, -7.5))
	for f in 200:
		if f in [0, 15]:
			click()
		await wait_physics(1)
	assert_near(far.health.current, 1200 - 60, 0.01, "Onda de luz III: el 2.º golpe también lanza la onda (60)")


func test_voltereta_sagrada_pulse() -> void:
	var p := await setup_player(LANE)
	_combat(p).apply_upgrade("voltereta_sagrada")
	var near := _still_enemy("bruto", LANE + Vector3(0, 0, -6.5))  # a ~2 m del final de la voltereta
	var far := _still_enemy("bruto", LANE + Vector3(4.5, 0, -4.5))  # a ~4,5 m
	await hold([KEY_CTRL], 2)
	await wait_physics(45)
	assert_near(near.health.current, 150 - 20, 0.01, "Voltereta sagrada I: 20 de daño en 3 m")
	assert_near(far.health.current, 150, 0.01, "fuera del radio no daña")


func test_aura_damages_nearby_over_time() -> void:
	var p := await setup_player(LANE)
	_combat(p).apply_upgrade("aura")
	var near := _still_enemy("bruto", LANE + Vector3(2, 0, 0))
	var far := _still_enemy("bruto", LANE + Vector3(4, 0, 0))
	await wait_physics(60)
	assert_near(150 - near.health.current, 8, 2.1, "Aura I: unos 8 de daño por segundo a 2 m")
	assert_near(far.health.current, 150, 0.01, "a 4 m el aura no llega")
	assert_true(_combat(p).get_node_or_null("AuraVisual") != null, "el aura se ve alrededor del caballero")


func test_every_upgrade_level_changes_something() -> void:
	var p := await setup_player(LANE)
	var c := _combat(p)
	for id in UpgradeCatalog.IDS:
		for lvl in 3:
			var before: Dictionary = c.effect_snapshot()
			c.apply_upgrade(id)
			assert_true(c.effect_snapshot() != before, "%s nivel %d cambia algún efecto" % [id, lvl + 1])
