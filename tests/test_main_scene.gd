extends "res://tests/test_case.gd"


func test_main_runs() -> void:
	var main := spawn("res://scenes/main.tscn")
	await wait_physics(120)
	var p: CharacterBody3D = main.get_node("Player")
	assert_true(p is Player, "la escena principal usa el caballero (Player)")
	assert_true(p.is_on_floor(), "el jugador está en el suelo")
	assert_true(p.global_position.y > -0.05, "el jugador no atraviesa el suelo")


func test_main_has_slope_and_walls() -> void:
	var main := spawn("res://scenes/main.tscn")
	assert_true(main.get_node_or_null("Ramp") is StaticBody3D, "la escena principal tiene una rampa")
	assert_true(main.find_children("Wall*", "StaticBody3D", true, false).size() >= 2, "la escena principal tiene paredes")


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
