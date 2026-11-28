extends CanvasLayer
## Pantalla de victoria o derrota con reinicio (botón o tecla R).

signal restart_requested

var _title: Label
var _detail: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	center.add_child(box)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 64)
	box.add_child(_title)
	_detail = Label.new()
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.add_theme_font_size_override("font_size", 24)
	box.add_child(_detail)
	var button := Button.new()
	button.text = "Jugar de nuevo (R)"
	button.add_theme_font_size_override("font_size", 26)
	button.pressed.connect(func(): restart_requested.emit())
	box.add_child(button)


func show_result(victory: bool, wave: int, level: int) -> void:
	_title.text = "¡Victoria!" if victory else "Has caído"
	_title.add_theme_color_override("font_color", Color(0.95, 0.78, 0.3) if victory else Color(0.85, 0.15, 0.15))
	_detail.text = ("Has vencido al Señor de las Sombras. Nivel %d." % level) if victory \
		else ("Llegaste a la oleada %d con nivel %d." % [wave, level])
	visible = true


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.physical_keycode == KEY_R:
		get_viewport().set_input_as_handled()
		restart_requested.emit()
