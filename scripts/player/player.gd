class_name Player
extends CharacterBody3D
## Caballero jugador en tercera persona: entrada, estados y movimiento con físicas.
## La parte visual (modelo, animaciones, capa) vive en el nodo `Model` (KnightVisual).

enum State { MOVE, ROLL, ATTACK }

@export_group("Movimiento")
@export var walk_speed: float = 4.5
@export var sprint_speed: float = 7.5
@export var jump_velocity: float = 4.5
@export var acceleration: float = 12.0
@export var air_control: float = 0.3
@export var turn_speed: float = 12.0

@export_group("Cámara")
@export var mouse_sensitivity: float = 0.002
@export var min_pitch_degrees: float = -60.0
@export var max_pitch_degrees: float = 30.0

var state: State = State.MOVE
var mouse_captured: bool = false

@onready var model: KnightVisual = $Model
@onready var camera_pivot: Node3D = $CameraPivot

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	_set_mouse_captured(true)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_set_mouse_captured(false)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and not mouse_captured:
		# Este clic solo recaptura el ratón: no debe llegar a ninguna acción (p. ej. atacar).
		_set_mouse_captured(true)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and mouse_captured:
		camera_pivot.rotation.y -= event.relative.x * mouse_sensitivity
		camera_pivot.rotation.x = clampf(camera_pivot.rotation.x - event.relative.y * mouse_sensitivity,
				deg_to_rad(min_pitch_degrees), deg_to_rad(max_pitch_degrees))


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := get_camera_basis() * Vector3(input_dir.x, 0.0, input_dir.y)
	var speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed
	var control := acceleration if is_on_floor() else acceleration * air_control
	var weight := clampf(control * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, direction.x * speed, weight)
	velocity.z = lerpf(velocity.z, direction.z * speed, weight)

	move_and_slide()
	_update_model(delta)


## Dirección horizontal hacia la que mira la cámara (normalizada).
func get_camera_forward() -> Vector3:
	return -get_camera_basis().z


## Base de la cámara solo con el giro horizontal (sin inclinación).
func get_camera_basis() -> Basis:
	return Basis(Vector3.UP, camera_pivot.rotation.y)


func _update_model(delta: float) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() > 0.2:
		var target := atan2(-flat.x, -flat.z)
		model.rotation.y = lerp_angle(model.rotation.y, target, clampf(turn_speed * delta, 0.0, 1.0))
	model.set_locomotion(flat.length(), is_on_floor())


func _set_mouse_captured(captured: bool) -> void:
	mouse_captured = captured
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
