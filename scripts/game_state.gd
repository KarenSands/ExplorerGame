extends Node
## Estado global del juego. Se registra como Autoload con el nombre "GameState"
## (Proyecto > Configuración del proyecto > Globales/Autoload).
## Desde cualquier script puedes usar: GameState.add_collectible()

signal collectibles_changed(count: int)

var collectibles := 0


func add_collectible(amount := 1) -> void:
	collectibles += amount
	collectibles_changed.emit(collectibles)


func reset() -> void:
	collectibles = 0
	collectibles_changed.emit(collectibles)
