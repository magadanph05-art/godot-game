extends "res://tests/game_helpers.gd"


func test_main_runs() -> void:
	var main := spawn("res://scenes/main.tscn")
	await wait_physics(120)
	var p: CharacterBody3D = main.get_node("Player")
	assert_true(p is Player, "la escena principal usa el caballero (Player)")
	assert_true(p.is_on_floor(), "el jugador está en el suelo")
	assert_true(p.global_position.y > -0.05, "el jugador no atraviesa el suelo")


func test_arena_is_enclosed() -> void:
	var main := spawn("res://scenes/main.tscn")
	await wait_physics(2)
	assert_true(main.get_node("Arena").find_children("Wall*", "StaticBody3D", true, false).size() >= 20, "la arena tiene muro perimetral")
	var p: CharacterBody3D = main.get_node("Player")
	p.get_node("CameraPivot").rotation.y = -PI / 2  # hacia +X
	press_key(KEY_W, true)
	press_key(KEY_SHIFT, true)
	await wait_physics(300)
	press_key(KEY_W, false)
	press_key(KEY_SHIFT, false)
	assert_true(Vector2(p.global_position.x, p.global_position.z).length() < 20.0, "el muro no deja salir de la arena")


func test_sword_has_glow_light() -> void:
	var v := spawn("res://scenes/player/knight_visual.tscn")
	await wait_physics(2)
	var attachments := v.find_children("*", "BoneAttachment3D", true, false)
	var light: OmniLight3D = null
	for a in attachments:
		if a.bone_name == "sword":
			for c in a.get_children():
				if c is OmniLight3D:
					light = c
	assert_true(light != null, "la espada lleva una OmniLight3D en un BoneAttachment3D del hueso 'sword'")
	if light:
		assert_true(light.light_energy <= 0.6 and light.omni_range <= 2.0, "la luz de la espada es débil")
