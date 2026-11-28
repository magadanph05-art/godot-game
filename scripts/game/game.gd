class_name Game
extends Node
## Partida: experiencia, niveles, elección de mejoras, victoria y derrota.

signal xp_changed(xp: int, needed: int, level: int)

enum State { PLAYING, LEVEL_UP, VICTORY, DEFEAT }

var state: State = State.PLAYING
var xp: int = 0
var level: int = 1
var _pending_level_ups: int = 0

@onready var waves: WaveManager = $WaveManager
@onready var player: Player = owner.get_node("Player")
@onready var level_up_ui = owner.get_node("LevelUp")
@onready var end_screen = owner.get_node("EndScreen")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	waves.process_mode = Node.PROCESS_MODE_PAUSABLE
	waves.enemy_killed.connect(func(e: Enemy): add_xp(e.stats.xp))
	waves.all_waves_cleared.connect(_on_victory)
	player.combat.died.connect(_on_defeat)
	level_up_ui.chosen.connect(_on_upgrade_chosen)
	end_screen.restart_requested.connect(restart)


func xp_to_next(for_level: int) -> int:
	return 40 + 20 * (for_level - 1)


func add_xp(amount: int) -> void:
	if state == State.VICTORY or state == State.DEFEAT:
		return
	xp += amount
	while xp >= xp_to_next(level):
		xp -= xp_to_next(level)
		level += 1
		_pending_level_ups += 1
	xp_changed.emit(xp, xp_to_next(level), level)
	_try_open_level_up()


func restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _try_open_level_up() -> void:
	if state != State.PLAYING or _pending_level_ups <= 0:
		return
	var options := UpgradeCatalog.random_choices(player.combat.levels, 3)
	if options.is_empty():
		_pending_level_ups = 0
		return
	state = State.LEVEL_UP
	get_tree().paused = true
	player.set_mouse_captured(false)
	level_up_ui.open(options, player.combat.levels)


func _on_upgrade_chosen(id: String) -> void:
	if state != State.LEVEL_UP:
		return
	player.combat.apply_upgrade(id)
	_pending_level_ups -= 1
	state = State.PLAYING
	if _pending_level_ups > 0:
		_try_open_level_up()
	if state == State.PLAYING:
		level_up_ui.close()
		get_tree().paused = false
		player.set_mouse_captured(true)


func _on_victory() -> void:
	_finish(State.VICTORY)


func _on_defeat() -> void:
	_finish(State.DEFEAT)


func _finish(result: State) -> void:
	if state == State.VICTORY or state == State.DEFEAT:
		return
	state = result
	level_up_ui.close()
	get_tree().paused = true
	player.set_mouse_captured(false)
	end_screen.show_result(result == State.VICTORY, waves.current_wave, level)
