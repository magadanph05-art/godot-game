class_name KnightVisual
extends Node3D
## Parte visual del caballero: modelo, animaciones (AnimationTree) y, más adelante, la capa.
## El controlador del jugador solo usa esta interfaz, así el modelo se puede sustituir por otro.

## Velocidades (m/s) a las que encajan las animaciones de caminar y correr.
@export var walk_anim_speed: float = 4.5
@export var run_anim_speed: float = 7.5
@export var blend_time: float = 0.15
## Velocidad (m/s) a la que cada animación de paso no patina, según su zancada.
@export var walk_natural_speed: float = 3.28
@export var run_natural_speed: float = 4.9

@export_group("Brillo de la espada")
@export var sword_light_color: Color = Color(1.0, 0.86, 0.5)
@export var sword_light_energy: float = 0.4
@export var sword_light_range: float = 1.5

const ONE_SHOTS := {
	# estado: estado al que pasa solo al terminar (null = lo decide el controlador)
	&"roll": &"locomotion",
	&"land": &"locomotion",
	&"jump_start": &"air",
	&"attack_1": null,
	&"attack_2": null,
	&"attack_3": null,
}

@onready var animation_tree: AnimationTree = $AnimationTree

## Simulación de la capa (se crea en _ready dentro del Skeleton3D del modelo).
var cape: CapeSimulator

var _playback: AnimationNodeStateMachinePlayback


func _ready() -> void:
	animation_tree.tree_root = _build_state_machine()
	animation_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	animation_tree.active = true
	_playback = animation_tree.get("parameters/playback")
	_playback.start(&"locomotion")
	var skeletons := find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		cape = CapeSimulator.new()
		cape.name = "CapeSimulator"
		skeletons[0].add_child(cape)
		_add_sword_light(skeletons[0])


var _time_scale: float = 1.0


func set_locomotion(horizontal_speed: float, on_floor: bool) -> void:
	animation_tree.set("parameters/locomotion/blend/blend_position", horizontal_speed)
	# Acelerar el paso según la velocidad real para que los pies no patinen.
	var t := clampf((horizontal_speed - walk_anim_speed) / (run_anim_speed - walk_anim_speed), 0.0, 1.0)
	var natural := lerpf(walk_natural_speed, run_natural_speed, t)
	_time_scale = clampf(maxf(horizontal_speed, walk_anim_speed * 0.5) / natural, 0.7, 1.6)
	animation_tree.set("parameters/locomotion/speed/scale", _time_scale)
	if not on_floor and get_current_state() == &"locomotion":
		_go(&"air")


## Entra o sale de la pose de guardia (bucle).
func set_blocking(blocking: bool) -> void:
	if blocking and get_current_state() != &"block":
		_go(&"block")
	elif not blocking and get_current_state() == &"block":
		_go(&"locomotion")


func get_locomotion_time_scale() -> float:
	return _time_scale


## Vuelve a andar/correr (tras un espadazo; los espadazos no vuelven solos).
func play_locomotion() -> void:
	if get_current_state() != &"locomotion":
		_go(&"locomotion")


func play_roll() -> void:
	_go(&"roll")


func play_attack(index: int) -> void:
	_go(StringName("attack_%d" % clampi(index, 1, 3)))


func play_jump() -> void:
	_go(&"jump_start")


func play_land() -> void:
	_go(&"land")


func get_current_state() -> StringName:
	return _playback.get_current_node() if _playback else &""


func _add_sword_light(skeleton: Skeleton3D) -> void:
	var attachment := BoneAttachment3D.new()
	attachment.name = "SwordAttachment"
	attachment.bone_name = "sword"
	skeleton.add_child(attachment)
	var light := OmniLight3D.new()
	light.name = "SwordLight"
	light.light_color = sword_light_color
	light.light_energy = sword_light_energy
	light.omni_range = sword_light_range
	light.position = Vector3(0, 0.55, 0)  # hacia la mitad de la hoja
	attachment.add_child(light)


func _go(state: StringName) -> void:
	if get_current_state() == state:
		_playback.start(state, true)
	else:
		_playback.travel(state)


func _build_state_machine() -> AnimationNodeStateMachine:
	var sm := AnimationNodeStateMachine.new()

	var space := AnimationNodeBlendSpace1D.new()
	for point in [[&"idle", 0.0], [&"walk", walk_anim_speed], [&"run", run_anim_speed]]:
		var clip := AnimationNodeAnimation.new()
		clip.animation = point[0]
		space.add_blend_point(clip, point[1])
	space.min_space = 0.0
	space.max_space = run_anim_speed
	var loco := AnimationNodeBlendTree.new()
	loco.add_node(&"blend", space)
	loco.add_node(&"speed", AnimationNodeTimeScale.new())
	loco.connect_node(&"speed", 0, &"blend")
	loco.connect_node(&"output", 0, &"speed")
	sm.add_node(&"locomotion", loco)

	for state in [&"air", &"block"] + ONE_SHOTS.keys():
		var clip := AnimationNodeAnimation.new()
		clip.animation = state
		sm.add_node(state, clip)

	var states: Array = [&"locomotion", &"air", &"block"] + ONE_SHOTS.keys()
	for from in states:
		for to in states:
			if from == to:
				continue
			var t := AnimationNodeStateMachineTransition.new()
			t.xfade_time = blend_time
			if ONE_SHOTS.get(from) == to:
				t.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
				t.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
			else:
				t.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
				t.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
			sm.add_transition(from, to, t)
	return sm
