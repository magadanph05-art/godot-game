extends "res://tests/test_case.gd"
## Utilidades comunes para las pruebas del jugador en la arena de pruebas.

const ARENA := "res://scenes/test/test_arena.tscn"
const PLAYER := "res://scenes/player/player.tscn"


func setup_player(pos: Vector3 = Vector3.ZERO) -> CharacterBody3D:
	spawn(ARENA)
	var p: CharacterBody3D = spawn(PLAYER)
	p.global_position = pos
	await wait_physics(10)
	return p


## Empieza con la espada desenvainada (sin la espera de desenvainar).
func draw_now(p: Node) -> void:
	p.get_node("Model").set_sword_drawn_now(true)


func hold(keys: Array, frames: int) -> void:
	for k in keys:
		press_key(k, true)
	await wait_physics(frames)
	for k in keys:
		press_key(k, false)


func flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func mouse_motion(rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = rel
	Input.parse_input_event(e)
	Input.flush_buffered_events()
