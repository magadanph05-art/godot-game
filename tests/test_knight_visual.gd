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


func _blade_dir(v: Node) -> Vector3:
	var att: Node3D = v.find_children("SwordAttachment", "BoneAttachment3D", true, false)[0]
	return (att.get_node("SwordLight").global_position - att.global_position).normalized()


func _avg_blade(v: Node, frames: int) -> Vector3:
	var sum := Vector3.ZERO
	for i in frames:
		await wait_physics(1)
		sum += _blade_dir(v)
	return sum / frames


func test_sword_carried_low_and_back_when_moving() -> void:
	var v = await _visual()
	if v == null:
		return
	for speed in [4.5, 7.5]:
		v.set_locomotion(speed, true)
		await wait_physics(20)
		var d: Vector3 = await _avg_blade(v, 40)
		assert_true(d.y < -0.5, "a %.1f m/s la hoja apunta hacia abajo (y=%.2f)" % [speed, d.y])
		assert_true(d.z > 0.15, "a %.1f m/s la hoja va hacia atrás, no como una lanza (z=%.2f)" % [speed, d.z])


func test_sword_lowered_at_rest() -> void:
	var v = await _visual()
	if v == null:
		return
	v.set_locomotion(0.0, true)
	var d: Vector3 = await _avg_blade(v, 30)
	assert_true(d.y < -0.6, "en reposo la espada descansa baja (y=%.2f)" % d.y)


func test_block_steps_match_direction() -> void:
	var v = await _visual()
	if v == null:
		return
	v.set_blocking(true)
	for case in [[Vector2(0, 1), "adelante"], [Vector2(0, -1), "atrás"], [Vector2(1, 0), "derecha"], [Vector2(-1, 0), "izquierda"]]:
		v.set_block_motion(case[0], 1.8)
		await wait_physics(10)
		var bp: Vector2 = v.get_block_blend_position()
		assert_true(bp.normalized().dot(case[0]) > 0.9, "en guardia, moverse a la %s usa los pasos de esa dirección (%s)" % [case[1], bp])
		assert_near(v.get_block_time_scale(), 1.0, 0.35, "y a su ritmo natural (%s)" % case[1])
	v.set_block_motion(Vector2.ZERO, 0.0)
	await wait_physics(10)
	assert_true(v.get_block_blend_position().length() < 0.05, "quieto en guardia no da pasos")
