class_name UpgradeCatalog
extends RefCounted
## Las 8 mejoras del caballero (elegidas por el usuario), cada una con 3 niveles.

const MAX_LEVEL := 3

const IDS: Array[String] = [
	"vida", "dano", "velocidad", "voltereta_rapida", "armadura",
	"onda_luz", "voltereta_sagrada", "aura", "robo_vida",
]

const DATA := {
	"vida": {"name": "Vida y curación", "kind": "stat", "levels": [
		"+20 % de vida máxima y te cura esa cantidad",
		"+40 % de vida máxima (cura otro 20 %)",
		"+60 % de vida máxima (cura otro 20 %)"]},
	"dano": {"name": "Daño de espada", "kind": "stat", "levels": [
		"+15 % de daño en los espadazos", "+30 % de daño", "+45 % de daño"]},
	"velocidad": {"name": "Velocidad", "kind": "stat", "levels": [
		"+10 % velocidad al caminar y correr", "+20 % de velocidad", "+30 % de velocidad"]},
	"voltereta_rapida": {"name": "Voltereta rápida", "kind": "stat", "levels": [
		"−25 % de recarga de la voltereta", "−44 % de recarga", "−58 % de recarga"]},
	"armadura": {"name": "Armadura", "kind": "stat", "levels": [
		"−10 % de todo el daño recibido", "−20 % de daño recibido", "−30 % de daño recibido"]},
	"onda_luz": {"name": "Onda de luz", "kind": "ability", "levels": [
		"El 3.er golpe lanza una onda dorada (30 de daño)",
		"La onda hace 45 de daño y es más ancha",
		"60 de daño y también la lanza el 2.º golpe"]},
	"voltereta_sagrada": {"name": "Voltereta sagrada", "kind": "ability", "levels": [
		"Al terminar la voltereta estalla un pulso de luz (3 m, 20 de daño)",
		"Pulso de 3,5 m y 30 de daño",
		"Pulso de 4 m y 40 de daño"]},
	"aura": {"name": "Aura de juicio", "kind": "ability", "levels": [
		"Aura dorada que quema a los enemigos cercanos (2,5 m, 8 daño/s)",
		"Aura de 3 m, 13 daño/s",
		"Aura de 3,5 m, 18 daño/s"]},
	"robo_vida": {"name": "Robo de vida", "kind": "ability", "levels": [
		"Los espadazos te curan el 5 % del daño hecho", "Cura el 8 %", "Cura el 12 %"]},
}


static func info(id: String) -> Dictionary:
	return DATA.get(id, {})


## Hasta `count` mejoras distintas al azar entre las que no están al máximo.
static func random_choices(levels: Dictionary, count: int) -> Array:
	var pool: Array = []
	for id in IDS:
		if int(levels.get(id, 0)) < MAX_LEVEL:
			pool.append(id)
	pool.shuffle()
	return pool.slice(0, count)
