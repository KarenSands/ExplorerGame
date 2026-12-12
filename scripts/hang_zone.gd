extends Area3D
## Zona de pasamanos: marca el área donde el jugador puede colgarse de una barra elevada.
## La altura de la barra es la altura (Y) de este nodo. La forma de colisión define por dónde
## puede avanzar colgado: una zona angosta y larga funciona como una sola barra, y una zona
## ancha como una cuadrícula de barras.
##
## Estructura: HangZone (Area3D, este script)
##  ├─ CollisionShape3D   <- BoxShape3D, ej. 1 (ancho) x 1 (grosor) x 6 (largo), posición 0,0,0
##  └─ MeshInstance3D     <- opcional: la barra visible (ej. un cilindro delgado y largo)
##
## Notas: deja la escala de la zona en 1,1,1 (cambia el tamaño en la forma, no en el nodo) y
## el CollisionShape3D en la posición 0,0,0. Se puede rotar la zona para orientar la barra.
## Para que se pueda agarrar, la barra debe quedar a unos 2.8 a 3.5 m sobre el piso.


## Altura de la barra (en coordenadas globales)
func get_bar_height() -> float:
	return global_position.y


## Mantiene un punto dentro del área de la zona (en horizontal), para no salirse de la barra
func clamp_to_footprint(point: Vector3) -> Vector3:
	var shape_node := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape_node == null or not (shape_node.shape is BoxShape3D):
		return point

	var half: Vector3 = (shape_node.shape as BoxShape3D).size / 2.0
	var local := to_local(point)
	local.x = clampf(local.x, -half.x, half.x)
	local.z = clampf(local.z, -half.z, half.z)
	return to_global(local)


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node3D) -> void:
	if body.has_method("add_hang_zone"):
		body.add_hang_zone(self)


func _on_body_exited(body: Node3D) -> void:
	if body.has_method("remove_hang_zone"):
		body.remove_hang_zone(self)
