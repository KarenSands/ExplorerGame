extends Area3D
## Objeto coleccionable: gira y se recoge al tocarlo.
## Estructura: Area3D (este script)
##  ├─ CollisionShape3D  <- SphereShape3D radio 0.6, posición 0,0,0
##  └─ MeshInstance3D    <- malla placeholder (esfera, estrella, etc.), posición 0,0,0

@export var value := 1
@export var rotate_speed := 2.0   # radianes por segundo
@export var bob_height := 0.15    # cuánto sube y baja
@export var bob_speed := 2.0

var start_y := 0.0
var time := 0.0


func _ready() -> void:
	start_y = position.y
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	time += delta
	rotate_y(rotate_speed * delta)
	position.y = start_y + sin(time * bob_speed) * bob_height


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		GameState.add_collectible(value)
		queue_free()
