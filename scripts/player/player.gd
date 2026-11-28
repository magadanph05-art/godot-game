class_name Player
extends CharacterBody3D
## Caballero jugador en tercera persona: entrada, estados y movimiento con físicas.
## La parte visual (modelo, animaciones, capa) vive en el nodo `Model` (KnightVisual).

enum State { MOVE, ROLL, ATTACK, BLOCK, DEAD }

## Se emite en el instante de impacto de cada espadazo.
signal attack_hit(index: int)
## Se emite cuando una voltereta termina (no si se interrumpe).
signal roll_finished

@export_group("Movimiento")
@export var walk_speed: float = 4.5
@export var sprint_speed: float = 7.5
@export var jump_velocity: float = 4.5
## Aceleración al arrancar o cambiar de dirección (m/s²).
@export var ground_acceleration: float = 40.0
## Frenada al soltar las teclas (m/s²): alta para no patinar.
@export var ground_deceleration: float = 60.0
@export var air_acceleration: float = 10.0
## Para guardia y estocadas (suavizado exponencial, 1/s).
@export var acceleration: float = 12.0
@export var turn_speed: float = 16.0
## Inclinación lateral máxima al girar corriendo (grados).
@export var max_lean_degrees: float = 10.0
## Tiempo tras salir de un borde durante el que aún se puede saltar (s).
@export var coyote_time: float = 0.12
## Tiempo que se recuerda un salto pulsado antes de poder hacerse (s).
@export var jump_buffer_time: float = 0.12

@export_group("Voltereta")
@export var roll_distance: float = 4.5
@export var roll_duration: float = 0.6
## Tiempo de recarga, contado desde que termina la voltereta.
@export var roll_cooldown: float = 0.8

@export_group("Espada")
## Momento del impacto de cada golpe del combo (s), alineado con sus animaciones (Mixamo).
@export var attack_hit_times: PackedFloat32Array = [0.30, 0.3667, 0.40]
## Duración de cada golpe del combo (s).
@export var attack_durations: PackedFloat32Array = [0.70, 0.80, 0.9333]
## Impacto y duración de los golpes 2 y 3 cuando salen encadenados (animaciones de enlace, que
## arrancan en la postura en que deja el golpe anterior). El índice 0 no se usa.
@export var attack_chain_hit_times: PackedFloat32Array = [0.0, 0.3333, 0.3333]
@export var attack_chain_durations: PackedFloat32Array = [0.0, 0.7667, 0.8667]
## Si la espada está envainada, tiempo que se tarda en desenvainar antes del primer golpe (s).
@export var draw_lead_time: float = 0.3
## Tiempo tras terminar un golpe durante el que un clic encadena el siguiente.
@export var combo_window: float = 0.35
## Avance hacia delante en cada golpe (m).
@export var attack_step: float = 0.6
## Velocidad en guardia, como fracción de la de caminar.
@export var block_speed_factor: float = 0.4
## Tiempo que se guarda una voltereta pulsada antes de poder hacerse (s).
@export var roll_buffer_time: float = 0.15
## Tiempo que se guarda un clic de ataque (p. ej. al final de una voltereta) (s).
@export var attack_buffer_time: float = 0.2
## Tiempo tras el impacto a partir del que moverse corta la recuperación (s).
@export var attack_cancel_after_hit: float = 0.15
## Tiempo tras el impacto a partir del que un golpe en cola empieza (combo ágil) (s).
## (5 fotogramas: coincide con el inicio de las animaciones de enlace.)
@export var combo_chain_after_hit: float = 0.1667
## Segundos sin atacar ni bloquear tras los que envaina la espada.
@export var sheathe_delay: float = 5.0

@export_group("Cámara")
@export var mouse_sensitivity: float = 0.002
@export var min_pitch_degrees: float = -60.0
@export var max_pitch_degrees: float = 30.0
## Rapidez con la que la cámara alcanza al caballero (1/s): menor = más retardo.
@export var camera_follow_speed: float = 20.0
## Altura del punto de giro de la cámara (m).
@export var camera_height: float = 1.6
@export var base_fov: float = 70.0
## Apertura extra de la cámara al correr (grados).
@export var sprint_fov_bonus: float = 8.0
## Velocidad a la que la cámara vuelve a su distancia tras apartarse de una pared (m/s).
@export var camera_return_speed: float = 5.0

## Multiplicadores que aplican las mejoras.
var speed_multiplier: float = 1.0
var roll_cooldown_multiplier: float = 1.0

var state: State = State.MOVE
var mouse_captured: bool = false
## Golpe actual del combo (1–3); 0 si no hay combo en curso.
var combo_index: int = 0
## Segundos desde que empezó la guardia actual.
var block_time: float = 0.0

