class_name Player
extends CharacterBody3D
## Caballero jugador en tercera persona: entrada, estados y movimiento con físicas.
## La parte visual (modelo, animaciones, capa) vive en el nodo `Model` (KnightVisual).

enum State { MOVE, ROLL, ATTACK, BLOCK }

## Se emite en el instante de impacto de cada espadazo.
signal attack_hit(index: int)
## Se emite cuando una voltereta termina (no si se interrumpe).
signal roll_finished

@export_group("Movimiento")
@export var walk_speed: float = 4.5
@export var sprint_speed: float = 7.5
@export var jump_velocity: float = 4.5
@export var acceleration: float = 12.0
@export var air_control: float = 0.3
@export var turn_speed: float = 12.0

@export_group("Voltereta")
@export var roll_distance: float = 4.5
@export var roll_duration: float = 0.6
## Tiempo de recarga, contado desde que termina la voltereta.
@export var roll_cooldown: float = 0.8

@export_group("Espada")
@export var attack_duration: float = 0.5
@export var attack_hit_time: float = 0.2
## Tiempo tras terminar un golpe durante el que un clic encadena el siguiente.
@export var combo_window: float = 0.35
## Avance hacia delante en cada golpe (m).
@export var attack_step: float = 0.6
## Velocidad en guardia, como fracción de la de caminar.
@export var block_speed_factor: float = 0.4
## Tiempo que se guarda una voltereta pulsada antes de poder hacerse (s).
@export var roll_buffer_time: float = 0.15

@export_group("Cámara")
@export var mouse_sensitivity: float = 0.002
@export var min_pitch_degrees: float = -60.0
@export var max_pitch_degrees: float = 30.0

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

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _state_time: float = 0.0
var _roll_direction: Vector3 = Vector3.FORWARD
var _roll_cooldown_left: float = 0.0
var _combo_window_left: float = 0.0
## Clics de ataque pendientes de encadenar (como mucho los golpes que quedan del combo).
var _attacks_queued: int = 0
var _hit_emitted: bool = false
# Peticiones de la entrada, atendidas en el siguiente paso de física.
var _want_jump: bool = false
var _want_roll: bool = false
var _roll_buffer_left: float = 0.0
var _want_attack: bool = false


@onready var combat: PlayerCombat = $Combat


func _ready() -> void:
	add_to_group("player")
	set_mouse_captured(true)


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
	elif event.is_action_pressed("roll"):
		_want_roll = true
		_roll_buffer_left = roll_buffer_time
	elif event.is_action_pressed("jump"):
		_want_jump = true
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

	match state:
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
			return
		if _want_attack:
			_start_attack(combo_index + 1 if combo_index in [1, 2] else 1)
			return
		if _want_jump:
			velocity.y = jump_velocity
			combo_index = 0
			model.play_jump()

	var direction := _input_direction()
	var speed := (sprint_speed if Input.is_action_pressed("sprint") else walk_speed) * speed_multiplier
	var control := acceleration if is_on_floor() else acceleration * air_control
	var weight := clampf(control * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, direction.x * speed, weight)
	velocity.z = lerpf(velocity.z, direction.z * speed, weight)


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
		return

	var forward := _model_forward()
	var lunge := attack_step / attack_hit_time if _state_time < attack_hit_time else 0.0
	var weight := clampf(acceleration * 2.0 * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, forward.x * lunge, weight)
	velocity.z = lerpf(velocity.z, forward.z * lunge, weight)

	var past_hit := _state_time >= attack_hit_time
	if past_hit and not _hit_emitted:
		_hit_emitted = true
		attack_hit.emit(combo_index)
	if past_hit and _want_roll and _roll_cooldown_left == 0.0:
		_start_roll()
		return
	if _want_attack:
		# Un clic en cualquier momento del golpe encadena el siguiente al terminar.
		_attacks_queued = mini(_attacks_queued + 1, 3 - combo_index)

	if _state_time >= attack_duration:
		if _attacks_queued > 0 and combo_index < 3:
			var remaining := _attacks_queued - 1
			_start_attack(combo_index + 1)
			_attacks_queued = remaining
		else:
			state = State.MOVE
			_combo_window_left = combo_window


func _start_roll() -> void:
	_roll_buffer_left = 0.0
	var direction := _input_direction()
	_roll_direction = direction.normalized() if direction.length() > 0.1 else _model_forward()
	model.rotation.y = atan2(-_roll_direction.x, -_roll_direction.z)
	combo_index = 0
	_attacks_queued = 0
	_enter(State.ROLL)
	model.play_roll()


func _start_attack(index: int) -> void:
	var forward := get_camera_forward()
	model.rotation.y = atan2(-forward.x, -forward.z)
	combo_index = index
	_attacks_queued = 0
	_hit_emitted = false
	_enter(State.ATTACK)
	model.play_attack(index)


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
	if state == State.MOVE and flat.length() > 0.2:
		var target := atan2(-flat.x, -flat.z)
		model.rotation.y = lerp_angle(model.rotation.y, target, clampf(turn_speed * delta, 0.0, 1.0))
	model.set_locomotion(flat.length(), is_on_floor())


func set_mouse_captured(captured: bool) -> void:
	mouse_captured = captured
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
