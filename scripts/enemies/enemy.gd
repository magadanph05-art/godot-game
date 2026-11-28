class_name Enemy
extends CharacterBody3D
## Sombra corrupta: persigue al jugador, avisa antes de atacar (se enciende en rojo) y golpea.

signal died(enemy: Enemy)

enum State { CHASE, WINDUP, RECOVER, STAGGER, DEAD }

@export var stats: EnemyStats

var state: State = State.CHASE
var health: Health
var _target: Node3D
var _state_time := 0.0
var _knockback := Vector3.ZERO
# Rodeo de obstáculos: dirección lateral a seguir y tiempo restante.
var _detour := Vector3.ZERO
var _detour_left := 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _body_material: StandardMaterial3D
var _visual: Node3D
## Duración del aturdimiento tras una parada perfecta (s).
var stagger_time: float = 1.0


func setup(enemy_stats: EnemyStats) -> void:
	stats = enemy_stats


func _ready() -> void:
	if stats == null:
		stats = EnemyStats.preset("esbirro")
	add_to_group("enemies")
	collision_layer = 4  # enemies
	collision_mask = 1 | 2 | 4  # mundo, jugador y otros enemigos
	health = Health.new()
	health.name = "Health"
	health.max_health = stats.max_health
	add_child(health)
	health.died.connect(_on_died)
	_build_body()


## Multiplica la vida máxima (dificultad de la oleada).
func set_health_multiplier(multiplier: float) -> void:
	health.set_max_health(stats.max_health * multiplier)
	health.current = health.max_health


func take_damage(amount: float, knockback: Vector3, flash: bool = true) -> void:
	if state == State.DEAD:
		return
	if health.take_damage(amount):
		_knockback += knockback / maxf(stats.size, 1.0)
		if flash:
			_flash(Color(1, 1, 1))


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	if not is_on_floor():
		velocity.y -= _gravity * delta
	if _target == null or not is_instance_valid(_target):
		_target = get_tree().get_first_node_in_group("player") as Node3D
	_state_time += delta

	var to_target := Vector3.ZERO
	if _target:
		to_target = _target.global_position - global_position
		to_target.y = 0.0
	var distance := to_target.length()
	var move := Vector3.ZERO

	match state:
		State.CHASE:
			if _target and distance > 0.05:
				look_at(global_position + to_target, Vector3.UP)
			if _target and distance <= stats.attack_range:
				_enter(State.WINDUP)
				_set_glow(true)
			elif distance > 0.05:
				move = _steer(to_target / distance, delta) * stats.speed
		State.WINDUP:
			_visual.scale = Vector3.ONE * lerpf(1.0, 0.88, clampf(_state_time / stats.windup, 0.0, 1.0))
			if _state_time >= stats.windup:
				_enter(State.RECOVER)
				_strike(distance)
		State.STAGGER:
			_visual.rotation.z = sin(_state_time * 30.0) * 0.15
			if _state_time >= stagger_time:
				_visual.rotation.z = 0.0
				_enter(State.CHASE)
		State.RECOVER:
			_visual.scale = _visual.scale.lerp(Vector3.ONE, clampf(12.0 * delta, 0.0, 1.0))
			if _state_time >= stats.cooldown:
				_enter(State.CHASE)

	velocity.x = move.x + _knockback.x
	velocity.z = move.z + _knockback.z
	_knockback = _knockback.lerp(Vector3.ZERO, clampf(8.0 * delta, 0.0, 1.0))
	move_and_slide()


## Dirección de avance: hacia el jugador, o rodeando el obstáculo con el que se ha chocado.
func _steer(desired: Vector3, delta: float) -> Vector3:
	_detour_left -= delta
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var n := col.get_normal()
		if absf(n.y) > 0.5 or not (col.get_collider() is StaticBody3D):
			continue  # suelo, u otros personajes (se apartan solos)
		n.y = 0.0
		n = n.normalized()
		if n.dot(desired) > -0.2:
			continue  # el obstáculo no está en el camino
		if _detour_left <= 0.0:
			var side := Vector3(n.z, 0.0, -n.x)
			if side.dot(desired) < 0.0 or (absf(side.dot(desired)) < 0.05 and get_instance_id() % 2 == 0):
				side = -side
			_detour = side
		_detour_left = 0.4
	if _detour_left > 0.0:
		return (_detour + desired * 0.25).normalized()
	return desired


func _strike(distance: float) -> void:
	_set_glow(false)
	if _target and distance <= stats.attack_range + 0.3 and _target.has_method("take_damage"):
		var result = _target.take_damage(stats.damage, global_position)
		if result == "parried":
			stagger()
			return


## Queda aturdido (sin atacar) y es empujado hacia atrás.
func stagger() -> void:
	if state == State.DEAD:
		return
	_set_glow(false)
	_visual.scale = Vector3.ONE
	_enter(State.STAGGER)
	_knockback += global_basis.z * 5.0


func _enter(new_state: State) -> void:
	state = new_state
	_state_time = 0.0


func _on_died() -> void:
	state = State.DEAD
	collision_layer = 0
	collision_mask = 1
	died.emit(self)
	var tween := create_tween()
	tween.tween_property(_visual, "scale", Vector3(1.3, 0.05, 1.3), 0.3)
	tween.tween_callback(queue_free)


func _set_glow(on: bool) -> void:
	_body_material.emission_enabled = on
	_body_material.emission = Color(1.0, 0.1, 0.05)
	_body_material.emission_energy_multiplier = 1.5


func _flash(color: Color) -> void:
	var tween := create_tween()
	_body_material.albedo_color = color
	tween.tween_property(_body_material, "albedo_color", stats.color, 0.15)


func _build_body() -> void:
	var s := stats.size
	var shape := CapsuleShape3D.new()
	shape.radius = 0.4 * s
	shape.height = 1.7 * s
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = 0.85 * s
	add_child(col)

	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	_body_material = StandardMaterial3D.new()
	_body_material.albedo_color = stats.color
	_body_material.roughness = 0.9
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.4 * s
	capsule.height = 1.7 * s
	body.mesh = capsule
	body.material_override = _body_material
	body.position.y = 0.85 * s
	_visual.add_child(body)
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = stats.eye_color
	eye_mat.emission_enabled = true
	eye_mat.emission = stats.eye_color
	eye_mat.emission_energy_multiplier = 3.0
	for side in [-1, 1]:
		var eye := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.06 * s
		sphere.height = 0.12 * s
		eye.mesh = sphere
		eye.material_override = eye_mat
		eye.position = Vector3(0.13 * s * side, 1.45 * s, -0.33 * s)
		_visual.add_child(eye)
