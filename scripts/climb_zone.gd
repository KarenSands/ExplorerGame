extends Area3D
## Zona trepable: marca una pared o escalera por la que el jugador puede trepar.
## Su trabajo es solo avisar al jugador cuando entra o sale; el jugador se pega a la pared real
## con un rayo, así que la zona no tiene que ser exacta.
##
## Estructura: ClimbZone (Area3D, este script)
##  └─ CollisionShape3D   <- BoxShape3D, ej. 3 (ancho) x 6 (alto) x 1.5 (fondo), posición 0,0,0
##
## IMPORTANTE: la zona se orienta con su eje Z azul (en el gizmo, en modo Local):
## ese eje debe apuntar FUERA de la pared, hacia donde se para el jugador.
## La zona debe cubrir el espacio frente a la pared, de abajo hasta arriba, y llegar a tocarla.


## Dirección horizontal que sale de la pared hacia el jugador
func get_normal() -> Vector3:
	var n := global_transform.basis.z
	n.y = 0.0
	return n.normalized()


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node3D) -> void:
	if body.has_method("add_climb_zone"):
		body.add_climb_zone(self)


func _on_body_exited(body: Node3D) -> void:
	if body.has_method("remove_climb_zone"):
		body.remove_climb_zone(self)
