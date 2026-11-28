class_name Player
extends CharacterBody3D
## Controlador del jugador en primera persona: movimiento, carrera, salto y cámara con ratón.

@export_group("Movimiento")
@export var walk_speed: float = 4.5
@export var sprint_speed: float = 7.5
@export var crouch_speed: float = 2.5
@export var jump_velocity: float = 4.5
@export var acceleration: float = 10.0
@export var air_control: float = 0.3

@export_group("Cámara")
@export var mouse_sensitivity: float = 0.002
@export var max_pitch_degrees: float = 89.0

@export_group("Agacharse")
@export var stand_head_height: float = 1.6
@export var crouch_head_height: float = 1.0

@onready var head: Node3D = $Head

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		head.rotate_x(-event.relative.y * mouse_sensitivity)
		var limit := deg_to_rad(max_pitch_degrees)
		head.rotation.x = clampf(head.rotation.x, -limit, limit)
	elif event.is_action_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta

	var crouching := Input.is_action_pressed("crouch")
	if Input.is_action_just_pressed("jump") and is_on_floor() and not crouching:
		velocity.y = jump_velocity

	var speed := walk_speed
	if crouching:
		speed = crouch_speed
	elif Input.is_action_pressed("sprint"):
		speed = sprint_speed

	var target_head := crouch_head_height if crouching else stand_head_height
	head.position.y = lerpf(head.position.y, target_head, 10.0 * delta)

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	var control := acceleration if is_on_floor() else acceleration * air_control
	velocity.x = lerpf(velocity.x, direction.x * speed, control * delta)
	velocity.z = lerpf(velocity.z, direction.z * speed, control * delta)

	move_and_slide()
