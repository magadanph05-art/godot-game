extends RefCounted
## Base de las pruebas: utilidades de espera, entrada simulada y aserciones.

var tree: SceneTree
var failures: PackedStringArray = []
var _spawned: Array[Node] = []


func wait_physics(n: int = 1) -> void:
	for i in n:
		await tree.physics_frame


func press_key(k: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func click(button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = pressed
		Input.parse_input_event(e)
		Input.flush_buffered_events()


func assert_true(c: bool, msg: String) -> void:
	if not c:
		failures.append(msg)


func assert_near(a: float, b: float, tol: float, msg: String) -> void:
	if absf(a - b) > tol:
		failures.append("%s (obtenido %.3f, esperado %.3f ±%.3f)" % [msg, a, b, tol])


func spawn(path: String) -> Node:
	var node: Node = load(path).instantiate()
	tree.root.add_child(node)
	_spawned.append(node)
	return node


func cleanup() -> void:
	for node in _spawned:
		if is_instance_valid(node):
			node.queue_free()
	_spawned.clear()
	for action in InputMap.get_actions():
		Input.action_release(action)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
