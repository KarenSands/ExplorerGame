extends CharacterBody3D
## Caja empujable/jalable. El jugador la mueve desde su estado PUSH_PULL.
## Tiene gravedad propia, así que cae si la empujas por un borde.
##
## Estructura: PushBox (CharacterBody3D, este script)
##  ├─ CollisionShape3D   <- BoxShape3D 1 x 1 x 1, posición 0,0,0
##  └─ MeshInstance3D     <- BoxMesh 1 x 1 x 1, posición 0,0,0
## Colócala con su origen a 0.5 de altura sobre el suelo (el origen está en el centro de la caja).

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	add_to_group("pushable")  # los botones de piso y el jugador la reconocen por este grupo


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0
	# El movimiento horizontal lo aplica el jugador con move_and_collide()
	velocity.x = 0.0
	velocity.z = 0.0
	move_and_slide()
