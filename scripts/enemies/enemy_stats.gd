class_name EnemyStats
extends Resource
## Datos de un tipo de enemigo.

@export var display_name: String = "Esbirro"
@export var max_health: float = 40.0
@export var speed: float = 3.2
@export var damage: float = 10.0
@export var xp: int = 10
## Distancia (desde el centro del enemigo al del jugador) a la que empieza a atacar.
@export var attack_range: float = 1.5
## Duración del aviso antes de golpear (s).
@export var windup: float = 0.45
@export var cooldown: float = 1.0
## Escala del cuerpo (1 = 1,7 m de alto).
@export var size: float = 1.0
@export var color: Color = Color(0.16, 0.1, 0.22)
@export var eye_color: Color = Color(1.0, 0.15, 0.1)


static func preset(kind: String) -> EnemyStats:
	var s := EnemyStats.new()
	match kind:
		"esbirro":
			pass
		"corredor":
			s.display_name = "Corredor"
			s.max_health = 25.0
			s.speed = 5.5
			s.damage = 6.0
			s.xp = 8
			s.size = 0.8
			s.attack_range = 1.3
			s.windup = 0.35
			s.color = Color(0.22, 0.08, 0.16)
		"bruto":
			s.display_name = "Bruto"
			s.max_health = 150.0
			s.speed = 2.0
			s.damage = 25.0
			s.xp = 30
			s.size = 1.35
			s.attack_range = 2.0
			s.windup = 0.6
			s.cooldown = 1.6
			s.color = Color(0.1, 0.08, 0.14)
		"jefe":
			s.display_name = "Señor de las Sombras"
			s.max_health = 1200.0
			s.speed = 2.6
			s.damage = 30.0
			s.xp = 200
			s.size = 2.0
			s.attack_range = 2.8
			s.windup = 0.7
			s.cooldown = 1.4
			s.color = Color(0.06, 0.03, 0.08)
			s.eye_color = Color(1.0, 0.55, 0.05)
		_:
			push_error("EnemyStats: tipo desconocido " + kind)
			return null
	return s
