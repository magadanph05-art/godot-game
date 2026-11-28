class_name PlayerCombat
extends Node
## Combate del caballero: vida, daño de la espada y efectos de las mejoras.

signal died

## Daño de cada golpe del combo.
@export var combo_damage: PackedFloat32Array = [20.0, 20.0, 35.0]
@export var knockback_force: float = 6.0
## Caja de impacto delante del caballero: ancho, alto, alcance (m).
@export var hit_box: Vector3 = Vector3(1.8, 1.8, 1.6)

## Multiplicador de daño de espada (lo modifican las mejoras).
var damage_multiplier: float = 1.0
## Nivel de cada mejora (id → 1..3).
var levels: Dictionary = {}
var _base_max_health: float

@onready var player: Player = get_parent()
@onready var health: Health = $Health


func _ready() -> void:
	_base_max_health = health.max_health
	health.died.connect(func(): died.emit())
	player.attack_hit.connect(_on_attack_hit)


func is_dead() -> bool:
	return health.is_dead()


func take_damage(amount: float) -> void:
	if player.is_invulnerable():
		return
	health.take_damage(amount)


## Enemigos dentro de una caja delante del caballero (consulta de física, capa de enemigos).
func enemies_in_front(box: Vector3 = hit_box) -> Array[Enemy]:
	var model: Node3D = player.model
	var shape := BoxShape3D.new()
	shape.size = box
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.collision_mask = 4
	var xf := model.global_transform.orthonormalized()
	params.transform = Transform3D(xf.basis, xf.origin + Vector3.UP * box.y * 0.5 - xf.basis.z * box.z * 0.5)
	var out: Array[Enemy] = []
	for hit in player.get_world_3d().direct_space_state.intersect_shape(params, 64):
		var e := hit.collider as Enemy
		if e and not out.has(e) and e.state != Enemy.State.DEAD:
			out.append(e)
	return out


func _on_attack_hit(index: int) -> void:
	var damage := combo_damage[clampi(index, 1, 3) - 1] * damage_multiplier
	var forward: Vector3 = -player.model.global_basis.z
	for e in enemies_in_front():
		e.take_damage(damage, forward * knockback_force)


func upgrade_level(id: String) -> int:
	return int(levels.get(id, 0))


func apply_upgrade(id: String) -> void:
	levels[id] = mini(upgrade_level(id) + 1, UpgradeCatalog.MAX_LEVEL)
	_apply_stats()


func _apply_stats() -> void:
	health.set_max_health(_base_max_health * (1.0 + 0.2 * upgrade_level("vida")), true)
	damage_multiplier = 1.0 + 0.15 * upgrade_level("dano")
	player.speed_multiplier = 1.0 + 0.1 * upgrade_level("velocidad")
	player.roll_cooldown_multiplier = pow(0.75, upgrade_level("voltereta_rapida"))
