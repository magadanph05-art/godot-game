extends "res://tests/test_case.gd"


func test_arena_loads() -> void:
	var arena := spawn("res://scenes/test/test_arena.tscn")
	await wait_physics(5)
	assert_true(arena.get_node_or_null("Spawn") is Marker3D, "la arena debe tener un Marker3D 'Spawn'")
