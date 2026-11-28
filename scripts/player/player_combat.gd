class_name PlayerCombat
extends Node
## Combate del caballero: vida, daño de la espada y efectos de las mejoras.

signal died
signal blocked(parried: bool)

## Fracción del daño frontal que absorbe la guardia.
@export var block_reduction: float = 0.7
## Si la guardia empezó hace menos de esto, el golpe se para por completo.
@export var parry_window: float = 0.2
## Medio ángulo cubierto por la guardia (grados).
@export var block_half_angle: float = 60.0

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


# Valores por nivel de las habilidades (índice = nivel − 1).
const WAVE_DAMAGE := [30.0, 45.0, 60.0]
const WAVE_WIDTH := [1.6, 2.4, 2.4]
const PULSE_RADIUS := [3.0, 3.5, 4.0]
const PULSE_DAMAGE := [20.0, 30.0, 40.0]
const AURA_RADIUS := [2.5, 3.0, 3.5]
const AURA_DPS := [8.0, 13.0, 18.0]
const LIFESTEAL := [0.05, 0.08, 0.12]
const ARMOR := [0.1, 0.2, 0.3]
const AURA_TICK := 0.25

var _aura_timer := 0.0
var _aura_visual: MeshInstance3D


func _ready() -> void:
	_base_max_health = health.max_health
	health.died.connect(func(): died.emit())
	player.attack_hit.connect(_on_attack_hit)
	player.roll_finished.connect(_on_roll_finished)


func _physics_process(delta: float) -> void:
	var lvl := upgrade_level("aura")
	if lvl == 0:
		return
	if _aura_visual:
		_aura_visual.global_position = player.global_position + Vector3.UP * 0.05
	_aura_timer += delta
	while _aura_timer >= AURA_TICK:
		_aura_timer -= AURA_TICK
		for e in enemies_in_radius(player.global_position, AURA_RADIUS[lvl - 1]):
			e.take_damage(AURA_DPS[lvl - 1] * AURA_TICK, Vector3.ZERO, false)


func is_dead() -> bool:
	return health.is_dead()


func take_damage(amount: float, from: Vector3 = Vector3.INF) -> String:
	if player.is_invulnerable() or health.is_dead():
		return "ignored"
	var result := "hit"
	var damage := amount
	if player.is_blocking() and from != Vector3.INF and _faces(from):
		if player.block_time <= parry_window:
			blocked.emit(true)
			_block_flash(true)
			player.model.play_block_hit()
			return "parried"
		damage *= 1.0 - block_reduction
		result = "blocked"
		blocked.emit(false)
		_block_flash(false)
	var armor := upgrade_level("armadura")
	if armor > 0:
		damage *= 1.0 - ARMOR[armor - 1]
	if not health.take_damage(damage):
		return "ignored"
	if result == "blocked":
		player.model.play_block_hit()
	elif not health.is_dead():
		player.model.play_hit()
	return result


func _faces(from: Vector3) -> bool:
	var to_source := from - player.global_position
	to_source.y = 0.0
	if to_source.length() < 0.01:
		return true
	var forward: Vector3 = -player.model.global_basis.z
	forward.y = 0.0
	return forward.normalized().dot(to_source.normalized()) >= cos(deg_to_rad(block_half_angle))


func _block_flash(perfect: bool) -> void:
	var at := player.global_position - player.model.global_basis.z * 0.6 + Vector3.UP * 1.2
	var spark := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.35 if perfect else 0.2
	mesh.height = mesh.radius * 2.0
	spark.mesh = mesh
	spark.material_override = AbilityEffects.glow_material(0.9)
	player.get_parent().add_child(spark)
	spark.global_position = at
	var tween := spark.create_tween()
	tween.set_parallel(true)
	tween.tween_property(spark, "scale", Vector3.ONE * (2.5 if perfect else 1.6), 0.2)
	tween.tween_property(spark.material_override, "albedo_color:a", 0.0, 0.25)
	tween.chain().tween_callback(spark.queue_free)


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


## Enemigos vivos cuyo centro está a menos de `radius` (en horizontal) de `center`.
func enemies_in_radius(center: Vector3, radius: float) -> Array[Enemy]:
	var out: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Enemy
		if e and e.state != Enemy.State.DEAD:
			var d := Vector2(e.global_position.x - center.x, e.global_position.z - center.z).length()
			if d <= radius + e.stats.size * 0.4:
				out.append(e)
	return out


## Valores actuales de todos los efectos (para comprobar que cada mejora cambia algo).
func effect_snapshot() -> Dictionary:
	var w := upgrade_level("onda_luz")
	var p := upgrade_level("voltereta_sagrada")
	var a := upgrade_level("aura")
	var r := upgrade_level("robo_vida")
	return {
		"max_health": health.max_health, "damage": damage_multiplier,
		"speed": player.speed_multiplier, "roll_cooldown": player.roll_cooldown_multiplier,
		"wave_damage": WAVE_DAMAGE[w - 1] if w > 0 else 0.0,
		"wave_width": WAVE_WIDTH[w - 1] if w > 0 else 0.0, "wave_hits": _wave_hits(),
		"pulse": [PULSE_RADIUS[p - 1], PULSE_DAMAGE[p - 1]] if p > 0 else [],
		"aura": [AURA_RADIUS[a - 1], AURA_DPS[a - 1]] if a > 0 else [],
		"lifesteal": LIFESTEAL[r - 1] if r > 0 else 0.0,
		"armor": ARMOR[upgrade_level("armadura") - 1] if upgrade_level("armadura") > 0 else 0.0,
	}


func _wave_hits() -> Array:
	var w := upgrade_level("onda_luz")
	if w == 0:
		return []
	return [2, 3] if w >= 3 else [3]


func _on_attack_hit(index: int) -> void:
	var damage := combo_damage[clampi(index, 1, 3) - 1] * damage_multiplier
	var forward: Vector3 = -player.model.global_basis.z
	var dealt := 0.0
	for e in enemies_in_front():
		e.take_damage(damage, forward * knockback_force)
		dealt += damage
	var steal := upgrade_level("robo_vida")
	if steal > 0 and dealt > 0.0:
		health.heal(dealt * LIFESTEAL[steal - 1])
	var w := upgrade_level("onda_luz")
	if w > 0 and index in _wave_hits():
		var wave := LightWave.new()
		wave.width = WAVE_WIDTH[w - 1]
		player.get_parent().add_child(wave)
		wave.setup(player.global_position + forward * 0.5, forward, WAVE_DAMAGE[w - 1] * damage_multiplier, WAVE_WIDTH[w - 1])


func _on_roll_finished() -> void:
	var lvl := upgrade_level("voltereta_sagrada")
	if lvl == 0:
		return
	var center := player.global_position
	var radius: float = PULSE_RADIUS[lvl - 1]
	for e in enemies_in_radius(center, radius):
		var away := e.global_position - center
		away.y = 0.0
		e.take_damage(PULSE_DAMAGE[lvl - 1], away.normalized() * 8.0)
	AbilityEffects.pulse(player.get_parent(), center, radius)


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
	var aura := upgrade_level("aura")
	if aura > 0:
		if _aura_visual == null:
			_aura_visual = AbilityEffects.disc(1.0, 0.12)
			_aura_visual.name = "AuraVisual"
			add_child(_aura_visual)
			_aura_visual.top_level = true
		_aura_visual.scale = Vector3(AURA_RADIUS[aura - 1], 1, AURA_RADIUS[aura - 1])
