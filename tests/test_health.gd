extends "res://tests/test_case.gd"


func _health(max_hp: float = 100.0, hurt_inv: float = 0.0) -> Node:
	var h = load("res://scripts/combat/health.gd").new()
	h.max_health = max_hp
	h.hurt_invulnerability = hurt_inv
	tree.root.add_child(h)
	_spawned.append(h)
	return h


func test_damage_and_death_once() -> void:
	var h = _health(50)
	var deaths := [0]
	h.died.connect(func(): deaths[0] += 1)
	assert_true(h.take_damage(20), "el daño se aplica")
	assert_near(h.current, 30, 0.001, "vida tras 20 de daño")
	h.take_damage(100)
	h.take_damage(10)
	assert_near(h.current, 0, 0.001, "la vida no baja de 0")
	assert_true(h.is_dead() and deaths[0] == 1, "muere una sola vez (muertes %d)" % deaths[0])


func test_heal_clamps() -> void:
	var h = _health(100)
	h.take_damage(30)
	h.heal(50)
	assert_near(h.current, 100, 0.001, "curar no supera la vida máxima")


func test_hurt_invulnerability() -> void:
	var h = _health(100, 0.5)
	h.take_damage(10)
	assert_true(not h.take_damage(10), "durante 0,5 s tras un golpe no recibe más daño")
	await wait_physics(35)
	assert_true(h.take_damage(10), "pasada la invulnerabilidad vuelve a recibir daño")
	assert_near(h.current, 80, 0.001, "vida final")


func test_raise_max_health_heals_difference() -> void:
	var h = _health(100)
	h.take_damage(50)
	h.set_max_health(120, true)
	assert_near(h.max_health, 120, 0.001, "nueva vida máxima")
	assert_near(h.current, 70, 0.001, "cura la diferencia")