@onready var model: KnightVisual = $Model
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/Camera3D

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _state_time: float = 0.0
var _roll_direction: Vector3 = Vector3.FORWARD
var _roll_cooldown_left: float = 0.0
var _combo_window_left: float = 0.0
## Clics de ataque pendientes de encadenar (como mucho los golpes que quedan del combo).
var _attacks_queued: int = 0
var _hit_emitted: bool = false
## Espera antes de empezar el golpe actual (desenvainar) y si ya ha empezado.
var _attack_lead: float = 0.0
var _swing_started: bool = true
## El golpe actual salió encadenado del anterior (usa la animación de enlace).
var _chained: bool = false
# Peticiones de la entrada, atendidas en el siguiente paso de física.
var _want_jump: bool = false
var _want_roll: bool = false
var _roll_buffer_left: float = 0.0
var _want_attack: bool = false
var _attack_buffer_left: float = 0.0
var _jump_buffer_left: float = 0.0
var _coyote_left: float = 0.0
var _camera_distance: float = 0.0
var _last_move_yaw: float = 0.0
var _calm_time: float = 0.0


@onready var combat: PlayerCombat = $Combat


func _ready() -> void:
	add_to_group("player")
	set_mouse_captured(true)
	combat.died.connect(_on_died)
	# La cámara sigue al caballero por su cuenta (con retardo), no rígidamente.
	camera_pivot.top_level = true
	camera_pivot.global_position = global_position + Vector3.UP * camera_height
	_camera_distance = spring_arm.spring_length
	camera.fov = base_fov


## Daño recibido de un enemigo situado en `from` (se ignora durante la voltereta).
## Devuelve "hit", "blocked", "parried" o "ignored".
func take_damage(amount: float, from: Vector3 = Vector3.INF) -> String:
	return combat.take_damage(amount, from)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		set_mouse_captured(false)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and not mouse_captured:
		# Este clic solo recaptura el ratón: no debe llegar a ninguna acción (p. ej. atacar).
		set_mouse_captured(true)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("attack"):
		_want_attack = true
		_attack_buffer_left = attack_buffer_time
	elif event.is_action_pressed("roll"):
		_want_roll = true
		_roll_buffer_left = roll_buffer_time
	elif event.is_action_pressed("jump"):
		_want_jump = true
		_jump_buffer_left = jump_buffer_time
	elif event is InputEventMouseMotion and mouse_captured:
		camera_pivot.rotation.y -= event.relative.x * mouse_sensitivity
		camera_pivot.rotation.x = clampf(camera_pivot.rotation.x - event.relative.y * mouse_sensitivity,
				deg_to_rad(min_pitch_degrees), deg_to_rad(max_pitch_degrees))


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	_roll_cooldown_left = maxf(_roll_cooldown_left - delta, 0.0)
	_state_time += delta
	_want_roll = _want_roll or _roll_buffer_left > 0.0
	_roll_buffer_left = maxf(_roll_buffer_left - delta, 0.0)
	_want_attack = _want_attack or _attack_buffer_left > 0.0
	_attack_buffer_left = maxf(_attack_buffer_left - delta, 0.0)
	_want_jump = _want_jump or _jump_buffer_left > 0.0
	_jump_buffer_left = maxf(_jump_buffer_left - delta, 0.0)
	_coyote_left = coyote_time if is_on_floor() else maxf(_coyote_left - delta, 0.0)

	# Envainar tras un rato sin combatir.
	_calm_time = 0.0 if state in [State.ATTACK, State.BLOCK] else _calm_time + delta
	if state == State.MOVE and _calm_time >= sheathe_delay and model.is_sword_drawn():
		model.sheathe_sword()

	match state:
		State.DEAD:
			velocity.x = move_toward(velocity.x, 0.0, ground_deceleration * delta)
			velocity.z = move_toward(velocity.z, 0.0, ground_deceleration * delta)
		State.MOVE:
			_process_move(delta)
		State.ROLL:
			_process_roll()
		State.ATTACK:
			_process_attack(delta)
		State.BLOCK:
			_process_block(delta)

	_want_jump = false
	_want_roll = false
	_want_attack = false

	var was_on_floor := is_on_floor()
	move_and_slide()
	if is_on_floor() and not was_on_floor and state == State.MOVE:
		model.play_land()
	_update_model(delta)
	_update_camera(delta)


func _on_died() -> void:
	_enter(State.DEAD)
	model.play_death()


func is_invulnerable() -> bool:
	return state == State.ROLL


