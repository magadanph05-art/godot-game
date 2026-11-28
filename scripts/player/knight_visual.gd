class_name KnightVisual
extends Node3D
## Parte visual del caballero: modelo, animaciones (AnimationTree), capa y espada (en la mano o
## envainada en la cadera izquierda).
## El controlador del jugador solo usa esta interfaz, así el modelo se puede sustituir por otro.

## Velocidades (m/s) a las que encajan las animaciones de caminar y correr.
@export var walk_anim_speed: float = 4.5
@export var run_anim_speed: float = 7.5
@export var blend_time: float = 0.15
## Velocidad (m/s) a la que cada animación de paso no patina, según su zancada.
## (Carrera de Mixamo: 2,78 m en 0,7 s.)
@export var walk_natural_speed: float = 3.97
@export var run_natural_speed: float = 3.97
## Velocidad a la que los pasos en guardia no patinan.
@export var block_natural_speed: float = 1.8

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
	&"attack_2_chain": null,
	&"attack_3_chain": null,
	&"death": null,
}

## Huesos de la parte superior (desenvainar/envainar se mezclan solo sobre ellos).
const UPPER_BONES := ["spine", "chest", "neck", "head", "shoulder_L", "upper_arm_L", "forearm_L", "hand_L",
	"shoulder_R", "upper_arm_R", "forearm_R", "hand_R", "sword"]
## Huesos del brazo de la espada (con o sin espada en la mano).
const SWORD_ARM_BONES := ["upper_arm_R", "forearm_R", "hand_R", "sword"]
## Espada envainada, en el espacio del modelo (mismos valores que build_knight.py en ejes de Godot).
const SHEATH_GRIP := Vector3(-0.24, 0.98, -0.05)
const SHEATH_DIR := Vector3(0.0, -0.8, 0.6)
## Momento en que la mano coge o suelta la espada en cada animación (s).
## (Medidos al generar el modelo: cuándo pasa la mano por la empuñadura envainada.)
const DRAW_SWITCH := 0.08
const SHEATHE_SWITCH := 0.633

@onready var animation_tree: AnimationTree = $AnimationTree

## Simulación de la capa (se crea en _ready dentro del Skeleton3D del modelo).
var cape: CapeSimulator

var _playback: AnimationNodeStateMachinePlayback
var _skeleton: Skeleton3D
var _sword: MeshInstance3D
var _hand_attachment: BoneAttachment3D
var _hip_attachment: BoneAttachment3D
var _sword_light: OmniLight3D
var _hand_offset: Transform3D
var _sheath_offset: Transform3D
var _drawn := false
var _armed := 0.0
## Cambio pendiente de la espada: "hand" o "hips", y tiempo que falta.
var _pending_switch := ""
var _switch_left := 0.0


func _ready() -> void:
	_skeleton = find_children("*", "Skeleton3D", true, false)[0]
	animation_tree.tree_root = _build_root()
	animation_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	animation_tree.active = true
	_playback = animation_tree.get("parameters/sm/playback")
	_playback.start(&"locomotion")
	cape = CapeSimulator.new()
	cape.name = "CapeSimulator"
	_skeleton.add_child(cape)
	_add_sword_light(_skeleton)
	_setup_sword()


func _physics_process(delta: float) -> void:
	if _pending_switch != "":
		_switch_left -= delta
		if _switch_left <= 0.0:
			_attach_sword(_pending_switch == "hand")
			_pending_switch = ""
	_armed = move_toward(_armed, 1.0 if _drawn else 0.0, 5.0 * delta)
	animation_tree.set("parameters/sm/locomotion/armed/blend_amount", _armed)


# --- Espada: en la mano o envainada ---------------------------------------

func is_sword_drawn() -> bool:
	return _drawn


func get_sword_mesh() -> MeshInstance3D:
	return _sword


## 1 = brazo con la espada en la mano; 0 = brazo libre.
func get_armed_amount() -> float:
	return _armed


## Desenvaina (animación solo de la parte superior; se puede andar a la vez).
func draw_sword() -> void:
	if _drawn or _pending_switch == "hand":
		return
	_play_upper(&"draw")
	_schedule_switch("hand", DRAW_SWITCH)


## Envaina (animación solo de la parte superior).
func sheathe_sword() -> void:
	if not _drawn or _pending_switch == "hips":
		return
	_play_upper(&"sheathe")
	_schedule_switch("hips", SHEATHE_SWITCH)


## Reacción a un golpe recibido (solo la parte superior).
func play_hit() -> void:
	if get_current_state() != &"death":
		_play_upper(&"hit")


## Golpe parado con la guardia (solo la parte superior).
func play_block_hit() -> void:
	_play_upper(&"block_hit")


