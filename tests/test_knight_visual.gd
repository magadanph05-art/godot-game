extends "res://tests/test_case.gd"

const VISUAL := "res://scenes/player/knight_visual.tscn"


func _visual() -> Node:
	assert_true(ResourceLoader.exists(VISUAL), "debe existir " + VISUAL)
	if not ResourceLoader.exists(VISUAL):
		return null
	var v := spawn(VISUAL)
	await wait_physics(3)
	return v


func test_locomotion_states() -> void:
	var v = await _visual()
	if v == null:
		return
	v.set_locomotion(0.0, true)
	await wait_physics(5)
	assert_true(v.get_current_state() == &"locomotion", "quieto en el suelo → locomotion (es %s)" % v.get_current_state())
	v.set_locomotion(0.0, false)
	await wait_physics(5)
	assert_true(v.get_current_state() == &"air", "sin suelo → air (es %s)" % v.get_current_state())


func test_roll_returns() -> void:
	var v = await _visual()
	if v == null:
		return
	v.play_roll()
	await wait_physics(3)
	assert_true(v.get_current_state() == &"roll", "play_roll → roll (es %s)" % v.get_current_state())
	await wait_physics(42)
	assert_true(v.get_current_state() == &"locomotion", "tras 0,7 s vuelve a locomotion (es %s)" % v.get_current_state())


func test_attack_index() -> void:
	var v = await _visual()
	if v == null:
		return
	v.play_attack(2)
	await wait_physics(3)
	assert_true(v.get_current_state() == &"attack_2", "play_attack(2) → attack_2 (es %s)" % v.get_current_state())
	v.play_attack(3)
	await wait_physics(10)  # el cambio espera a que termine el fundido (blend_time = 0,1 s)
	assert_true(v.get_current_state() == &"attack_3", "play_attack(3) → attack_3 (es %s)" % v.get_current_state())


func test_jump_then_land() -> void:
	var v = await _visual()
	if v == null:
		return
	v.play_jump()
	await wait_physics(3)
	assert_true(v.get_current_state() == &"jump_start", "play_jump → jump_start (es %s)" % v.get_current_state())
	await wait_physics(20)
	assert_true(v.get_current_state() == &"air", "jump_start → air (es %s)" % v.get_current_state())
	v.play_land()
	await wait_physics(30)
	assert_true(v.get_current_state() == &"locomotion", "land → locomotion (es %s)" % v.get_current_state())
