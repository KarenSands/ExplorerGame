extends Area3D
## Botón de piso: se activa al pisarlo y manda energía a sus objetivos (puertas, etc.).
##
## Estructura: FloorButton (Area3D, este script)
##  ├─ CollisionShape3D   <- BoxShape3D, ej. 1.5 x 0.3 x 1.5, posición 0,0,0
##  └─ Visual (Node3D)    <- opcional: hijo con la malla del botón (se hunde al pisarlo)
##      └─ MeshInstance3D

signal pressed
signal released

@export var targets: Array[Node3D] = []  # puertas u otros objetos con set_powered()
@export var stay_pressed := false        # true = se queda activado aunque te bajes
@export var press_depth := 0.08

var bodies_on_button := 0
var is_pressed := false

@onready var visual: Node3D = get_node_or_null("Visual")


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _can_press(body: Node3D) -> bool:
	# Más adelante las cajas empujables también podrán activarlo
	return body.is_in_group("player") or body.is_in_group("pushable")


func _on_body_entered(body: Node3D) -> void:
	if not _can_press(body):
		return
	bodies_on_button += 1
	if bodies_on_button == 1:
		_set_pressed(true)


func _on_body_exited(body: Node3D) -> void:
	if not _can_press(body):
		return
	bodies_on_button = max(bodies_on_button - 1, 0)
	if bodies_on_button == 0 and not stay_pressed:
		_set_pressed(false)


func _set_pressed(value: bool) -> void:
	if is_pressed == value:
		return
	is_pressed = value

	for target in targets:
		if target and target.has_method("set_powered"):
			target.set_powered(value)

	if visual:
		var t := create_tween()
		t.tween_property(visual, "position:y", -press_depth if value else 0.0, 0.1)

	if value:
		pressed.emit()
	else:
		released.emit()