func _process_move(delta: float) -> void:
	_combo_window_left = maxf(_combo_window_left - delta, 0.0)
	if _combo_window_left == 0.0 and combo_index != 0:
		combo_index = 0

	if is_on_floor():
		if _want_roll and _roll_cooldown_left == 0.0:
			_start_roll()
			return
		if Input.is_action_pressed("block") and mouse_captured:
			_enter(State.BLOCK)
			block_time = 0.0
			combo_index = 0
			model.set_blocking(true)
			if not model.is_sword_drawn():
				model.draw_sword()
			return
		if _want_attack:
			_attack_buffer_left = 0.0
			_start_attack(combo_index + 1 if combo_index in [1, 2] else 1)
			return
	if _want_jump and (is_on_floor() or _coyote_left > 0.0) and velocity.y <= 0.5:
		velocity.y = jump_velocity
		_jump_buffer_left = 0.0
		_coyote_left = 0.0
		combo_index = 0
		model.play_jump()

	var direction := _input_direction()
	var speed := (sprint_speed if Input.is_action_pressed("sprint") else walk_speed) * speed_multiplier
	_accelerate(direction * speed, delta)


## Lleva la velocidad horizontal hacia `target` con aceleración y frenada separadas.
func _accelerate(target: Vector3, delta: float) -> void:
	var current := Vector3(velocity.x, 0.0, velocity.z)
	var rate: float
	if not is_on_floor():
		rate = air_acceleration
	elif target.length() < 0.01:
		rate = ground_deceleration
	elif current.dot(target) < 0.0:
		rate = ground_acceleration + ground_deceleration  # media vuelta: frena y arranca a la vez
	else:
		rate = ground_acceleration
	current = current.move_toward(target, rate * delta)
	velocity.x = current.x
	velocity.z = current.z


func _process_block(delta: float) -> void:
	block_time += delta
	if not Input.is_action_pressed("block") or not is_on_floor():
		_leave_block()
		return
	if _want_roll and _roll_cooldown_left == 0.0:
		_leave_block()
		_start_roll()
		return
	var forward := get_camera_forward()
	model.rotation.y = lerp_angle(model.rotation.y, atan2(-forward.x, -forward.z), clampf(20.0 * delta, 0.0, 1.0))
	var direction := _input_direction()
	var speed := walk_speed * block_speed_factor * speed_multiplier
	var weight := clampf(acceleration * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, direction.x * speed, weight)
	velocity.z = lerpf(velocity.z, direction.z * speed, weight)
	# Pasos en guardia según la dirección respecto a donde mira el caballero.
	var fwd := _model_forward()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	model.set_block_motion(Vector2(flat.dot(right), flat.dot(fwd)), flat.length())


func _leave_block() -> void:
	state = State.MOVE
	model.set_blocking(false)


func is_blocking() -> bool:
	return state == State.BLOCK


func _process_roll() -> void:
	var speed := roll_distance / roll_duration
	velocity.x = _roll_direction.x * speed
	velocity.z = _roll_direction.z * speed
	if _state_time >= roll_duration:
		state = State.MOVE
		_roll_cooldown_left = roll_cooldown * roll_cooldown_multiplier
		velocity.x *= 0.3
		velocity.z *= 0.3
		roll_finished.emit()


func _process_attack(delta: float) -> void:
	if not is_on_floor():
		# Caerse de un borde interrumpe el golpe.
		state = State.MOVE
		combo_index = 0
		model.play_locomotion()
		return

	var i := clampi(combo_index, 1, 3) - 1
	var hit_time := _attack_lead + (attack_chain_hit_times[i] if _chained else attack_hit_times[i])
	var duration := _attack_lead + (attack_chain_durations[i] if _chained else attack_durations[i])
	if not _swing_started and _state_time >= _attack_lead:
		_swing_started = true
		model.play_attack(combo_index, _chained)

	var forward := _model_forward()
	var swinging := _state_time >= _attack_lead and _state_time < hit_time
	var lunge := attack_step / (hit_time - _attack_lead) if swinging else 0.0
	var weight := clampf(acceleration * 2.0 * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, forward.x * lunge, weight)
	velocity.z = lerpf(velocity.z, forward.z * lunge, weight)

	var past_hit := _state_time >= hit_time
	if past_hit and not _hit_emitted:
		_hit_emitted = true
		attack_hit.emit(combo_index)
	if past_hit and _want_roll and _roll_cooldown_left == 0.0:
		_start_roll()
		return
	if _want_attack:
		# Un clic en cualquier momento del golpe encadena el siguiente al terminar.
		_attacks_queued = mini(_attacks_queued + 1, 3 - combo_index)
		_attack_buffer_left = 0.0  # el clic ya está en la cola: que no cuente dos veces

	if _attacks_queued > 0 and combo_index < 3 and _state_time >= hit_time + combo_chain_after_hit:
		# Combo ágil: el golpe en cola no espera a que termine la animación del anterior, y arranca
		# desde la postura en que lo deja (animación de enlace).
		var remaining := _attacks_queued - 1
		_start_attack(combo_index + 1, true)
		_attacks_queued = remaining
	elif _state_time >= duration:
		if _attacks_queued > 0 and combo_index < 3:
			var remaining := _attacks_queued - 1
			_start_attack(combo_index + 1)
			_attacks_queued = remaining
		else:
			_end_attack()
	elif _state_time >= hit_time + attack_cancel_after_hit and _attacks_queued == 0 and _input_direction().length() > 0.1:
		# Moverse corta la recuperación del golpe (ya ha pasado el impacto).
		_end_attack()