## Muerte: se queda en el suelo.
func play_death() -> void:
	animation_tree.set("parameters/upper/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	_playback.start(&"death", true)


## Pone la espada en la mano (o en la vaina) al instante, sin animación.
func set_sword_drawn_now(drawn: bool) -> void:
	_pending_switch = ""
	_attach_sword(drawn)
	_armed = 1.0 if drawn else 0.0


func _schedule_switch(to: String, after: float) -> void:
	_pending_switch = to
	_switch_left = after


func _cancel_sheathe() -> void:
	if _pending_switch == "hips":
		_pending_switch = ""
		animation_tree.set("parameters/upper/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)


func _play_upper(anim: StringName) -> void:
	(animation_tree.tree_root.get_node(&"upper_clip") as AnimationNodeAnimation).animation = anim
	animation_tree.set("parameters/upper/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func _setup_sword() -> void:
	_sword = find_children("Sword", "MeshInstance3D", true, false)[0]
	var model_xf := global_transform
	var sword_rest := model_xf.affine_inverse() * _sword.global_transform  # en espacio del modelo
	var skel_xf := model_xf.affine_inverse() * _skeleton.global_transform
	var hand_bone := skel_xf * _skeleton.get_bone_global_rest(_skeleton.find_bone("sword"))
	_hand_offset = hand_bone.affine_inverse() * sword_rest
	# Envainada: la hoja (−Z local de la espada) apunta a SHEATH_DIR; el plano de la hoja, de lado.
	var z := -SHEATH_DIR.normalized()
	var x := Vector3.RIGHT
	var sheathed := Transform3D(Basis(x, z.cross(x), z), SHEATH_GRIP)
	var hip_bone := skel_xf * _skeleton.get_bone_global_rest(_skeleton.find_bone("hips"))
	_sheath_offset = hip_bone.affine_inverse() * sheathed
	_hip_attachment = BoneAttachment3D.new()
	_hip_attachment.name = "SheathAttachment"
	_hip_attachment.bone_name = "hips"
	_skeleton.add_child(_hip_attachment)
	_attach_sword(false)


func _attach_sword(in_hand: bool) -> void:
	var target := _hand_attachment if in_hand else _hip_attachment
	if _sword.get_parent() != target:
		_sword.get_parent().remove_child(_sword)
		target.add_child(_sword)
	_sword.transform = _hand_offset if in_hand else _sheath_offset
	_drawn = in_hand
	_sword_light.light_energy = sword_light_energy if in_hand else 0.0


var _time_scale: float = 1.0


func set_locomotion(horizontal_speed: float, on_floor: bool) -> void:
	animation_tree.set("parameters/sm/locomotion/blend/blend_position", horizontal_speed)
	animation_tree.set("parameters/sm/locomotion/blend_u/blend_position", horizontal_speed)
	# Acelerar el paso según la velocidad real para que los pies no patinen.
	var t := clampf((horizontal_speed - walk_anim_speed) / (run_anim_speed - walk_anim_speed), 0.0, 1.0)
	var natural := lerpf(walk_natural_speed, run_natural_speed, t)
	_time_scale = clampf(maxf(horizontal_speed, walk_anim_speed * 0.5) / natural, 0.7, 1.95)
	animation_tree.set("parameters/sm/locomotion/speed/scale", _time_scale)
	if not on_floor and get_current_state() == &"locomotion":
		_go(&"air")


## Entra o sale de la pose de guardia (bucle).
func set_blocking(blocking: bool) -> void:
	if blocking:
		_cancel_sheathe()
	if blocking and get_current_state() != &"block":
		_go(&"block")
	elif not blocking and get_current_state() == &"block":
		_go(&"locomotion")


var _block_blend := Vector2.ZERO
var _block_scale := 1.0


## Movimiento en guardia: `local_dir` respecto a donde mira el caballero (x derecha, y delante).
func set_block_motion(local_dir: Vector2, speed: float) -> void:
	var amount := clampf(speed / block_natural_speed, 0.0, 1.0)
	_block_blend = local_dir.normalized() * amount if local_dir.length() > 0.01 and speed > 0.05 else Vector2.ZERO
	_block_scale = clampf(speed / block_natural_speed, 0.6, 1.5) if _block_blend != Vector2.ZERO else 1.0
	animation_tree.set("parameters/sm/block/steps/blend_position", _block_blend)
	animation_tree.set("parameters/sm/block/speed/scale", _block_scale)


func get_block_blend_position() -> Vector2:
	return _block_blend


func get_block_time_scale() -> float:
	return _block_scale


func get_locomotion_time_scale() -> float:
	return _time_scale


## Vuelve a andar/correr (tras un espadazo; los espadazos no vuelven solos).
func play_locomotion() -> void:
	if get_current_state() != &"locomotion":
		_go(&"locomotion")


func play_roll() -> void:
	_go(&"roll")


## `chained`: el golpe sale encadenado del anterior y usa su animación de enlace (golpes 2 y 3).
func play_attack(index: int, chained: bool = false) -> void:
	_cancel_sheathe()
	var i := clampi(index, 1, 3)
	_go(StringName("attack_%d_chain" % i) if chained and i > 1 else StringName("attack_%d" % i))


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
	_hand_attachment = attachment
	_sword_light = light


## Acciones que deben verse al instante aunque haya un fundido en curso.
const URGENT := [&"attack_1", &"attack_2", &"attack_3", &"attack_2_chain", &"attack_3_chain", &"roll", &"jump_start"]


func _go(state: StringName) -> void:
	if get_current_state() == state:
		_playback.start(state, true)
	elif _playback.get_fading_from_node() != &"" and state in URGENT:
		# travel() esperaría a que termine el fundido actual: responder ya.
		_playback.start(state, true)
	else:
		_playback.travel(state)


func _locomotion_space(idle: StringName, walk: StringName, run: StringName) -> AnimationNodeBlendSpace1D:
	var space := AnimationNodeBlendSpace1D.new()
	for point in [[idle, 0.0], [walk, walk_anim_speed], [run, run_anim_speed]]:
		var clip := AnimationNodeAnimation.new()
		clip.animation = point[0]
		space.add_blend_point(clip, point[1])
	space.min_space = 0.0
	space.max_space = run_anim_speed
	return space


## Raíz: la máquina de estados, con desenvainar/envainar superpuestos en la parte superior.
func _build_root() -> AnimationNodeBlendTree:
	var root := AnimationNodeBlendTree.new()
	root.add_node(&"sm", _build_state_machine())
	var clip := AnimationNodeAnimation.new()
	clip.animation = &"draw"
	root.add_node(&"upper_clip", clip)
	var upper := AnimationNodeOneShot.new()
	upper.fadein_time = 0.08
	upper.fadeout_time = 0.15
	upper.filter_enabled = true
	for path in _bone_paths(UPPER_BONES):
		upper.set_filter_path(path, true)
	root.add_node(&"upper", upper)
	root.connect_node(&"upper", 0, &"sm")
	root.connect_node(&"upper", 1, &"upper_clip")
	root.connect_node(&"output", 0, &"upper")
	return root


## Rutas de pista ("Esqueleto:hueso") tal como aparecen en las animaciones importadas.
func _bone_paths(bones: Array) -> Array[NodePath]:
	var root_node := animation_tree.get_node(animation_tree.root_node)
	var skel_path := String(root_node.get_path_to(_skeleton))
	var out: Array[NodePath] = []
	for b in bones:
		out.append(NodePath(skel_path + ":" + b))
	return out


func _build_block_tree() -> AnimationNodeBlendTree:
	var steps := AnimationNodeBlendSpace2D.new()
	for point in [[&"block", Vector2.ZERO], [&"block_walk_f", Vector2(0, 1)], [&"block_walk_b", Vector2(0, -1)],
			[&"block_strafe_r", Vector2(1, 0)], [&"block_strafe_l", Vector2(-1, 0)]]:
		var clip := AnimationNodeAnimation.new()
		clip.animation = point[0]
		steps.add_blend_point(clip, point[1])
	var tree := AnimationNodeBlendTree.new()
	tree.add_node(&"steps", steps)
	tree.add_node(&"speed", AnimationNodeTimeScale.new())
	tree.connect_node(&"speed", 0, &"steps")
	tree.connect_node(&"output", 0, &"speed")
	return tree


func _build_state_machine() -> AnimationNodeStateMachine:
	var sm := AnimationNodeStateMachine.new()

	# Andar/correr con brazos libres, y la versión con espada solo para el brazo derecho.
	var loco := AnimationNodeBlendTree.new()
	loco.add_node(&"blend_u", _locomotion_space(&"idle_u", &"walk_u", &"run_u"))
	loco.add_node(&"blend", _locomotion_space(&"idle", &"walk", &"run"))
	var armed := AnimationNodeBlend2.new()
	armed.filter_enabled = true
	for path in _bone_paths(SWORD_ARM_BONES):
		armed.set_filter_path(path, true)
	loco.add_node(&"armed", armed)
	loco.add_node(&"speed", AnimationNodeTimeScale.new())
	loco.connect_node(&"armed", 0, &"blend_u")
	loco.connect_node(&"armed", 1, &"blend")
	loco.connect_node(&"speed", 0, &"armed")
	loco.connect_node(&"output", 0, &"speed")
	sm.add_node(&"locomotion", loco)

	sm.add_node(&"block", _build_block_tree())
	for state in [&"air"] + ONE_SHOTS.keys():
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
