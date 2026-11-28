class_name WaveManager
extends Node
## Hace aparecer las 10 oleadas de enemigos y avisa cuando se superan.

signal wave_started(number: int)
signal wave_cleared(number: int)
signal all_waves_cleared
signal enemy_killed(enemy: Enemy)

const ENEMY_SCENE := preload("res://scenes/enemies/enemy.tscn")

## Composición de cada oleada (tipo → cantidad).
const WAVES := [
	{"esbirro": 5},
	{"esbirro": 8},
	{"esbirro": 6, "corredor": 4},
	{"esbirro": 10, "corredor": 4},
	{"esbirro": 8, "corredor": 4, "bruto": 1},
	{"esbirro": 10, "corredor": 6, "bruto": 2},
	{"esbirro": 12, "corredor": 8, "bruto": 2},
	{"esbirro": 14, "corredor": 8, "bruto": 3},
	{"esbirro": 16, "corredor": 10, "bruto": 4},
	{"esbirro": 8, "corredor": 4, "jefe": 1},
]

@export var auto_start: bool = true
@export var first_wave_delay: float = 1.5
@export var break_time: float = 3.0
@export var spawn_interval: float = 0.5
@export var max_alive: int = 25
@export var arena_radius: float = 18.0
@export var min_player_distance: float = 8.0
## Aumento de vida de los enemigos por oleada (0,06 = +6 %).
@export var health_growth: float = 0.06

var current_wave: int = 0
var alive: int = 0
var _pending: Array[String] = []
var _spawn_timer: float = 0.0
var _break_timer: float = -1.0
var _cleared_upto: int = 0
var _active := false


func _ready() -> void:
	if auto_start:
		_break_timer = first_wave_delay


func start_wave(number: int) -> void:
	current_wave = number
	_pending.clear()
	var comp: Dictionary = WAVES[number - 1]
	for kind in comp:
		if kind == "jefe":
			continue
		for i in comp[kind]:
			_pending.append(kind)
	_pending.shuffle()
	if comp.has("jefe"):
		_pending.insert(mini(2, _pending.size()), "jefe")
	_spawn_timer = 0.0
	_break_timer = -1.0
	_active = true
	wave_started.emit(number)


func is_wave_cleared(number: int) -> bool:
	return _cleared_upto >= number


func remaining_in_wave() -> int:
	return _pending.size() + alive


func pick_spawn_point() -> Vector3:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var best := Vector3.ZERO
	for attempt in 20:
		var angle := randf() * TAU
		var r := arena_radius * randf_range(0.75, 1.0)
		best = Vector3(cos(angle) * r, 0.0, sin(angle) * r)
		if player == null or Vector2(best.x - player.global_position.x, best.z - player.global_position.z).length() >= min_player_distance:
			return best
	if player:  # último recurso: el lado opuesto al jugador
		var away := -Vector3(player.global_position.x, 0, player.global_position.z).normalized()
		best = away * arena_radius * 0.9
	return best


func _physics_process(delta: float) -> void:
	if _break_timer >= 0.0:
		_break_timer -= delta
		if _break_timer < 0.0 and current_wave < WAVES.size():
			start_wave(current_wave + 1)
		return
	if not _active:
		return
	_spawn_timer -= delta
	if _spawn_timer <= 0.0 and not _pending.is_empty() and alive < max_alive:
		_spawn(_pending.pop_front())
		_spawn_timer = spawn_interval
	if _pending.is_empty() and alive == 0:
		_active = false
		_cleared_upto = current_wave
		wave_cleared.emit(current_wave)
		if current_wave >= WAVES.size():
			all_waves_cleared.emit()
		else:
			_break_timer = break_time


func _spawn(kind: String) -> void:
	var e: Enemy = ENEMY_SCENE.instantiate()
	e.setup(EnemyStats.preset(kind))
	var parent: Node = owner.get_node_or_null("Enemies") if owner else null
	(parent if parent else get_parent()).add_child(e)
	e.global_position = pick_spawn_point()
	e.set_health_multiplier(1.0 + health_growth * (current_wave - 1))
	alive += 1
	e.died.connect(_on_enemy_died)


func _on_enemy_died(e: Enemy) -> void:
	alive -= 1
	enemy_killed.emit(e)