func _end_attack() -> void:
	state = State.MOVE
	_combo_window_left = combo_window
	model.play_locomotion()


func _start_roll() -> void:
	_roll_buffer_left = 0.0
	var direction := _input_direction()
	_roll_direction = direction.normalized() if direction.length() > 0.1 else _model_forward()
	model.rotation.y = atan2(-_roll_direction.x, -_roll_direction.z)
	combo_index = 0
	_attacks_queued = 0
	_enter(State.ROLL)
	model.play_roll()


func _start_attack(index: int, chained: bool = false) -> void:
	var forward := get_camera_forward()
	model.rotation.y = atan2(-forward.x, -forward.z)
	combo_index = index
	_attacks_queued = 0
	_hit_emitted = false
	_chained = chained and index > 1
	_enter(State.ATTACK)
	if index == 1 and not model.is_sword_drawn():
		# Primero desenvaina (solo la parte superior) y luego golpea.
		model.draw_sword()
		_attack_lead = draw_lead_time
		_swing_started = false
	else:
		_attack_lead = 0.0
		_swing_started = true
		model.play_attack(index, _chained)


func _enter(new_state: State) -> void:
	state = new_state
	_state_time = 0.0


func _input_direction() -> Vector3:
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	return get_camera_basis() * Vector3(input_dir.x, 0.0, input_dir.y)


func _model_forward() -> Vector3:
	return Vector3(-sin(model.rotation.y), 0.0, -cos(model.rotation.y))


## Dirección horizontal hacia la que mira la cámara (normalizada).
func get_camera_forward() -> Vector3:
	return -get_camera_basis().z


## Base de la cámara solo con el giro horizontal (sin inclinación).
func get_camera_basis() -> Basis:
	return Basis(Vector3.UP, camera_pivot.rotation.y)


func _update_model(delta: float) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var lean_target := 0.0
	if state == State.MOVE and flat.length() > 0.2:
		var target := atan2(-flat.x, -flat.z)
		model.rotation.y = lerp_angle(model.rotation.y, target, clampf(turn_speed * delta, 0.0, 1.0))
		# Inclinarse hacia el interior de la curva, más cuanto más rápido.
		var yaw_rate := wrapf(target - _last_move_yaw, -PI, PI) / delta
		_last_move_yaw = target
		var amount := clampf(yaw_rate * flat.length() / sprint_speed * 0.15, -1.0, 1.0)
		lean_target = amount * deg_to_rad(max_lean_degrees)
	model.rotation.z = lerpf(model.rotation.z, lean_target, clampf(10.0 * delta, 0.0, 1.0))
	model.set_locomotion(flat.length(), is_on_floor())


func _update_camera(delta: float) -> void:
	var target := global_position + Vector3.UP * camera_height
	if camera_pivot.global_position.distance_to(target) > 3.0:
		camera_pivot.global_position = target  # teletransporte: sin retardo
	else:
		camera_pivot.global_position = camera_pivot.global_position.lerp(target, 1.0 - exp(-camera_follow_speed * delta))
	# Distancia: se acerca de golpe ante una pared (para no atravesarla) y vuelve poco a poco.
	var allowed := spring_arm.get_hit_length()
	if allowed < _camera_distance:
		_camera_distance = allowed
	else:
		_camera_distance = move_toward(_camera_distance, allowed, camera_return_speed * delta)
	camera.position = Vector3(0.0, 0.0, _camera_distance)
	# Apertura al correr.
	var flat_speed := Vector2(velocity.x, velocity.z).length()
	var sprinting := flat_speed > walk_speed * speed_multiplier * 1.15
	var fov_target := base_fov + (sprint_fov_bonus if sprinting else 0.0)
	camera.fov = lerpf(camera.fov, fov_target, clampf(6.0 * delta, 0.0, 1.0))


func set_mouse_captured(captured: bool) -> void:
	mouse_captured = captured
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
