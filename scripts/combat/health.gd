class_name Health
extends Node
## Vida de un personaje: daño, curación, muerte e invulnerabilidad breve tras recibir un golpe.

signal changed(current: float, maximum: float)
signal damaged(amount: float)
signal died

@export var max_health: float = 100.0
## Segundos sin recibir daño después de cada golpe (0 = ninguno).
@export var hurt_invulnerability: float = 0.0

var current: float = 0.0
var _inv_left: float = 0.0
var _dead := false


func _ready() -> void:
	current = max_health


func _physics_process(delta: float) -> void:
	_inv_left = maxf(_inv_left - delta, 0.0)


func is_dead() -> bool:
	return _dead


## Devuelve true si el daño se aplicó.
func take_damage(amount: float) -> bool:
	if _dead or amount <= 0.0 or _inv_left > 0.0:
		return false
	current = maxf(current - amount, 0.0)
	_inv_left = hurt_invulnerability
	damaged.emit(amount)
	changed.emit(current, max_health)
	if current <= 0.0:
		_dead = true
		died.emit()
	return true


func heal(amount: float) -> void:
	if _dead or amount <= 0.0:
		return
	current = minf(current + amount, max_health)
	changed.emit(current, max_health)


func set_max_health(value: float, heal_difference: bool = false) -> void:
	var diff := value - max_health
	max_health = value
	if heal_difference and diff > 0.0:
		current += diff
	current = minf(current, max_health)
	changed.emit(current, max_health)
