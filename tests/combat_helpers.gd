extends "res://tests/player_helpers.gd"
## Utilidades para pruebas de combate: crear enemigos junto al jugador.

const ENEMY := "res://scenes/enemies/enemy.tscn"


func spawn_enemy(kind: String, pos: Vector3) -> CharacterBody3D:
	var e = load(ENEMY).instantiate()
	e.setup(EnemyStats.preset(kind))
	tree.root.add_child(e)
	_spawned.append(e)
	e.global_position = pos
	return e


func player_health(p: Node) -> float:
	return p.get_node("Combat").health.current
