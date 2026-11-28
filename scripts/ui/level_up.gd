extends CanvasLayer
## Elección de mejora al subir de nivel: 3 cartas, ratón o teclas 1/2/3.

signal chosen(id: String)

var options: Array = []
## Tiempo tras abrirse durante el que se ignoran clics y teclas (evita elegir sin leer).
var input_lock: float = 0.4
var _open_time: float = 0.0
var _cards: HBoxContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 24)
	center.add_child(box)
	var title := Label.new()
	title.text = "¡Subes de nivel! Elige una bendición"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", Color(0.95, 0.78, 0.3))
	box.add_child(title)
	_cards = HBoxContainer.new()
	_cards.add_theme_constant_override("separation", 24)
	box.add_child(_cards)


func open(new_options: Array, levels: Dictionary) -> void:
	options = new_options
	_open_time = 0.0
	for c in _cards.get_children():
		c.queue_free()
	for i in options.size():
		_cards.add_child(_card(i, options[i], int(levels.get(options[i], 0))))
	visible = true


func close() -> void:
	visible = false


func _process(delta: float) -> void:
	if visible:
		_open_time += delta


func choose(index: int) -> void:
	if not visible or index < 0 or index >= options.size() or _open_time < input_lock:
		return
	chosen.emit(options[index])


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var keys := [KEY_1, KEY_2, KEY_3]
	var idx := keys.find(event.physical_keycode)
	if idx != -1:
		get_viewport().set_input_as_handled()
		choose(idx)


func _card(index: int, id: String, current_level: int) -> Button:
	var info := UpgradeCatalog.info(id)
	var b := Button.new()
	b.custom_minimum_size = Vector2(300, 220)
	b.focus_mode = Control.FOCUS_NONE
	var roman: String = ["I", "II", "III"][current_level]
	var kind: String = "Habilidad" if info.kind == "ability" else "Estadística"
	b.text = "[%d]  %s %s\n%s\n\n%s" % [index + 1, info.name, roman, kind, info.levels[current_level]]
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_font_size_override("font_size", 20)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.1, 0.08, 0.95)
	style.border_color = Color(0.95, 0.78, 0.3)
	style.set_border_width_all(3)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(16)
	b.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate()
	hover.bg_color = Color(0.3, 0.24, 0.1, 0.95)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.pressed.connect(choose.bind(index))
	return b
