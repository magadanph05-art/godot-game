extends "res://tests/test_case.gd"
## Utilidades para probar la partida completa (scenes/main.tscn).

const MAIN := "res://scenes/main.tscn"


func start_game() -> Node:
	var main := spawn(MAIN)
	await wait_physics(2)
	return main


func game(main: Node) -> Node:
	return main.get_node("Game")


func waves(main: Node) -> Node:
	return main.get_node("Game/WaveManager")


func alive_enemies() -> Array:
	return tree.get_nodes_in_group("enemies").filter(func(e): return e.state != e.State.DEAD)


func kill_all() -> void:
	for e in alive_enemies():
		e.take_damage(100000.0, Vector3.ZERO)


## Mata enemigos hasta que la oleada actual termine (también los que aún no han aparecido).
func clear_current_wave(main: Node, max_frames: int = 1200) -> void:
	var wm := waves(main)
	for i in 300:
		if wm.current_wave > 0:
			break
		await wait_physics(1)
	var n: int = wm.current_wave
	for i in max_frames:
		if game(main).state == game(main).State.LEVEL_UP:
			main.get_node("LevelUp").choose(0)  # elegir mejora para que siga la partida
		kill_all()
		await wait_physics(1)
		if wm.is_wave_cleared(n):
			return


func cleanup() -> void:
	tree.paused = false
	super.cleanup()
