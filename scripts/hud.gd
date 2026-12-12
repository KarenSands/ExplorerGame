extends CanvasLayer
## HUD básico. Estructura: CanvasLayer (este script) -> Label (anclada arriba a la izquierda)

@onready var label: Label = $Label


func _ready() -> void:
	GameState.collectibles_changed.connect(_on_collectibles_changed)
	_on_collectibles_changed(GameState.collectibles)


func _on_collectibles_changed(count: int) -> void:
	label.text = "Coleccionables: %d" % count
