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
	v.draw_sword()
	await wait_physics(40)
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
	v.draw_sword()
	await wait_physics(40)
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


func _sword_parent_bone(v) -> String:
	var parent = v.get_sword_mesh().get_parent()
	return parent.bone_name if parent is BoneAttachment3D else ""


func test_sword_starts_sheathed() -> void:
	var v = await _visual()
	if v == null:
		return
	assert_true(not v.is_sword_drawn(), "la espada empieza envainada")
	assert_true(_sword_parent_bone(v) == "hips", "colgada de la cadera (%s)" % _sword_parent_bone(v))
	var light: OmniLight3D = v.find_children("SwordLight", "OmniLight3D", true, false)[0]
	assert_true(light.light_energy < 0.01, "envainada no brilla")


func test_draw_and_sheathe() -> void:
	var v = await _visual()
	if v == null:
		return
	v.draw_sword()
	await wait_physics(30)
	assert_true(v.is_sword_drawn() and _sword_parent_bone(v) == "sword", "desenvainada va en la mano")
	assert_near(v.get_armed_amount(), 1.0, 0.01, "y se lleva como espada desenvainada al andar")
	v.sheathe_sword()
	await wait_physics(45)
	assert_true(not v.is_sword_drawn() and _sword_parent_bone(v) == "hips", "al envainar vuelve a la cadera")
	assert_near(v.get_armed_amount(), 0.0, 0.01, "y los brazos van libres")


func test_attack_draw_draws_sword() -> void:
	var v = await _visual()
	if v == null:
		return
	v.play_attack_draw()
	await wait_physics(3)
	assert_true(v.get_current_state() == &"attack_draw", "el primer golpe desenvaina (%s)" % v.get_current_state())
	await wait_physics(12)
	assert_true(v.is_sword_drawn(), "antes del impacto la espada ya está en la mano")


## Recorrido de la mitad de la hoja durante un espadazo, en espacio del modelo.
func _blade_path(anim: String) -> Array:
	var k: Node3D = spawn("res://assets/models/knight/knight.glb")
	var ap: AnimationPlayer = k.find_children("*", "AnimationPlayer", true, false)[0]
	var sk: Skeleton3D = k.find_children("*", "Skeleton3D", true, false)[0]
	var bi := sk.find_bone("sword")
	var out := []
	for i in 16:
		ap.play(anim)
		ap.seek(0.5 * i / 15.0, true)
		ap.pause()
		await wait_physics(1)
		var pose := sk.get_bone_global_pose(bi)
		out.append([pose.origin + pose.basis.y.normalized() * 0.5, pose.basis.y.normalized()])
	return out


func test_attacks_swing_in_arcs() -> void:
	for anim in ["attack_draw", "attack_1", "attack_2", "attack_3"]:
		var path = await _blade_path(anim)
		var reach := 0.0
		for a in path:
			for b in path:
				reach = maxf(reach, a[0].distance_to(b[0]))
		assert_true(reach > 1.0, "%s: el golpe recorre un arco amplio (%.2f m)" % [anim, reach])
		# curvatura: en el tramo del golpe (0,1–0,3 s) la hoja se aparta de la recta
		var p0: Vector3 = path[3][0]
		var p1: Vector3 = path[9][0]
		var bend := 0.0
		for i in range(3, 10):
			var q: Vector3 = path[i][0]
			var t := clampf((q - p0).dot(p1 - p0) / maxf((p1 - p0).length_squared(), 0.0001), 0.0, 1.0)
			bend = maxf(bend, q.distance_to(p0.lerp(p1, t)))
		assert_true(bend > 0.12, "%s: la trayectoria es curva, no recta (%.2f m)" % [anim, bend])
		var turn := rad_to_deg((path[3][1] as Vector3).angle_to(path[9][1]))
		assert_true(turn > 70.0, "%s: la muñeca y el brazo giran la hoja durante el golpe (%.0f°)" % [anim, turn])
		# en el impacto (0,2 s) la mano está delante del caballero y la hoja apunta al frente
		var hit_hand := await _hand_at(anim, 0.2)
		assert_true(hit_hand[0].z < -0.25, "%s: en el impacto la mano está delante del cuerpo (z=%.2f)" % [anim, hit_hand[0].z])
		assert_true(hit_hand[1].z < 0.0, "%s: en el impacto la hoja apunta hacia delante (%s)" % [anim, hit_hand[1]])


func _hand_at(anim: String, t: float) -> Array:
	var k: Node3D = spawn("res://assets/models/knight/knight.glb")
	var ap: AnimationPlayer = k.find_children("*", "AnimationPlayer", true, false)[0]
	var sk: Skeleton3D = k.find_children("*", "Skeleton3D", true, false)[0]
	ap.play(anim)
	ap.seek(t, true)
	ap.pause()
	await wait_physics(1)
	var pose := sk.get_bone_global_pose(sk.find_bone("sword"))
	return [pose.origin, pose.basis.y.normalized()]
