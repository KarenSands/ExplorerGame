extends Area3D
## Zona de vacío: si el jugador entra, reaparece en su último checkpoint.
## Estructura: Area3D (este script) -> CollisionShape3D (BoxShape3D muy grande, ej. 200 x 1 x 200)
## Colócala bien por debajo del mapa (ej. Y = -30), más abajo que la distancia de caída de las baldosas.


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if body.has_method("respawn"):
		body.respawn()
