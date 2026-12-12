extends Node3D
## Cuerda flexible que se balancea sola de adelante hacia atrás. El jugador se agarra al saltar
## hacia ella y se suelta saltando cuando llega al otro lado.
##
## La cuerda se dibuja con varios segmentos, y cada uno sigue el balanceo con un pequeño retraso
## (la punta va "detrás" del amarre), así se dobla en vez de moverse como una barra rígida.
##
## Estructura: Rope (Node3D, este script)  <- el origen de este nodo es el punto de amarre (arriba)
##  ├─ MeshInstance3D   <- opcional: solo se usa para tomar su material; el script lo reemplaza
##  └─ GrabArea (Area3D)  <- vacía: el script le pone su propia forma de colisión
##
## Orientación: la cuerda se balancea en la dirección de su eje Z. Gírala para que ese vaivén
## vaya de una plataforma a la otra, con el eje -Z apuntando hacia la plataforma de llegada.

const SEGMENTS := 12

@export var length := 6.0                 # largo de la cuerda
@export var max_angle := 40.0             # ángulo máximo del balanceo, en grados
@export var period := 3.0                 # segundos que tarda un vaivén completo
@export_range(0.0, 1.0) var start_phase := 0.0  # desfase inicial, útil para varias cuerdas
@export var min_grab_distance := 1.5      # no se puede agarrar muy cerca del punto de amarre

@export_group("Aspecto")
@export var lag := 0.35                   # retraso (s) de la punta respecto al amarre; 0 = cuerda rígida
@export var rope_radius := 0.05
@export var rope_material: Material       # opcional; si está vacío usa el del MeshInstance3D

var time := 0.0
var points := PackedVector3Array()        # puntos de la cuerda en coordenadas locales
var angles := PackedFloat32Array()        # ángulo de cada segmento
var segment_nodes: Array[MeshInstance3D] = []

@onready var grab_area: Area3D = $GrabArea


func _ready() -> void:
	time = start_phase * period
	points.resize(SEGMENTS + 1)
	angles.resize(SEGMENTS)
	_build_visual()
	_setup_grab_area()
	_update_shape()
	grab_area.body_entered.connect(_on_body_entered)
	grab_area.body_exited.connect(_on_body_exited)


func _physics_process(delta: float) -> void:
	time += delta
	_update_shape()


# ---------------------------------------------------------------------------
# FORMA DE LA CUERDA
# ---------------------------------------------------------------------------

## Ángulo del balanceo a una fracción (0 = amarre, 1 = punta) de la cuerda
func _angle_at(fraction: float) -> float:
	return deg_to_rad(max_angle) * sin(TAU * (time - lag * fraction) / period)


func _update_shape() -> void:
	var seg_len := length / SEGMENTS
	points[0] = Vector3.ZERO
	for i in SEGMENTS:
		var a := _angle_at((i + 0.5) / SEGMENTS)
		angles[i] = a
		points[i + 1] = points[i] + Vector3(0.0, -cos(a), -sin(a)) * seg_len

	for i in SEGMENTS:
		var node := segment_nodes[i]
		node.position = (points[i] + points[i + 1]) * 0.5
		node.rotation.x = angles[i]


## Punto de la cuerda (en coordenadas globales) a cierta distancia del amarre
func get_point_at_distance(distance: float) -> Vector3:
	var seg_len := length / SEGMENTS
	var d := clampf(distance, 0.0, length)
	var i := mini(int(d / seg_len), SEGMENTS - 1)
	var t := (d - i * seg_len) / seg_len
	return to_global(points[i].lerp(points[i + 1], t))


## Punto de la cuerda más cercano a una posición global.
## Devuelve {distance, point}: la distancia a lo largo de la cuerda y el punto global.
func get_closest_point(world_pos: Vector3) -> Dictionary:
	var local := to_local(world_pos)
	var seg_len := length / SEGMENTS
	var best_dist_sq := INF
	var best_distance := 0.0

	for i in SEGMENTS:
		var closest := Geometry3D.get_closest_point_to_segment(local, points[i], points[i + 1])
		var dist_sq := local.distance_squared_to(closest)
		if dist_sq < best_dist_sq:
			best_dist_sq = dist_sq
			best_distance = i * seg_len + points[i].distance_to(closest)

	best_distance = clampf(best_distance, min_grab_distance, length)
	return {"distance": best_distance, "point": get_point_at_distance(best_distance)}


# ---------------------------------------------------------------------------
# CONSTRUCCIÓN
# ---------------------------------------------------------------------------

func _build_visual() -> void:
	var material := rope_material
	var old := get_node_or_null("MeshInstance3D") as MeshInstance3D
	if old:
		if material == null:
			material = old.get_active_material(0)
		old.queue_free()

	var mesh := CylinderMesh.new()
	mesh.top_radius = rope_radius
	mesh.bottom_radius = rope_radius
	mesh.height = (length / SEGMENTS) * 1.15  # un poco más largo para que no queden huecos al doblarse
	if material:
		mesh.material = material

	for i in SEGMENTS:
		var node := MeshInstance3D.new()
		node.mesh = mesh
		add_child(node)
		segment_nodes.append(node)


## Una esfera grande alrededor del amarre cubre todo el recorrido posible de la cuerda.
## El agarre real se decide con la distancia a la cuerda, así que no necesita ser exacta.
func _setup_grab_area() -> void:
	grab_area.position = Vector3.ZERO
	for child in grab_area.get_children():
		if child is CollisionShape3D:
			child.queue_free()

	var shape_node := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = length + 1.0
	shape_node.shape = sphere
	grab_area.add_child(shape_node)


func _on_body_entered(body: Node3D) -> void:
	if body.has_method("add_rope"):
		body.add_rope(self)


func _on_body_exited(body: Node3D) -> void:
	if body.has_method("remove_rope"):
		body.remove_rope(self)
